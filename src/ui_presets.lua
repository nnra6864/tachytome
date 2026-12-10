local mp           = require 'mp'
local fmt          = require 'src.fmt'
local file_lines   = require 'src.file_lines'
local preset_files = require 'src.preset_files'
local list_search  = require 'src.list_search'
local state        = require 'src.state'
local notify       = require 'src.notify'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local ui           = require 'src.ui'
local ui_choice    = require 'src.ui_choice'
local ui_confirm   = require 'src.ui_confirm'
local view         = require 'src.view'

local M = {}

local UNDO_TIME = 5

function M.show(opts)
    local kind   = opts.kind
    local v      = view.new("presets", opts.on_close)
    local cursor = 1
    local rows   = {}
    local descs  = {}
    local width  = 0
    local undo   = nil
    local timer  = nil
    local search

    local function file_name(file)
        return file .. "." .. kind.ext
    end

    local function path_of(file)
        return preset_files.path(file, kind.ext)
    end

    local function label(p)
        return kind.label and kind.label(p) or p.name
    end

    local function full_name(p)
        return p.file .. "/" .. label(p)
    end

    local function rebuild()
        rows       = {}
        width      = 0
        descs      = preset_files.descriptions(kind.all(), kind.ext, kind.block)
        local file = nil
        for _, p in ipairs(kind.all()) do
            if p.file ~= file then
                file            = p.file
                rows[#rows + 1] = { kind = "header", file = file }
            end
            rows[#rows + 1] = { kind = "preset", preset = p }
            width           = math.max(width, fmt.text_len(label(p)))
        end
        if cursor > #rows then cursor = #rows end
        if rows[cursor] and rows[cursor].kind == "header" then
            cursor = rows[cursor + 1] and rows[cursor + 1].kind == "preset" and cursor + 1 or cursor - 1
        end
        if cursor < 1 then cursor = 1 end
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.kind == "preset" and full_name(row.preset) or "" end
        return out
    end

    local function visible()
        local names = labels()
        local keep  = {}
        for i, row in ipairs(rows) do
            if row.kind == "preset" and search.keep(names[i]) then
                keep[i] = true
                for h = i - 1, 1, -1 do
                    if rows[h].kind == "header" then
                        keep[h] = true
                        break
                    end
                end
            end
        end
        return ui.visible(#rows, function(i) return keep[i] end)
    end

    local function navigable(vis)
        local out = {}
        for _, i in ipairs(vis) do
            if rows[i].kind == "preset" then out[#out + 1] = i end
        end
        return out
    end

    local function draw()
        local vis    = visible()
        local nav    = navigable(vis)
        local toggle = math.max(fmt.text_len(state.opts.on_text), fmt.text_len(state.opts.off_text))
        if #nav > 0 and ui.position(nav, cursor) == 0 then cursor = nav[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            if row.kind == "header" then
                return string.format("%s%s", theme.c("dim_text_color"), theme.escape(row.file))
            end
            local p      = row.preset
            local name   = label(p)
            local text   = p.disabled and state.opts.off_text or state.opts.on_text
            local value  = string.format("%s%s%s", theme.c(p.disabled and "off_color" or "on_color"), text, string.rep("\\h", toggle - fmt.text_len(text)))
            local detail = kind.detail and string.format("\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(kind.detail(p))) or ""
            local pad    = string.rep("\\h", width - fmt.text_len(name))
            return string.format("%s%s%s\\h\\h%s%s", ui.number_prefix(ui.position(nav, vis[k])), theme.escape(name), pad, value, detail)
        end, ui.tip_lines(descs))
        if #vis == 0 then body = search.filtering() and search.empty() or ui.dim(lang.t("presets_none")) end
        local row   = #nav > 0 and rows[cursor]
        local own   = not (row and row.kind == "preset" and row.preset.file == preset_files.builtin)
        local hints = { { "Up/Down", "navigate" }, { "Tab/Enter/0-9", "toggle" } }
        if kind.edit then
            if row and row.kind == "preset" and own then hints[#hints + 1] = { "e", "edit" } end
            hints[#hints + 1] = { "n", "new" }
        end
        if own then hints[#hints + 1] = { "d", "delete" } end
        if undo then hints[#hints + 1] = { "u", "undo" } end
        hints[#hints + 1] = { "R", "reset" }
        hints[#hints + 1] = { "/", "search" }
        hints[#hints + 1] = { "Esc", "back" }
        if row and row.kind == "preset" then body = body .. ui.tips(descs[row.preset]) end
        v:render(search.title(v:path(opts.title)) .. "\\N" .. body .. "\\N" .. ui.tooltip(search.hints(hints)))
    end

    local function reload()
        kind.reload()
        rebuild()
        draw()
    end

    local function read_preset(p)
        local path, name, off = path_of(p.file), nil, nil
        local lines, eol      = file_lines.read(path)
        if lines and lines[p.line] then name, off = preset_files.definition(lines[p.line], kind.block) end
        local closed = not kind.block or (lines and lines[p.last] and preset_files.strip(lines[p.last]) == "end")
        if name ~= p.name:lower() or off ~= (p.disabled == true) or not closed then
            notify.show(lang.t("presets_changed", { file = file_name(p.file) }), true, "warn")
            reload()
            return nil
        end
        return path, lines, eol
    end

    local function write(path, p, lines, eol)
        if file_lines.write(path, lines, eol) then return true end
        notify.show(lang.t("presets_write_failed", { file = file_name(p.file) }), true, "error")
        return false
    end

    local function toggle_preset(p)
        if p.file == preset_files.builtin then
            local ok, failed = preset_files.set_state(p, kind.ext, p.disabled)
            if not ok then return notify.show(lang.t("presets_write_failed", { file = failed }), true, "error") end
            notify.show(lang.t(p.disabled and "presets_enabled" or "presets_disabled", { name = full_name(p) }))
            return reload()
        end
        local path, lines, eol = read_preset(p)
        if not path then return end
        if p.disabled then
            lines[p.line] = lines[p.line]:gsub("^(%s*)disabled%s+", "%1", 1)
        else
            lines[p.line] = lines[p.line]:gsub("^(%s*)", "%1disabled ", 1)
        end
        if not write(path, p, lines, eol) then return end
        notify.show(lang.t(p.disabled and "presets_enabled" or "presets_disabled", { name = full_name(p) }))
        reload()
    end

    local function file_empty(file)
        for _, p in ipairs(kind.all()) do
            if p.file == file then return false end
        end
        return true
    end

    local function forget_undo()
        if timer then timer:kill() end
        timer = nil
        undo  = nil
    end

    local function remember(files, done)
        forget_undo()
        undo  = { files = files, done = done }
        timer = mp.add_timeout(UNDO_TIME, function()
            timer = nil
            undo  = nil
            if v.active then draw() end
        end)
    end

    local function remove_preset(p)
        local path, lines, eol = read_preset(p)
        if not path then return end
        local before = {}
        for i, line in ipairs(lines) do before[i] = line end
        local top, last = preset_files.span(lines, p.line, kind.block and p.last or p.line)
        for i = last, top, -1 do table.remove(lines, i) end
        if not write(path, p, lines, eol) then return end
        kind.reload()
        local after = lines
        if file_empty(p.file) then
            os.remove(path)
            after = nil
        end
        remember({ { path = path, file = p.file, before = before, after = after, eol = eol } }, lang.t("presets_restored", { name = full_name(p) }))
        notify.show(lang.t(after and "presets_deleted" or "presets_deleted_file", { name = full_name(p), file = file_name(p.file) }), true)
        reload()
    end

    local function delete_preset(p)
        if p.file == preset_files.builtin then
            notify.show(lang.t("presets_builtin", { name = full_name(p) }), true, "warn")
            return draw()
        end
        local path, lines = read_preset(p)
        if not path then return end
        local top, last = preset_files.span(lines, p.line, kind.block and p.last or p.line)
        local shown     = {}
        for i = top, last do
            if not file_lines.blank(lines[i]) then shown[#shown + 1] = lines[i] end
        end
        ui_confirm.show(lang.t("presets_delete", { name = full_name(p) }), "", function() remove_preset(p) end, nil, shown)
    end

    local function undo_delete()
        if not undo then return end
        local entry = undo
        forget_undo()
        for _, f in ipairs(entry.files) do
            if not file_lines.same(file_lines.read(f.path), f.after) then
                notify.show(lang.t("presets_undo_changed", { file = file_name(f.file) }), true, "warn")
                return draw()
            end
        end
        for _, f in ipairs(entry.files) do
            if not file_lines.write(f.path, f.before, f.eol) then
                notify.show(lang.t("presets_write_failed", { file = file_name(f.file) }), true, "error")
                return reload()
            end
        end
        notify.show(entry.done, true)
        reload()
    end

    local function cleanup()
        v:close()
    end

    local function remove_files(files)
        local entries = {}
        local names   = {}
        for _, file in ipairs(files) do
            local path       = path_of(file)
            local lines, eol = file_lines.read(path)
            os.remove(path)
            entries[#entries + 1] = { path = path, file = file, before = lines or {}, eol = eol }
            names[#names + 1]     = file_name(file)
        end
        remember(entries, lang.t("presets_reset_undone"))
        notify.show(lang.t("presets_reset_done", { list = table.concat(names, ", ") }), true)
    end

    local function reset_lines(files)
        local lines = {}
        local back  = { on = {}, off = {} }
        for _, file in ipairs(files) do
            lines[#lines + 1] = file_name(file) .. ":"
            for _, p in ipairs(kind.all()) do
                if p.file == file then lines[#lines + 1] = "  " .. label(p) end
            end
        end
        for _, p in ipairs(kind.all()) do
            if p.file == preset_files.builtin and not p.disabled ~= not p.builtin_disabled then
                local list = p.builtin_disabled and back.off or back.on
                list[#list + 1] = "  " .. full_name(p)
            end
        end
        for _, side in ipairs({ "on", "off" }) do
            if #back[side] > 0 then lines[#lines + 1] = lang.t("presets_reset_" .. side) end
            for _, line in ipairs(back[side]) do lines[#lines + 1] = line end
        end
        return lines
    end

    local function reset()
        local files    = preset_files.list(kind.ext)
        local has_user = false
        for _, file in ipairs(files) do
            if file == preset_files.user then has_user = true end
        end
        if #files == 0 then
            notify.show(lang.t("presets_reset_none"), true)
            return draw()
        end
        local choices = {}
        local actions = {}
        if has_user then
            choices[#choices + 1] = { label = lang.t("presets_reset_user", { file = file_name(preset_files.user) }) }
            actions[#choices]     = function() remove_files({ preset_files.user }) end
        end
        if #files > (has_user and 1 or 0) then
            choices[#choices + 1] = { label = lang.t("presets_reset_all", { ext = kind.ext }) }
            actions[#choices]     = function() remove_files(files) end
        end
        choices[#choices + 1] = { label = lang.t("choice_cancel") }
        for i, choice in ipairs(choices) do choice.key = tostring(i) end
        choices[1].alt = "ENTER"
        ui_choice.show(lang.t("presets_reset"), "", choices, #choices, function(idx)
            if actions[idx] then actions[idx]() end
        end, reset_lines(files))
    end

    local function move(delta)
        cursor = ui.step(navigable(visible()), cursor, delta)
        draw()
    end

    local function selected()
        local row = rows[cursor]
        if row and row.kind == "preset" and #navigable(visible()) > 0 then return row.preset end
        return nil
    end

    search = list_search.new({
        prefix = "presets",
        labels = labels,
        redraw = draw,
        move   = move,
        pick   = function(i)
            cursor = i
            toggle_preset(rows[i].preset)
        end
    })
    v:on_hide(function()
        forget_undo()
        search.close()
    end)

    local function bind()
        local function move_up() move(-1) end
        local function move_down() move(1) end

        v:bind("UP", "presets-up", move_up, {repeatable = true})
        v:bind("DOWN", "presets-down", move_down, {repeatable = true})
        v:bind("j", "presets-j", move_down, {repeatable = true})
        v:bind("k", "presets-k", move_up, {repeatable = true})
        local function toggle_selected()
            local p = selected()
            if p then toggle_preset(p) end
        end

        v:bind("TAB", "presets-tab", toggle_selected)
        v:bind("ENTER", "presets-enter", toggle_selected)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "presets-" .. n, function()
                local i = navigable(visible())[n]
                if not i then return end
                cursor = i
                toggle_preset(rows[i].preset)
            end)
        end
        v:bind("d", "presets-d", function()
            local p = selected()
            if p then delete_preset(p) end
        end)
        if kind.edit then
            v:bind("e", "presets-e", function()
                local p = selected()
                if not p then return end
                if p.file == preset_files.builtin then
                    notify.show(lang.t("presets_builtin_edit", { name = full_name(p) }), true, "warn")
                    return draw()
                end
                kind.edit(p)
            end)
            v:bind("n", "presets-n", function() kind.edit(nil) end)
        end
        v:bind("u", "presets-u", undo_delete)
        v:bind("R", "presets-reset", reset)
        v:bind("/", "presets-search", search.start)
        v:bind("ESC", "presets-esc", function()
            if search.filtering() then return search.clear() end
            cleanup()
        end)
    end

    local opened = false
    v:on_open(function()
        bind()
        if opened then return reload() end
        opened = true
        rebuild()
        draw()
    end)
    view.push(v)
end

return M
