local fmt            = require 'src.fmt'
local menus          = require 'src.menus'
local menu_doc       = require 'src.menu_doc'
local drafts         = require 'src.drafts'
local file_lines     = require 'src.file_lines'
local platform       = require 'src.platform'
local state          = require 'src.state'
local notify         = require 'src.notify'
local theme          = require 'src.theme'
local lang           = require 'src.lang'
local ui             = require 'src.ui'
local ui_input       = require 'src.ui_input'
local ui_list        = require 'src.ui_list'
local ui_preset_save = require 'src.ui_preset_save'
local list_search    = require 'src.list_search'
local view           = require 'src.view'

local M = {}

local SEPARATOR = "\1separator"
local SHOW      = "\1show"

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function action_label(action)
    if menus.actions[action] then return lang.t("menu_" .. action) end
    if lang.has("submenu_" .. action) then return lang.t("submenu_" .. action) end
    return (action:gsub("_", " "):gsub("^%l", string.upper))
end

local function custom_label(text)
    if not text or text == "" then return nil end
    local key, rest = lang.label_text(text)
    if key and lang.has(key) then return lang.t(key) end
    return rest ~= "" and rest or nil
end

local function show_label(name)
    if menus.actions[name] then return lang.t("menu_" .. name) end
    return lang.field("opt_" .. name, "name") or name
end

local function block_error(name)
    if not name or name == "" or name:find("[%s{}#]") then return lang.t("menu_edit_bad_name") end
    if menus.actions[name] then return lang.t("menu_edit_action_name", { name = name }) end
    return nil
end

