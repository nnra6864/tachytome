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

local function uses(chain, token)
    for t in (chain or ""):gmatch("%S+") do
        if t:lower() == token then return true end
    end
    return false
end

function M.last_file(ext)
    return last[ext] or preset_files.user
end

function M.find(kind, file, name)
    for _, p in ipairs(kind.all()) do
        if p.file == file and p.name == name then return p end
    end
    return nil
end

function M.description(kind, p)
    local lines = file_lines.read(preset_files.path(p.file, kind.ext)) or {}
    if not preset_files.comment_above(lines, p.line, p.last or p.line) then return "" end
    return table.concat(preset_files.description(lines, p.line, true), "\n")
end

function M.name_error(kind, input, file, chain, self)
    local n = trim(input):lower()
    if n == "" or not kind.valid_name(n) then return lang.t("presets_bad_name", { name = n }) end
    if uses(chain, n) then return lang.t("presets_self", { name = n }) end
    if uses(chain, (file .. "/" .. n):lower()) then return lang.t("presets_self", { name = file .. "/" .. n }) end
    if self and n ~= self and M.find(kind, file, n) then return lang.t("presets_taken", { name = file .. "/" .. n }) end
    return nil, n
end

local function definition(o)
    if not o.block then return { o.name .. " = " .. trim(o.chain) } end
    local out = { "effect " .. o.name }
    for _, line in ipairs(o.block) do out[#out + 1] = line end
    out[#out + 1] = "end"
    return out
end

function M.write(o)
    local kind       = o.kind
    local file_name  = o.file .. "." .. kind.ext
    local path       = preset_files.path(o.file, kind.ext)
    local lines, eol = file_lines.read(path)
    local def_lines  = definition(o)
    local existing   = o.preset or o.replace
    lines            = lines or {}
    if existing then
        local first    = existing.line
        local final    = existing.last or first
        local old      = lines[first] or ""
        local def, off = preset_files.definition(old, kind.block)
        local closed   = not kind.block or (lines[final] and preset_files.strip(lines[final]) == "end")
        if def ~= existing.name or not closed or (o.preset and off ~= (o.preset.disabled == true)) then
            notify.show(lang.t("presets_changed", { file = file_name }), true, "warn")
            kind.reload()
            return false
        end
        if o.preset then def_lines[1] = old:match("^%s*") .. (off and "disabled " or "") .. def_lines[1] .. (old:match("%s+#.*$") or "") end
        for i = final, first, -1 do table.remove(lines, i) end
        for i, line in ipairs(def_lines) do table.insert(lines, first + i - 1, line) end
        if o.desc then
            final     = first + #def_lines - 1
            local top = preset_files.comment_above(lines, first, final) or first
            for i = first - 1, top, -1 do table.remove(lines, i) end
            if o.desc ~= "" then
                for i, c in ipairs(comment_lines(o.desc)) do table.insert(lines, top + i - 1, c) end
            end
        end
    else
        if #lines > 0 and not file_lines.blank(lines[#lines]) then lines[#lines + 1] = "" end
        if o.desc and o.desc ~= "" then
            for _, c in ipairs(comment_lines(o.desc)) do lines[#lines + 1] = c end
        end
        for _, line in ipairs(def_lines) do lines[#lines + 1] = line end
    end
    if not file_lines.write(path, lines, eol) then
        notify.show(lang.t("presets_write_failed", { file = file_name }), true, "error")
        return false
    end
    if not o.preset then last[kind.ext] = o.file end
    kind.reload()
    notify.show(lang.t("presets_saved", { name = o.file .. "/" .. o.name }), true)
    return true
end

function M.ask_name(o)
    ui_input.show({
        title     = o.title,
        text      = o.current,
        hint      = o.kind.name_hint,
        preview   = function(input)
            if trim(input) == "" then return "" end
            return (M.name_error(o.kind, input, o.file, o.chain, o.self)) or ""
        end,
        on_submit = function(input)
            local err, n = M.name_error(o.kind, input, o.file, o.chain, o.self)
            if err then
                notify.show(err, true, "warn")
                return M.ask_name(o)
            end
            o.on_name(n)
        end
    })
end

local function file_error(kind, input)
    local f = trim(input)
    if f == "" or not preset_files.valid_file(f) then return lang.t("presets_bad_file", { name = f }) end
    if f:lower() == preset_files.builtin then return lang.t("configs_reserved", { name = f }) end
    if file_lines.read(preset_files.path(f, kind.ext)) then return lang.t("presets_file_exists", { file = f .. "." .. kind.ext }) end
    return nil
end

function M.ask_file(o)
    local sep   = state.opts.menu_path_separator
    local files = preset_files.list(o.kind.ext)
    local seen  = {}
    for _, f in ipairs(files) do seen[f] = true end
    if not seen[preset_files.user] then table.insert(files, 1, preset_files.user) end
    if o.current and not seen[o.current] and o.current ~= preset_files.user then files[#files + 1] = o.current end
    local count       = #files
    files[#files + 1] = lang.t("presets_new_file")

    local function ask_new()
        ui_input.show({
            title     = string.format("%s %s %s", o.title, sep, lang.t("presets_new_file")),
            hint      = lang.t("presets_hint_file", { ext = o.kind.ext }),
            preview   = function(input) return trim(input) ~= "" and file_error(o.kind, input) or "" end,
            on_submit = function(input)
                local err = file_error(o.kind, input)
                if err then
                    notify.show(err, true, "warn")
                    return ask_new()
                end
                o.on_file(trim(input))
            end
        })
    end

    ui_list.show(o.title, files, o.current, function(val, i)
        if i > count then return ask_new() end
        o.on_file(val)
    end)
end

function M.ask_desc(o)
    ui_input.show({
        title       = o.title,
        text        = o.current,
        hint        = lang.t("presets_hint_desc"),
        allow_space = true,
        multiline   = true,
        on_submit   = function(input) o.on_desc(trim(input)) end
    })
end

function M.leave(name, changed, lines, save, discard, close)
    if not changed then return close() end
    ui_choice.show(name and lang.t("presets_unsaved", { name = name }) or lang.t("presets_unsaved_new"), "", {
        { key = "1", alt = "ENTER", label = lang.t("choice_save") },
        { key = "2", label = lang.t("choice_discard") },
        { key = "3", label = lang.t("choice_cancel") }
    }, 3, function(idx)
        if idx == 1 then
            save()
        elseif idx == 2 then
            discard()
        end
    end, lines)
end

function M.show(opts)
    local kind  = opts.kind
    local chain = trim(opts.chain or "")
    local file  = M.last_file(kind.ext)
    if chain == "" then return notify.show(lang.t("presets_nothing"), true, "warn") end

    M.ask_name({
        title   = string.format("%s %s %s %s %s", opts.title, state.opts.menu_path_separator, lang.t("presets_new"), state.opts.menu_path_separator, lang.t("presets_name")),
        kind    = kind,
        file    = file,
        chain   = chain,
        on_name = function(name)
            local existing = M.find(kind, file, name)
            local function save()
                M.write({ kind = kind, file = file, name = name, chain = chain, replace = existing })
            end
            if not existing then return save() end
            ui_confirm.show(lang.t("presets_replace", { name = file .. "/" .. name }), existing.chain or "", save)
        end
    })
end

return M
