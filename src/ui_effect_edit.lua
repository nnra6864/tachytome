local effects        = require 'src.effects'
local effect_lines   = require 'src.effect_lines'
local file_lines     = require 'src.file_lines'
local preset_files   = require 'src.preset_files'
local ui_input       = require 'src.ui_input'
local ui_list        = require 'src.ui_list'
local ui_preset_save = require 'src.ui_preset_save'
local state          = require 'src.state'
local notify         = require 'src.notify'
local theme          = require 'src.theme'
local lang           = require 'src.lang'
local ui             = require 'src.ui'
local view           = require 'src.view'

local M = {}

local INDENT  = "    "
local DEFAULT = "1"

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function read_body(p)
    local lines = file_lines.read(preset_files.path(p.file, "eff")) or {}
    local out   = {}
    for i = p.line + 1, (p.last or p.line + 1) - 1 do
        local raw     = lines[i] or ""
        local content = preset_files.strip(raw)
        out[#out + 1] = { text = content ~= "" and content or trim(raw), raw = raw }
    end
    return out
end

local function indent_of(entries)
    for _, e in ipairs(entries) do
        if e.raw and e.text ~= "" then return e.raw:match("^%s*") end
    end
    return INDENT
end

local function arg_label(arg)
    return lang.t("effects_arg_" .. (arg.name or arg.type))
end

local function arg_hint(arg)
    return lang.t("effects_hint_" .. (arg.name or arg.type))
end

function M.show(opts)
    local p       = opts.preset
    local entries = p and read_body(p) or {}
    local indent  = indent_of(entries)
    local cursor  = 1
    local sep     = state.opts.menu_path_separator
    local v       = view.new("effect_edit")

    local function texts()
        local out = {}
        for _, e in ipairs(entries) do
            if not e.unset then out[#out + 1] = e.text end
        end
        return out
    end

    local function sync()
        local real = effect_lines.duration(texts())
        for i, e in ipairs(entries) do
            if e.unset then
                if not real then return end
                table.remove(entries, i)
                if cursor > i then cursor = cursor - 1 end
                return
            end
        end
        if real then return end
        table.insert(entries, 1, { text = "duration " .. DEFAULT, unset = true })
        if #entries > 1 then cursor = cursor + 1 end
    end

    local was = table.concat(texts(), "\n")

    local function navigable()
        return ui.visible(#entries, function(i) return entries[i].text ~= "" end)
    end

    local function fix_cursor()
        local nav = navigable()
        if #nav == 0 or ui.position(nav, cursor) > 0 then return end
        local at = cursor
        cursor   = nav[1]
        for _, i in ipairs(nav) do
            if i <= at then cursor = i end
        end
    end

    local function params()
        return effect_lines.params(texts())
    end

    local function invalid()
        local known = params()
        for i, e in ipairs(entries) do
            if not e.unset and not effect_lines.check(e.text, known) then return i end
        end
        return nil
    end

    local function draw()
        sync()
        fix_cursor()
        local known = params()
        local body  = ui.list(#entries, cursor, function(i)
            local text = entries[i].text
            if entries[i].unset then
                return string.format("\\hduration%s %s", theme.c("dim_text_color"), theme.escape(lang.t("effects_edit_duration_unset", { value = DEFAULT })))
            end
            if text == "" then return "" end
            if text:match("^#") then return string.format("\\h%s%s", theme.c("dim_text_color"), theme.escape(text)) end
            local kind = effect_lines.split(text)
            local ok   = effect_lines.check(text, known)
            local line = kind and string.format("\\h%s%s%s", theme.escape(kind.key), theme.c("value_color"), theme.escape(text:sub(#kind.key + 1))) or "\\h" .. theme.escape(text)
            if not ok then line = string.format("%s\\h\\h%s!", line, theme.c("error_color")) end
            return line
        end, 2)
        local head = ui.title(opts.title)
        if not effect_lines.has_atom(texts()) then head = head .. ui.dim(lang.t("effects_edit_no_atom")) end
        local row   = entries[cursor]
        local kind  = row and effect_lines.split(row.text)
        local hints = { { "Up/Down", "navigate" }, { "Shift+Up/Down", "move" }, { "a", "add" }, { "e", "type" }, { "d", "delete" }, { "n", "save" }, { "Enter", "edit" }, { "Esc", "close" } }
        if kind then body = body .. ui.tips({ lang.t("effects_line_" .. kind.key) }) end
        v:render(head .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
    end

    local function title_for(kind, arg)
        local parts = { opts.title, kind.key }
        if arg then parts[#parts + 1] = arg_label(arg) end
        return table.concat(parts, " " .. sep .. " ")
    end

    local function ask(kind, args, i, done)
        local arg = kind.args[i]
        if not arg then return done(effect_lines.format(kind, args)) end
        local function next_arg(val)
            args[i] = val ~= "" and val or nil
            ask(kind, args, i + 1, done)
        end
        if arg.type == "anchor" then
            return ui_list.show(title_for(kind, arg), { "start", "end" }, args[i], next_arg)
        end
        if arg.type == "param" then
            local keys = {}
            for _, e in ipairs(entries) do
                local key = e.text:match("^param%s+(%S+)%s+%S")
                if key then keys[#keys + 1] = key end
            end
            if #keys == 0 then return notify.show(lang.t("effects_edit_no_params"), true, "warn") end
            return ui_list.show(title_for(kind, arg), keys, args[i], next_arg)
        end
        local known = params()
        ui_input.show({
            title       = title_for(kind, arg),
            text        = args[i],
            hint        = arg_hint(arg),
            allow_space = arg.type == "text" or arg.type == "easing",
            preview     = function(input)
                local val = trim(input)
                if val == "" or effect_lines.check_value(arg, val, known) then return "" end
                return lang.t("value_invalid", { label = arg_label(arg), value = val })
            end,
            on_submit   = function(input)
                local val = trim(input)
                if not effect_lines.check_value(arg, val, known) then
                    notify.show(lang.t("value_invalid", { label = arg_label(arg), value = val }), true, "warn")
                    args[i] = val ~= "" and val or args[i]
                    return ask(kind, args, i, done)
                end
                next_arg(val)
            end
        })
    end

    local function put(at, text, replace)
        if replace then
            if entries[at].text == text and not entries[at].unset then return end
            entries[at] = { text = text }
        else
            table.insert(entries, at, { text = text })
        end
        cursor = at
    end

    local function ask_duration()
        local current = effect_lines.duration(texts())
        local arg     = { type = "duration" }
        ui_input.show({
            title     = string.format("%s %s %s", opts.title, sep, lang.t("effects_edit_duration")),
            text      = current or DEFAULT,
            hint      = lang.t("effects_hint_effect_duration"),
            preview   = function(input)
                local val = trim(input)
                if effect_lines.check_value(arg, val, {}) then return "" end
                return lang.t("value_invalid", { label = arg_label(arg), value = val })
            end,
            on_submit = function(input)
                local val = trim(input)
                if not effect_lines.check_value(arg, val, {}) then
                    notify.show(lang.t("value_invalid", { label = arg_label(arg), value = val }), true, "warn")
                    return ask_duration()
                end
                local target = nil
                for i, e in ipairs(entries) do
                    if e.unset or e.text:match("^duration%s") then target = i end
                end
                put(target, "duration " .. val, true)
            end
        })
    end

    local function add()
        local at    = entries[cursor] and cursor + 1 or #entries + 1
        local items = {}
        for i, kind in ipairs(effect_lines.kinds) do items[i] = kind.key end
        ui_list.show(string.format("%s %s %s", opts.title, sep, lang.t("effects_edit_add")), items, nil, function(key)
            local kind = effect_lines.kind(key)
            ask(kind, {}, 1, function(text)
                put(at, text)
                if kind.timed then ask_duration() end
            end)
        end, nil, { describe = function(i) return { lang.t("effects_line_" .. items[i]) } end, action = "add" })
    end

    local function type_line(at, text)
        local known = params()
        ui_input.show({
            title       = string.format("%s %s %s", opts.title, sep, lang.t("effects_edit_line")),
            text        = text,
            hint        = lang.t("effects_hint_line"),
            allow_space = true,
            preview     = function(input)
                local val = trim(input)
                if val == "" or effect_lines.check(val, known) then return "" end
                return lang.t("effects_edit_bad_line", { line = val })
            end,
            on_submit   = function(input)
                local val = trim(input)
                if val == "" then return end
                if not effect_lines.check(val, known) then
                    notify.show(lang.t("effects_edit_bad_line", { line = val }), true, "warn")
                    return type_line(at, val)
                end
                put(at, val, entries[at] ~= nil and text ~= nil)
            end
        })
    end

    local function edit_line()
        local e = entries[cursor]
        if not e then return notify.show(lang.t("effects_edit_empty"), true) end
        local kind, args = effect_lines.split(e.text)
        if not kind then return type_line(cursor, e.text) end
        local at = cursor
        ask(kind, args, 1, function(text) put(at, text, true) end)
    end

    local function type_row()
        local e = entries[cursor]
        if not e then return type_line(#entries + 1) end
        type_line(cursor, e.text)
    end

    local function delete_line()
        if not entries[cursor] then return notify.show(lang.t("effects_edit_empty"), true) end
        if entries[cursor].unset then return notify.show(lang.t("effects_edit_duration_none"), true) end
        table.remove(entries, cursor)
        if cursor > #entries then cursor = #entries end
        if cursor < 1 then cursor = 1 end
        draw()
    end

    local function move_line(delta)
        local j = cursor + delta
        if not entries[cursor] or not entries[j] then return end
        entries[cursor], entries[j] = entries[j], entries[cursor]
        cursor                      = j
        draw()
    end

    local function body_lines()
        local out = {}
        for _, e in ipairs(entries) do
            if not e.unset then out[#out + 1] = e.raw or (e.text == "" and "" or indent .. e.text) end
        end
        return out
    end

    local function drop()
        v:close()
    end

    local function cleanup()
        if v.active then v:close() end
    end

    local function save()
        local bad = invalid()
        if bad then
            cursor = bad
            notify.show(lang.t("effects_edit_bad_line", { line = entries[bad].text }), true, "warn")
            return draw()
        end
        if not effect_lines.has_atom(texts()) then
            notify.show(lang.t("effects_edit_no_atom"), true, "warn")
            return draw()
        end
        ui_preset_save.show({
            heading  = opts.title,
            block    = body_lines(),
            preset   = p,
            on_saved = drop,
            kind     = {
                ext        = "eff",
                block      = true,
                all        = effects.all,
                reload     = effects.reload_presets,
                valid_name = effects.valid_name,
                name_hint  = lang.t("hint_effect_name")
            }
        })
    end

    local function leave()
        ui_preset_save.leave({ preset = p, was = was }, table.concat(texts(), "\n"), save, drop, cleanup)
    end

    v:on_open(function()
        local function move(delta)
            cursor = ui.step(navigable(), cursor, delta)
            draw()
        end

        v:bind("UP", "fxe-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "fxe-down", function() move(1) end, {repeatable = true})
        v:bind("k", "fxe-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "fxe-j", function() move(1) end, {repeatable = true})
        v:bind("shift+UP", "fxe-move-up", function() move_line(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "fxe-move-down", function() move_line(1) end, {repeatable = true})
        v:bind("K", "fxe-K", function() move_line(-1) end, {repeatable = true})
        v:bind("J", "fxe-J", function() move_line(1) end, {repeatable = true})
        v:bind("ENTER", "fxe-enter", edit_line)
        v:bind("a", "fxe-a", add)
        v:bind("e", "fxe-e", type_row)
        v:bind("d", "fxe-d", delete_line)
        v:bind("n", "fxe-n", save)
        v:bind("ESC", "fxe-esc", leave)
        draw()
    end)
    view.push(v)
end

return M
