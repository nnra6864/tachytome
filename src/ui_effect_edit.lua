local effects        = require 'src.effects'
local drafts         = require 'src.drafts'
local effect_lines   = require 'src.effect_lines'
local file_lines     = require 'src.file_lines'
local preset_files   = require 'src.preset_files'
local ui_input       = require 'src.ui_input'
local ui_list        = require 'src.ui_list'
local ui_keyframes   = require 'src.ui_keyframes'
local keyframes      = require 'src.keyframes'
local ui_preset_edit = require 'src.ui_preset_edit'
local ui_preset_save = require 'src.ui_preset_save'
local list_search    = require 'src.list_search'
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

local function effect_kind()
    return {
        ext        = "eff",
        block      = true,
        all        = effects.all,
        reload     = effects.reload_presets,
        valid_name = effects.valid_name,
        name_hint  = lang.t("hint_effect_name")
    }
end

function M.show(opts)
    local session = opts.lines ~= nil
    local p       = opts.preset
    local entries = p and read_body(p) or {}
    if session then
        entries = {}
        for _, text in ipairs(opts.lines) do entries[#entries + 1] = { text = text } end
    end
    local indent  = indent_of(entries)
    local meta    = ui_preset_edit.new({ kind = effect_kind(), preset = not session and p or nil, draft = opts.draft and opts.draft.meta })
    local draft   = not session and drafts.new("eff")
    local cursor  = 1
    local v       = view.new("effect_edit", draft and draft.drop)
    local rows    = {}
    local search

    local function texts()
        local out = {}
        for _, e in ipairs(entries) do
            if not e.unset then out[#out + 1] = e.text end
        end
        return out
    end

    local was = table.concat(texts(), "\n")
    if opts.draft then
        entries = {}
        for _, e in ipairs(opts.draft.lines) do entries[#entries + 1] = { text = e.text, raw = e.raw } end
    end

    local function store()
        if not draft or not v.active then return end
        local lines = {}
        for _, e in ipairs(entries) do
            if not e.unset then lines[#lines + 1] = { text = e.text, raw = e.raw } end
        end
        draft.update(table.concat(texts(), "\n") ~= was or meta.changed(), meta.label(), { preset = meta.preset(), meta = meta.values(), lines = lines })
    end

    local function timed()
        for _, text in ipairs(texts()) do
            local kind = effect_lines.split(text)
            if kind and kind.timed then return true end
        end
        return false
    end

    local function sync()
        local list = texts()
        local want = {
            duration = timed() and not effect_lines.duration(list),
            tracks   = session and effect_lines.has_audio(list) and not effect_lines.tracks(list)
        }
        for i = #entries, 1, -1 do
            local e = entries[i]
            if e.unset then
                if want[e.unset] then
                    want[e.unset] = false
                else
                    table.remove(entries, i)
                end
            end
        end
        if want.tracks then table.insert(entries, 1, { text = "tracks", unset = "tracks" }) end
        if want.duration then table.insert(entries, 1, { text = "duration " .. DEFAULT, unset = "duration" }) end
    end

    local function rebuild()
        local row = rows[cursor]
        sync()
        rows = {}
        if not session then
            for _, field in ipairs(meta.fields()) do rows[#rows + 1] = { field = field } end
            rows[#rows + 1] = { gap = true }
        end
        for _, e in ipairs(entries) do rows[#rows + 1] = { entry = e } end
        if row then
            for i, r in ipairs(rows) do
                if (row.field and r.field == row.field) or (row.entry and r.entry == row.entry) then cursor = i end
            end
        end
        if cursor > #rows then cursor = #rows end
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.field and meta.text(row.field) or row.entry and (row.entry.unset or row.entry.text) or "" end
        return out
    end

    local function visible()
        if not search.filtering() then return ui.visible(#rows, function() return true end) end
        local names = labels()
        return ui.visible(#rows, function(i) return search.keep(names[i]) end)
    end

    local function navigable()
        local out = {}
        for _, i in ipairs(visible()) do
            if not rows[i].gap and not (rows[i].entry and rows[i].entry.text == "") then out[#out + 1] = i end
        end
        return out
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

    local function index_of(e)
        for i, other in ipairs(entries) do
            if other == e then return i end
        end
        return nil
    end

    local function current()
        local row = rows[cursor]
        return row and row.entry, row and row.entry and index_of(row.entry)
    end

    local function focus(e)
        rebuild()
        for i, r in ipairs(rows) do
            if r.entry == e then cursor = i end
        end
    end

    local function params()
        return effect_lines.params(texts())
    end

    local function invalid()
        local known = params()
        for _, e in ipairs(entries) do
            if not e.unset and not effect_lines.check(e.text, known) then return e end
        end
        return nil
    end

    local function keyed_value(kind, args)
        local rows = keyframes.split(args[kind.keyframes] or "")
        if not rows then return nil end
        local dim   = theme.c("dim_text_color")
        local value = theme.c("value_color")
        local parts = {}
        for i, row in ipairs(rows) do
            local curve = i > 1 and rows[i - 1].curve
            local text  = theme.escape(row.value .. "@" .. row.time)
            if curve then text = string.format("%s(%s) %s%s", dim, theme.escape(curve), value, text) end
            parts[#parts + 1] = text
        end
        local out = {}
        for i = 1, kind.keyframes - 1 do out[#out + 1] = theme.escape(args[i] or "") end
        out[#out + 1] = table.concat(parts, string.format("%s,%s ", dim, value))
        for i = kind.keyframes + 1, #kind.args do
            if args[i] then out[#out + 1] = theme.escape(args[i]) end
        end
        return " " .. table.concat(out, " ")
    end

    local function entry_line(e, known, labels)
        local text = e.text
        if e.unset then
            local note = lang.t("effects_edit_" .. e.unset .. "_unset", { value = DEFAULT })
            return string.format("\\h%s%s %s", e.unset, theme.c("dim_text_color"), theme.escape(note))
        end
        if text == "" then return "" end
        if text:match("^#") then return string.format("\\h%s%s", theme.c("dim_text_color"), theme.escape(text)) end
        local kind, args = effect_lines.split(text)
        local rest       = kind and (kind.keyframes and keyed_value(kind, args) or theme.escape(text:sub(#kind.key + 1)))
        local line       = kind and string.format("\\h%s%s%s", theme.escape(kind.key), theme.c("value_color"), rest) or "\\h" .. theme.escape(text)
        if not effect_lines.check(text, known) then line = string.format("%s\\h\\h%s!", line, theme.c("error_color")) end
        local param = kind and kind.key == "param" and args[1]
        local label = param and labels[param]
        if label and label ~= param then line = string.format("%s\\h\\h%s%s", line, theme.c("dim_text_color"), theme.escape(label)) end
        return line
    end

    local function draw()
        rebuild()
        fix_cursor()
        store()
        local known  = params()
        local labels = effect_lines.param_labels(texts())
        local vis    = visible()
        local body   = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            if row.gap then return "" end
            if row.field then return meta.line(row.field) end
            return entry_line(row.entry, known, labels)
        end, 2)
        if #vis == 0 then body = search.empty() end
        local head = search.title(v:path(opts.title))
        if not effect_lines.has_atom(texts()) then head = head .. ui.dim(lang.t("effects_edit_no_atom")) end
        local e     = current()
        local kind  = e and effect_lines.split(e.text)
        local hints = { { "Up/Down", "navigate" }, { "a", "add" }, { "s", session and "save_as" or "save" }, { "Enter", "edit" }, { "Esc", session and "apply" or "close" } }
        if e then
            if not search.filtering() then hints[#hints + 1] = { "Shift+Up/Down", "move" } end
            hints[#hints + 1] = { "e", "type" }
            hints[#hints + 1] = { "d", "delete" }
        end
        hints[#hints + 1] = { "/", "search" }
        if kind and #vis > 0 then body = body .. ui.tips({ lang.t("effects_line_" .. kind.key) }) end
        v:render(head .. "\\N" .. body .. "\\N" .. ui.tooltip(search.hints(hints)))
    end

    local function title_for(kind, arg)
        return { kind.key, arg and arg_label(arg) }
    end

    local function ask_arg(kind, args, i, done)
        local arg = kind.args[i]
        local function set(val)
            args[i] = val ~= "" and val or nil
            done(args)
        end
        if arg.type == "anchor" then
            return ui_list.show(title_for(kind, arg), { "start", "end" }, args[i], set)
        end
        if arg.type == "param" then
            local keys = {}
            for key in pairs(params()) do keys[#keys + 1] = key end
            table.sort(keys)
            if #keys == 0 then return notify.show(lang.t("effects_edit_no_params"), true, "warn") end
            return ui_list.show(title_for(kind, arg), keys, args[i], set)
        end
        if arg.type == "keyframes" then
            return ui_keyframes.show({
                title        = title_for(kind, arg),
                text         = args[i] or arg.init,
                params       = params(),
                curve_params = effect_lines.curve_params(texts()),
                on_done      = set
            })
        end
        local known = params()
        ui_input.show({
            title       = title_for(kind, arg),
            text        = args[i],
            hint        = arg_hint(arg),
            allow_space = arg.type == "text" or arg.type == "easing" or arg.type == "keyframes" or arg.type == "tracks",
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
                    return ask_arg(kind, args, i, done)
                end
                set(val)
            end
        })
    end

    local function ask_missing(kind, args, done)
        for i, arg in ipairs(kind.args) do
            if not args[i] and not arg.optional then
                return ask_arg(kind, args, i, function(filled) ask_missing(kind, filled, done) end)
            end
        end
        done(effect_lines.format(kind, args))
    end

    local function replace(e, text)
        local i = index_of(e)
        if not i or (e.text == text and not e.unset) then return end
        entries[i] = { text = text }
        focus(entries[i])
    end

    local function add()
        local _, i  = current()
        local at    = i and i + 1 or #entries + 1
        local items = {}
        for k, kind in ipairs(effect_lines.add_kinds) do items[k] = kind.key end
        ui_list.show(lang.t("add"), items, nil, function(key)
            local kind = effect_lines.add_kind(key)
            local args = {}
            for k, arg in ipairs(kind.args) do args[k] = arg.init end
            ask_missing(kind, args, function(text)
                table.insert(entries, at, { text = text })
                focus(entries[at])
            end)
        end, nil, { describe = function(k) return { lang.t("effects_line_" .. items[k]) } end, action = "add" })
    end

    local function type_line(e, typed)
        local known = params()
        ui_input.show({
            title       = lang.t("line"),
            text        = typed or (e and e.text),
            hint        = lang.t("effects_hint_line"),
            allow_space = true,
            preview     = function(input)
                local val = trim(input)
                if val == "" or effect_lines.check(val, known) then return "" end
                return lang.t("bad_line", { line = val })
            end,
            on_submit   = function(input)
                local val = trim(input)
                if val == "" then return end
                if not effect_lines.check(val, known) then
                    notify.show(lang.t("bad_line", { line = val }), true, "warn")
                    return type_line(e, val)
                end
                if e and index_of(e) then return replace(e, val) end
                entries[#entries + 1] = { text = val }
                focus(entries[#entries])
            end
        })
    end

    local function edit_row()
        local row = rows[cursor]
        if not row then return end
        if row.field then return meta.edit(row.field) end
        local e          = row.entry
        local kind, args = effect_lines.split(e.text)
        if not kind then return type_line(e) end
        local function done(filled) replace(e, effect_lines.format(kind, filled)) end
        if #kind.args == 1 then return ask_arg(kind, args, 1, done) end
        local items = {}
        for k, arg in ipairs(kind.args) do items[k] = arg_label(arg) end
        ui_list.show(title_for(kind), items, nil, function(_, k)
            ask_arg(kind, args, k, done)
        end, nil, { detail = function(k) return theme.escape(args[k] or kind.args[k].default or lang.t("value_none")) end, action = "edit" })
    end

    local function type_row()
        local e = current()
        if not e then return notify.show(lang.t("effects_edit_pick_line"), true) end
        type_line(e)
    end

    local function delete_line()
        local e, i = current()
        if not e then return notify.show(lang.t("effects_edit_pick_line"), true) end
        if e.unset then return notify.show(lang.t("effects_edit_" .. e.unset .. "_none"), true) end
        table.remove(entries, i)
        draw()
    end

    local function move_line(delta)
        if search.filtering() then return end
        local e, i = current()
        local j    = i and i + delta
        if not e or not entries[j] then return end
        entries[i], entries[j] = entries[j], entries[i]
        focus(e)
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

    local function usable()
        local bad = invalid()
        if bad then
            focus(bad)
            notify.show(lang.t("bad_line", { line = bad.text }), true, "warn")
            draw()
            return false
        end
        if not effect_lines.has_atom(texts()) then
            notify.show(lang.t("effects_edit_no_atom"), true, "warn")
            draw()
            return false
        end
        return true
    end

    local function save()
        if not usable() then return end
        meta.save({ block = body_lines() }, session and draw or drop)
    end

    local function apply()
        local now = table.concat(texts(), "\n")
        if now ~= was and not usable() then return end
        v:close(function()
            if now ~= was then opts.on_apply(texts()) end
        end)
    end

    local function leave()
        if session then return apply() end
        meta.leave(was, table.concat(texts(), "\n"), save, drop, cleanup)
    end

    local function move(delta)
        cursor = ui.step(navigable(), cursor, delta)
        draw()
    end

    search = list_search.new({
        prefix = "fxe",
        labels = labels,
        redraw = draw,
        move   = move,
        pick   = function(i)
            cursor = i
            draw()
        end
    })
    v:on_hide(search.close)

    v:on_open(function()

        v:bind("UP", "fxe-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "fxe-down", function() move(1) end, {repeatable = true})
        v:bind("k", "fxe-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "fxe-j", function() move(1) end, {repeatable = true})
        v:bind("shift+UP", "fxe-move-up", function() move_line(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "fxe-move-down", function() move_line(1) end, {repeatable = true})
        v:bind("K", "fxe-K", function() move_line(-1) end, {repeatable = true})
        v:bind("J", "fxe-J", function() move_line(1) end, {repeatable = true})
        v:bind("ENTER", "fxe-enter", edit_row)
        v:bind("a", "fxe-a", add)
        v:bind("e", "fxe-e", type_row)
        v:bind("d", "fxe-d", delete_line)
        v:bind("s", "fxe-s", save)
        v:bind("/", "fxe-search", search.start)
        v:bind("ESC", "fxe-esc", function()
            if search.filtering() then return search.clear() end
            leave()
        end)
        draw()
    end)
    view.push(v)
end

function M.recover(data)
    local p = data.preset and ui_preset_save.find(effect_kind(), data.preset.file, data.preset.name)
    M.show({ preset = p, draft = data, title = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new") })
end

return M
