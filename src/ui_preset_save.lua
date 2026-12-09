local file_lines   = require 'src.file_lines'
local preset_files = require 'src.preset_files'
local ui_input     = require 'src.ui_input'
local ui_list      = require 'src.ui_list'
local ui_confirm   = require 'src.ui_confirm'
local ui_choice    = require 'src.ui_choice'
local state        = require 'src.state'
local notify       = require 'src.notify'
local lang         = require 'src.lang'

local M = {}

local last = {}

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function comment_lines(desc)
    local out = {}
    for part in (desc .. "\n"):gmatch("(.-)\n") do
        part          = part:gsub("%s+$", "")
        out[#out + 1] = part == "" and "#" or "# " .. part
    end
    return out
end

function M.leave(edit, text, save, discard, close)
    local was = trim(edit.was or edit.preset and edit.preset.chain or "")
    local now = trim(text)
    if now == was then return close() end
    local none = lang.t("value_none")
    ui_choice.show(edit.preset and lang.t("presets_unsaved", { name = edit.preset.id }) or lang.t("presets_unsaved_new"), "", {
        { key = "1", alt = "ENTER", label = lang.t("choice_save") },
        { key = "2", label = lang.t("choice_discard") },
        { key = "3", label = lang.t("choice_cancel") }
    }, 3, function(idx)
        if idx == 1 then
            save()
        elseif idx == 2 then
            discard()
        end
    end, edit.was and {} or { string.format("%s -> %s", was ~= "" and was or none, now ~= "" and now or none) })
end

function M.show(opts)
    local kind    = opts.kind
    local editing = opts.preset
    local chain   = trim(opts.chain or "")
    local sep     = state.opts.menu_path_separator
    local title   = opts.heading or string.format("%s %s %s", opts.title, sep, lang.t("presets_new"))
    local name    = nil
    local file    = editing and editing.file
    local ask_name
    local ask_file

    if chain == "" and not opts.block then
        return notify.show(lang.t("presets_nothing"), true, "warn")
    end

    local function uses(token)
        for t in chain:gmatch("%S+") do
            if t:lower() == token then return true end
        end
        return false
    end

    local function find(f, n)
        n = n or name
        for _, p in ipairs(kind.all()) do
            if p.file == f and p.name == n then return p end
        end
        return nil
    end

    local function name_error(input)
        local n = trim(input):lower()
        if n == "" then return nil end
        if not kind.valid_name(n) then return lang.t("presets_bad_name", { name = n }) end
        if uses(n) then return lang.t("presets_self", { name = n }) end
        if editing and uses((file .. "/" .. n):lower()) then return lang.t("presets_self", { name = file .. "/" .. n }) end
        if editing and n ~= editing.name and find(file, n) then return lang.t("presets_taken", { name = file .. "/" .. n }) end
        return nil
    end

    local function file_error(input)
        local f = trim(input)
        if f == "" then return nil end
        if f:lower() == preset_files.builtin then return lang.t("configs_reserved", { name = f }) end
        if not preset_files.valid_file(f) then return lang.t("presets_bad_file", { name = f }) end
        if file_lines.read(preset_files.path(f, kind.ext)) then return lang.t("presets_file_exists", { file = f .. "." .. kind.ext }) end
        return nil
    end

    local function definition()
        if not opts.block then return { name .. " = " .. chain } end
        local out = { "effect " .. name }
        for _, line in ipairs(opts.block) do out[#out + 1] = line end
        out[#out + 1] = "end"
        return out
    end

    local function write(desc, existing)
        local path       = preset_files.path(file, kind.ext)
        local lines, eol = file_lines.read(path)
        local def_lines  = definition()
        lines            = lines or {}
        if existing then
            local first    = existing.line
            local last     = existing.last or first
            local old      = lines[first] or ""
            local def, off = preset_files.definition(old, kind.block)
            local closed   = not kind.block or (lines[last] and preset_files.strip(lines[last]) == "end")
            if def ~= existing.name or not closed or (editing and off ~= (editing.disabled == true)) then
                notify.show(lang.t("presets_changed", { file = file .. "." .. kind.ext }), true, "warn")
                return kind.reload()
            end
            if editing then def_lines[1] = old:match("^%s*") .. (off and "disabled " or "") .. def_lines[1] .. (old:match("%s+#.*$") or "") end
            for i = last, first, -1 do table.remove(lines, i) end
            for i, line in ipairs(def_lines) do table.insert(lines, first + i - 1, line) end
            if desc ~= "" then
                last      = first + #def_lines - 1
                local top = preset_files.comment_above(lines, first, last) or first
                for i = first - 1, top, -1 do table.remove(lines, i) end
                for i, c in ipairs(comment_lines(desc)) do table.insert(lines, top + i - 1, c) end
            end
        else
            if #lines > 0 and not file_lines.blank(lines[#lines]) then lines[#lines + 1] = "" end
            if desc ~= "" then
                for _, c in ipairs(comment_lines(desc)) do lines[#lines + 1] = c end
            end
            for _, line in ipairs(def_lines) do lines[#lines + 1] = line end
        end
        if not file_lines.write(path, lines, eol) then
            return notify.show(lang.t("presets_write_failed", { file = file .. "." .. kind.ext }), true, "error")
        end
        if not editing then last[kind.ext] = file end
        kind.reload()
        notify.show(lang.t("presets_saved", { name = file .. "/" .. name }), true)
        if opts.on_saved then opts.on_saved() end
    end

    local function current_comment(existing)
        if not existing then return nil end
        local lines = file_lines.read(preset_files.path(file, kind.ext)) or {}
        if not preset_files.comment_above(lines, existing.line, existing.last or existing.line) then return nil end
        return table.concat(preset_files.description(lines, existing.line, true), "\n")
    end

    local function ask_desc(existing, back)
        ui_input.show({
            title       = string.format("%s %s %s", title, sep, lang.t("presets_description")),
            current     = current_comment(existing),
            hint        = lang.t(existing and "presets_hint_keep" or "presets_hint_desc"),
            allow_space = true,
            multiline   = true,
            on_cancel   = back,
            on_submit   = function(input)
                write(trim(input), existing)
            end
        })
    end

    local function pick_file(f)
        file = f
        if uses((f .. "/" .. name):lower()) then
            notify.show(lang.t("presets_self", { name = f .. "/" .. name }), true, "warn")
            return ask_file()
        end
        local existing = find(f)
        if not existing then return ask_desc(nil, ask_file) end
        ui_confirm.show(lang.t("presets_replace", { name = f .. "/" .. name }), existing.chain or "", function()
            ask_desc(existing, ask_file)
        end, ask_file)
    end

    local function ask_new_file()
        ui_input.show({
            title     = string.format("%s %s %s", title, sep, lang.t("presets_new_file")),
            hint      = lang.t("presets_hint_file", { ext = kind.ext }),
            preview   = function(input) return file_error(input) or "" end,
            on_cancel = ask_file,
            on_submit = function(input)
                local f   = trim(input)
                local err = f == "" and lang.t("presets_bad_file", { name = f }) or file_error(f)
                if err then
                    notify.show(err, true, "warn")
                    return ask_new_file()
                end
                file = f
                ask_desc(nil, ask_new_file)
            end
        })
    end

    ask_file = function()
        local existing = preset_files.list(kind.ext)
        local has_user = false
        for _, f in ipairs(existing) do
            if f == preset_files.user then has_user = true end
        end
        if not has_user then table.insert(existing, 1, preset_files.user) end
        local files = {}
        for _, f in ipairs(existing) do
            if f == last[kind.ext] then files[1] = f end
        end
        for _, f in ipairs(existing) do
            if f ~= files[1] then files[#files + 1] = f end
        end
        local count = #files
        files[#files + 1] = lang.t("presets_new_file")

        local function detail(i)
            local p = i <= count and find(files[i])
            if not p then return "" end
            return p.chain and lang.t("presets_replaces", { chain = p.chain }) or lang.t("presets_replaces_it")
        end

        ui_list.show(string.format("%s %s %s", title, sep, lang.t("presets_file")), files, nil, function(val, i)
            if i > count then return ask_new_file() end
            pick_file(val)
        end, ask_name, { detail = detail, action = "save" })
    end

    ask_name = function()
        ui_input.show({
            title     = string.format("%s %s %s", title, sep, lang.t("presets_name")),
            current   = editing and editing.name,
            hint      = editing and lang.t("presets_hint_rename") or kind.name_hint,
            preview   = function(input) return name_error(input) or "" end,
            on_submit = function(input)
                local n = trim(input):lower()
                if n == "" and editing then n = editing.name end
                local err = n == "" and lang.t("presets_bad_name", { name = n }) or name_error(n)
                if err then
                    notify.show(err, true, "warn")
                    return ask_name()
                end
                name = n
                if editing then return ask_desc(editing, ask_name) end
                ask_file()
            end
        })
    end

    ask_name()
end

return M