function M.show(opts)
    local file       = opts.name .. "." .. menus.ext
    local path       = menus.path(opts.name)
    local lines, eol = file_lines.read(path)
    local doc        = menu_doc.parse(lines or {})
    local was        = table.concat(menu_doc.lines(doc), "\n")
    if opts.draft then doc = menu_doc.parse(opts.draft.lines) end
    local levels     = { { node = doc, depth = 0, cursor = 1 } }
    local draft      = not menus.is_builtin(opts.name) and drafts.new("menu")
    local v          = view.new("menu_edit", draft and draft.drop)
    local rows       = {}
    local key_width  = 0
    local search

    local function level()
        return levels[#levels]
    end

    local function base_blocks()
        local base = menu_doc.base(doc)
        return base and base ~= opts.name and menus.blocks(base) or nil
    end

    local function known_menus()
        local out  = {}
        local seen = {}
        for _, name in ipairs(menu_doc.block_names(doc)) do
            seen[name]    = true
            out[#out + 1] = name
        end
        local base = base_blocks()
        for _, b in ipairs(base and base.list or {}) do
            if not seen[b.name] then
                seen[b.name]  = true
                out[#out + 1] = b.name
            end
        end
        return out, seen
    end

    local function valid_target(action)
        local _, seen = known_menus()
        return menus.actions[action] or (seen[action] and action ~= menus.root)
    end

    local function show_ok(name)
        return menus.actions[name] or state.opts[name] ~= nil
    end

    local function node_ok(node, depth)
        local kind = menu_doc.kind(node, depth)
        if kind == "invalid" then return false end
        if kind == "block" then
            local name = menu_doc.name(node)
            return name ~= nil and not menus.actions[name]
        end
        if kind == "submenu" then return menus.split_submenu(node.text) ~= nil end
        if kind == "show" then
            for _, name in ipairs(menus.show_names(node.text)) do
                if not show_ok(name) then return false end
            end
            return true
        end
        if kind == "entry" then
            local f = menus.split(node.text)
            return f.unbind or f.hide_seq or valid_target(f.action)
        end
        return true
    end

    local function rebuild()
        local lv  = level()
        local row = rows[lv.cursor]
        rows      = {}
        if lv.depth == 0 then
            rows[#rows + 1] = { field = "base" }
            rows[#rows + 1] = { gap = true }
            local have      = {}
            for _, node in ipairs(doc.children) do
                local kind = menu_doc.kind(node, 0)
                if kind == "block" or kind == "invalid" then rows[#rows + 1] = { node = node } end
                if kind == "block" and menu_doc.name(node) then have[menu_doc.name(node)] = true end
            end
            local base = base_blocks()
            for _, b in ipairs(base and base.list or {}) do
                if not have[b.name] then rows[#rows + 1] = { virtual = b.name } end
            end
        else
            local fields = lv.depth == 1 and { "name" } or { "keys", "name", "label", "hidden" }
            for _, field in ipairs(fields) do rows[#rows + 1] = { field = field } end
            rows[#rows + 1] = { gap = true }
            for _, node in ipairs(lv.node.children) do rows[#rows + 1] = { node = node } end
        end
        if row then
            for i, r in ipairs(rows) do
                if (row.node and r.node == row.node) or (row.field and r.field == row.field) or (row.virtual and r.virtual == row.virtual) then lv.cursor = i end
            end
        end
        if lv.cursor > #rows then lv.cursor = #rows end
    end

    local function row_text(row, depth)
        if row.field then return lang.t("menu_edit_" .. row.field) end
        if row.virtual then return row.virtual end
        if not row.node then return "" end
        local node = row.node
        local kind = menu_doc.kind(node, depth)
        if kind == "block" then return menu_doc.name(node) or node.text end
        if kind == "blank" then return lang.t("menu_edit_separator") end
        if kind == "comment" then return node.line end
        if kind == "show" then return lang.t("menu_edit_show") .. " " .. node.text end
        local f = (kind == "submenu" and menus.split_submenu(node.text)) or (kind == "entry" and menus.split(node.text))
        if not f then return node.text or node.line or "" end
        return string.format("%s %s", f.seq, custom_label(f.label) or action_label(f.action))
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row_text(row, level().depth) end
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
            if not rows[i].gap then out[#out + 1] = i end
        end
        return out
    end

    local function fix_cursor()
        local lv  = level()
        local nav = navigable()
        if #nav == 0 or ui.position(nav, lv.cursor) > 0 then return end
        local at  = lv.cursor
        lv.cursor = nav[1]
        for _, i in ipairs(nav) do
            if i <= at then lv.cursor = i end
        end
    end

    local function focus(node)
        rebuild()
        for i, r in ipairs(rows) do
            if r.node == node then level().cursor = i end
        end
    end

    local function current()
        local row = rows[level().cursor]
        return row and row.node
    end

    local function index_of(node)
        for i, other in ipairs(level().node.children) do
            if other == node then return i end
        end
        return nil
    end

    local function dim(text)
        return string.format("%s%s", theme.c("dim_text_color"), theme.escape(text))
    end

    local function value(text)
        return string.format("%s%s", theme.c("value_color"), theme.escape(text))
    end

    local function field_text(field)
        local lv   = level()
        local head = lv.depth > 1 and menus.split_submenu(lv.node.text)
        local val  = nil
        if field == "base" then
            val = menu_doc.base(doc)
        elseif field == "name" then
            val = lv.depth == 1 and menu_doc.name(lv.node) or head and head.action
        elseif field == "keys" then
            val = head and head.seq
        elseif field == "label" then
            val = head and custom_label(head.label)
        elseif field == "hidden" then
            return string.format("%s > %s%s", theme.escape(lang.t("menu_edit_hidden")), theme.c(head and head.hide and "on_color" or "off_color"), head and head.hide and state.opts.on_text or state.opts.off_text)
        end
        local shown = val and value(val) or dim(lang.t("presets_not_set"))
        return string.format("%s > %s", theme.escape(lang.t("menu_edit_" .. field)), shown)
    end

    local function shown_keys(node)
        local f = node.children and menus.split_submenu(node.text) or menus.split(node.text)
        if not f then return nil end
        return (f.add and "+" or "") .. f.seq
    end

    local function keys_text(text)
        return string.rep("\\h", key_width - fmt.text_len(text)) .. theme.escape(text)
    end

    local function entry_text(node)
        local f = menus.split(node.text)
        if f.unbind then return string.format("%s -> %s", keys_text(f.seq), dim(f.action)) end
        if f.hide_seq then return string.format("%s -> %s", keys_text(f.seq), dim(lang.t("menu_edit_hidden"))) end
        local label = custom_label(f.label) or action_label(f.action)
        local line  = string.format("%s -> %s", keys_text(shown_keys(node)), theme.escape(label))
        if not menus.actions[f.action] then line = line .. " >" end
        if label ~= action_label(f.action) then line = line .. "\\h\\h" .. dim(f.action) end
        if f.hide then line = line .. "\\h\\h" .. dim(lang.t("menu_edit_hidden")) end
        return line
    end

    local function node_text(node, depth)
        local kind = menu_doc.kind(node, depth)
        local line = nil
        if kind == "block" then
            local name = menu_doc.name(node) or node.text
            local note = name == menus.root and lang.t("menu_edit_main") or lang.t("menu_edit_items", { count = #node.children })
            line       = theme.escape(name) .. "\\h\\h" .. dim(note)
        elseif kind == "submenu" then
            local f = menus.split_submenu(node.text)
            line    = f and string.format("%s -> %s >", keys_text(f.seq), theme.escape(custom_label(f.label) or action_label(f.action))) or theme.escape(node.text)
            if f and f.hide then line = line .. "\\h\\h" .. dim(lang.t("menu_edit_hidden")) end
        elseif kind == "blank" then
            line = dim(lang.t("menu_edit_separator"))
        elseif kind == "comment" then
            line = dim(node.line)
        elseif kind == "show" then
            local names = {}
            for i, name in ipairs(menus.show_names(node.text)) do names[i] = show_label(name) end
            line = string.format("%s > %s", theme.escape(lang.t("menu_edit_show")), #names > 0 and value(table.concat(names, " · ")) or dim(lang.t("value_none")))
        elseif kind == "entry" then
            line = entry_text(node)
        else
            line = theme.escape(node.line)
        end
        if not node_ok(node, depth) then line = string.format("%s\\h\\h%s!", line, theme.c("error_color")) end
        return line
    end

    local function title()
        local parts = { file }
        for i = 2, #levels do
            local node = levels[i].node
            local f    = levels[i].depth > 1 and menus.split_submenu(node.text)
            parts[#parts + 1] = f and (custom_label(f.label) or action_label(f.action)) or menu_doc.name(node) or node.text
        end
        return parts
    end

    local function store()
        if not draft or not v.active then return end
        local lines = menu_doc.lines(doc)
        draft.update(table.concat(lines, "\n") ~= was, file, { name = opts.name, lines = lines })
    end

    local function draw()
        rebuild()
        fix_cursor()
        store()
        local lv  = level()
        key_width = 0
        for _, row in ipairs(rows) do
            local keys = row.node and lv.depth > 0 and shown_keys(row.node)
            if keys then key_width = math.max(key_width, fmt.text_len(keys)) end
        end
        local vis  = visible()
        local body = ui.list(#vis, ui.position(vis, lv.cursor), function(k)
            local row = rows[vis[k]]
            if row.gap then return "" end
            if row.field then return field_text(row.field) end
            if row.virtual then return dim(row.virtual) .. "\\h\\h" .. dim(lang.t("menu_edit_from_base", { base = menu_doc.base(doc) })) end
            return node_text(row.node, lv.depth)
        end, 2)
        if #vis == 0 then body = search.empty() end
        local row   = #vis > 0 and rows[lv.cursor] or nil
        local hints = { { "Up/Down", "navigate" }, { "Enter", "edit" }, { "a", "add" } }
        if row and row.node then
            if not search.filtering() then hints[#hints + 1] = { "Shift+Up/Down", "move" } end
            if lv.depth > 0 then hints[#hints + 1] = { "e", "type" } end
            hints[#hints + 1] = { "d", "delete" }
        end
        hints[#hints + 1] = { "s", "save" }
        hints[#hints + 1] = { "/", "search" }
        hints[#hints + 1] = { "Esc", lv.depth > 0 and "back" or "close" }
        local tips = nil
        if row and row.virtual then
            tips = { lang.t("menu_edit_tip_virtual", { base = menu_doc.base(doc) }) }
        elseif lv.depth == 1 and menu_doc.base(doc) and base_blocks() and base_blocks().map[menu_doc.name(lv.node) or ""] then
            tips = { lang.t("menu_edit_tip_patch", { base = menu_doc.base(doc) }) }
        end
        if tips then body = body .. ui.tips(tips) end
        v:render(search.title(v:path(title())) .. "\\N" .. body .. "\\N" .. ui.tooltip(search.hints(hints)))
    end

    local function push(node, depth)
        levels[#levels + 1] = { node = node, depth = depth, cursor = 1 }
        search.close()
        draw()
    end

    local function siblings()
        return level().node.children
    end

    local function ask(o)
        ui_input.show({
            title       = o.title,
            text        = o.text,
            hint        = o.hint,
            allow_space = o.allow_space,
            preview     = function(input)
                local val = trim(input)
                return val ~= "" and o.check(val) or ""
            end,
            on_submit   = function(input)
                local val = trim(input)
                local err = (val ~= "" or not o.empty) and o.check(val)
                if err then
                    notify.show(err, true, "warn")
                    o.text = input
                    return ask(o)
                end
                o.done(val)
            end
        })
    end

    local function keys_error(nodes, except)
        return function(val)
            if not menus.split(val .. " x") then return lang.t("menu_edit_bad_keys") end
            local other = menu_doc.taken_by(nodes, val, except)
            if other then return lang.t("menu_edit_key_taken", { keys = menu_doc.seq(other) }) end
            return nil
        end
    end

    local function name_check(except)
        return function(val)
            local err = block_error(val)
            if err then return err end
            if val ~= except and menu_doc.block(doc, val) then return lang.t("name_taken", { name = val }) end
            return nil
        end
    end

    local function target_items(with_extra)
        local items = {}
        local names = known_menus()
        local block = levels[2] and menu_doc.name(levels[2].node)
        for _, name in ipairs(menus.action_list) do items[#items + 1] = name end
        for _, name in ipairs(names) do
            if name ~= menus.root and name ~= block then items[#items + 1] = name end
        end
        if with_extra then
            items[#items + 1] = SEPARATOR
            items[#items + 1] = SHOW
        end
        return items, {
            label  = function(item)
                if item == SEPARATOR then return lang.t("menu_edit_separator") end
                if item == SHOW then return lang.t("menu_edit_show") end
                if menus.actions[item] then return action_label(item) end
                return action_label(item) .. " >"
            end,
            detail = function(i)
                local item = items[i]
                if item == SEPARATOR or item == SHOW then return "" end
                return theme.escape(item)
            end
        }
    end

    local function pick_target(title_key, current_action, done, with_extra)
        local items, o = target_items(with_extra)
        ui_list.show(lang.t(title_key), items, current_action, done, nil, { label = o.label, detail = o.detail, action = with_extra and "add" or "select" })
    end

    local function set_line(node, line)
        menu_doc.set(node, line)
        focus(node)
        draw()
    end

    local function set_entry(node, f)
        set_line(node, menu_doc.entry_line(siblings(), f))
    end

    local function edit_head(field)
        local lv = level()
        local f  = menus.split_submenu(lv.node.text)
        if not f then return end
        local function write()
            local parts = {}
            if f.hide then parts[#parts + 1] = "hide" end
            parts[#parts + 1] = f.seq
            parts[#parts + 1] = f.action
            if f.label ~= "" then parts[#parts + 1] = f.label end
            menu_doc.set(lv.node, table.concat(parts, " ") .. " {")
            draw()
        end
        local parent = levels[#levels - 1].node.children
        if field == "keys" then
            return ask({ title = { lang.t("menu_edit_keys") }, text = f.seq, hint = lang.t("menu_edit_hint_keys"), check = keys_error(parent, lv.node), done = function(val)
                f.seq = val
                write()
            end })
        end
        if field == "name" then
            return ask({ title = { lang.t("field_name") }, text = f.action, hint = lang.t("menu_edit_hint_name"), check = block_error, done = function(val)
                f.action = val
                write()
            end })
        end
        if field == "label" then
            return ask({ title = { lang.t("menu_edit_label") }, text = f.label, hint = lang.t("menu_edit_hint_label"), allow_space = true, empty = true, check = function() return nil end, done = function(val)
                f.label = val
                write()
            end })
        end
        f.hide = not f.hide
        write()
    end

    local function edit_base()
        local items = { "" }
        for _, name in ipairs(menus.names()) do
            if name ~= opts.name then items[#items + 1] = name end
        end
        ui_list.show(lang.t("menu_edit_base"), items, menu_doc.base(doc) or "", function(name)
            menu_doc.set_base(doc, name ~= "" and name or nil)
            draw()
        end, nil, { label = function(item) return item == "" and lang.t("value_none") or item end })
    end

    local function edit_field(field)
        if field == "base" then return edit_base() end
        local lv = level()
        if lv.depth > 1 then return edit_head(field) end
        local name = menu_doc.name(lv.node)
        ask({ title = { lang.t("field_name") }, text = name, hint = lang.t("menu_edit_hint_name"), check = name_check(name), done = function(val)
            if val == name then return draw() end
            menu_doc.rename(doc, name, val)
            draw()
        end })
    end

    local function type_line(node, typed)
        local depth = level().depth
        ask({
            title       = { lang.t("line") },
            text        = typed or (node and node.line),
            hint        = lang.t("menu_edit_hint_line"),
            allow_space = true,
            empty       = true,
            check       = function(val)
                if val:sub(1, 1) == "#" then return nil end
                local probe = menu_doc.new(val, val:find("{$") ~= nil)
                if probe.children or not node_ok(probe, depth) then return lang.t("bad_line", { line = val }) end
                return nil
            end,
            done        = function(val)
                if node and index_of(node) then return set_line(node, val) end
                local nodes = siblings()
                nodes[#nodes + 1] = menu_doc.new(val)
                focus(nodes[#nodes])
                draw()
            end
        })
    end

    local function edit_entry(node)
        local f = menus.split(node.text)
        if f.unbind or f.hide_seq then return type_line(node) end
        local items  = { "keys", "action", "label", "hidden" }
        local values = {
            keys   = f.seq,
            action = menus.actions[f.action] and action_label(f.action) or action_label(f.action) .. " >",
            label  = custom_label(f.label) or lang.t("presets_not_set"),
            hidden = f.hide and state.opts.on_text or state.opts.off_text
        }
        local label  = custom_label(f.label) or action_label(f.action)
        ui_list.show({ string.format("%s -> %s", f.seq, label) }, items, nil, function(field)
            if field == "keys" then
                return ask({ title = { lang.t("menu_edit_keys") }, text = f.seq, hint = lang.t("menu_edit_hint_keys"), check = keys_error(siblings(), node), done = function(val)
                    f.seq = val
                    set_entry(node, f)
                end })
            end
            if field == "action" then
                return pick_target("menu_edit_action", f.action, function(action)
                    f.action = action
                    set_entry(node, f)
                end)
            end
            if field == "label" then
                return ask({ title = { lang.t("menu_edit_label") }, text = f.label, hint = lang.t("menu_edit_hint_label"), allow_space = true, empty = true, check = function() return nil end, done = function(val)
                    f.label = val
                    set_entry(node, f)
                end })
            end
            f.hide = not f.hide
            set_entry(node, f)
        end, nil, { label = function(item) return lang.t("menu_edit_" .. item) end, detail = function(i) return theme.escape(values[items[i]]) end, action = "edit" })
    end

    local function edit_show(node)
        ask({
            title       = { lang.t("menu_edit_show") },
            text        = table.concat(menus.show_names(node.text), " "),
            hint        = lang.t("menu_edit_hint_show"),
            allow_space = true,
            empty       = true,
            check       = function(val)
                for name in val:gmatch("%S+") do
                    if not show_ok(name) then return lang.t("menu_edit_bad_show", { name = name }) end
                end
                return nil
            end,
            done        = function(val) set_line(node, val ~= "" and "show " .. val or "show") end
        })
    end

    local function edit_row()
        local lv  = level()
        local row = rows[lv.cursor]
        if not row or row.gap then return end
        if row.field then return edit_field(row.field) end
        if row.virtual then
            local node = menu_doc.add_block(doc, row.virtual)
            push(node, 1)
            level().created = true
            return
        end
        local node = row.node
        local kind = menu_doc.kind(node, lv.depth)
        if kind == "block" then return push(node, 1) end
        if kind == "submenu" then return push(node, lv.depth + 1) end
        if kind == "show" then return edit_show(node) end
        if kind == "entry" then return edit_entry(node) end
        type_line(node)
    end

    local function insert_at()
        local node = current()
        local i    = node and index_of(node)
        return i and i + 1 or #siblings() + 1
    end

    local function add()
        local lv = level()
        if lv.depth == 0 then
            return ask({ title = { lang.t("menu_edit_new_menu") }, hint = lang.t("menu_edit_hint_name"), check = name_check(nil), done = function(val)
                push(menu_doc.add_block(doc, val), 1)
            end })
        end
        local at = insert_at()
        pick_target("add", nil, function(item)
            local node = nil
            if item == SEPARATOR then
                node = menu_doc.new("")
            elseif item == SHOW then
                node = menu_doc.new("show")
            else
                local key = menu_doc.free_key(siblings(), { action_label(item), item }) or "x"
                node      = menu_doc.new(menu_doc.entry_line(siblings(), { seq = key, action = item }))
            end
            table.insert(siblings(), at, node)
            focus(node)
            draw()
        end, true)
    end

    local function type_row()
        if level().depth == 0 then return notify.show(lang.t("effects_edit_pick_line"), true) end
        local node = current()
        if not node then return type_line(nil) end
        if node.children then return notify.show(lang.t("effects_edit_pick_line"), true) end
        type_line(node)
    end

    local function delete_row()
        local node = current()
        if not node then return notify.show(lang.t("effects_edit_pick_line"), true) end
        local nodes = siblings()
        local i     = index_of(node)
        table.remove(nodes, i)
        if level().depth == 0 and nodes[i - 1] and menu_doc.kind(nodes[i - 1], 0) == "blank" and (not nodes[i] or menu_doc.kind(nodes[i], 0) == "blank") then
            table.remove(nodes, i - 1)
        end
        draw()
    end

    local function move_row(delta)
        if search.filtering() then return end
        local node = current()
        if not node then return end
        local nodes = siblings()
        local i     = index_of(node)
        local j     = i + delta
        if level().depth == 0 then
            while nodes[j] and not nodes[j].children do j = j + delta end
        end
        if not nodes[j] then return end
        nodes[i], nodes[j] = nodes[j], nodes[i]
        focus(node)
        draw()
    end

    local function text_now()
        return table.concat(menu_doc.lines(doc), "\n")
    end

    local function save()
        if menus.is_builtin(opts.name) then return notify.show(lang.t("menus_builtin", { name = opts.name }), true, "warn") end
        platform.ensure_dir(platform.get_conf_dir())
        if not file_lines.write(path, menu_doc.lines(doc), eol) then
            return notify.show(lang.t("write_failed", { file = file }), true, "error")
        end
        was = text_now()
        if opts.on_save then opts.on_save() end
        notify.show(lang.t("saved", { name = file }))
        v:close()
    end

    local function leave()
        if #levels > 1 then
            local lv = table.remove(levels)
            if lv.created and #lv.node.children == 0 then
                for i, node in ipairs(doc.children) do
                    if node == lv.node then
                        table.remove(doc.children, i)
                        if doc.children[i - 1] and menu_doc.kind(doc.children[i - 1], 0) == "blank" and not doc.children[i] then table.remove(doc.children, i - 1) end
                        break
                    end
                end
            end
            return draw()
        end
        ui_preset_save.leave(file, text_now() ~= was, {}, save, function() v:close() end, function() v:close() end)
    end

    local function move(delta)
        local lv  = level()
        lv.cursor = ui.step(navigable(), lv.cursor, delta)
        draw()
    end

    search = list_search.new({
        prefix = "mne",
        labels = labels,
        redraw = draw,
        move   = move,
        pick   = function(i)
            level().cursor = i
            draw()
        end
    })
    v:on_hide(search.close)

    v:on_open(function()

        v:bind("UP", "mne-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "mne-down", function() move(1) end, {repeatable = true})
        v:bind("k", "mne-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "mne-j", function() move(1) end, {repeatable = true})
        v:bind("shift+UP", "mne-move-up", function() move_row(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "mne-move-down", function() move_row(1) end, {repeatable = true})
        v:bind("K", "mne-K", function() move_row(-1) end, {repeatable = true})
        v:bind("J", "mne-J", function() move_row(1) end, {repeatable = true})
        v:bind("ENTER", "mne-enter", edit_row)
        v:bind("a", "mne-a", add)
        v:bind("e", "mne-e", type_row)
        v:bind("d", "mne-d", delete_row)
        v:bind("s", "mne-s", save)
        v:bind("/", "mne-search", search.start)
        v:bind("ESC", "mne-esc", function()
            if search.filtering() then return search.clear() end
            leave()
        end)
        draw()
    end)
    view.push(v)
end

function M.recover(data)
    M.show({ name = data.name, draft = data, on_save = menus.load })
end

return M
