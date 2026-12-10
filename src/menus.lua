local mp         = require 'mp'
local utils      = require 'mp.utils'
local state      = require 'src.state'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local notify     = require 'src.notify'
local warnings   = require 'src.warnings'
local lang       = require 'src.lang'
local packs      = require 'src.packs'

local M = {
    root        = "tachytome",
    fallback    = "default",
    ext         = "menu",
    actions     = {},
    action_list = {}
}

local layouts  = {}
local builtins = {}
local order    = {}

local function warn(key, vars, source)
    notify.config(source or "menus", key, vars)
end

local function valid_seq(seq)
    if seq == "" or seq:find("^-") or seq:find("-$") or seq:find("--", 1, true) then
        return false
    end
    return true
end

local function parse_label(text)
    if text == "" then return nil end
    local key, rest = lang.label_text(text)
    return { key = key, text = rest }
end

function M.strip(line)
    local hash = line:find("#", 1, true)
    if hash then line = line:sub(1, hash - 1) end
    return line:match("^%s*(.-)%s*$")
end

function M.split(text)
    local add        = false
    local hide       = false
    local word, body = text:match("^(%S+)%s+(%S+%s+%S+.*)$")
    while (word == "add" and not add) or (word == "hide" and not hide) do
        if word == "add" then add = true else hide = true end
        text       = body
        word, body = text:match("^(%S+)%s+(%S+%s+%S+.*)$")
    end
    local seq, action, label = text:match("^(%S+)%s+(%S+)%s*(.-)$")
    if not seq or not valid_seq(seq) or text:find("{$") then return nil end
    local unbind   = action == "none" or action == "ignore"
    local hide_seq = action == "hide"
    if (unbind or hide_seq) and (add or hide or label ~= "") then return nil end
    return { seq = seq, action = action, label = label, add = add, hide = hide, unbind = unbind, hide_seq = hide_seq }
end

function M.join(f)
    local parts = {}
    if f.add then parts[#parts + 1] = "add" end
    if f.hide then parts[#parts + 1] = "hide" end
    parts[#parts + 1] = f.seq
    parts[#parts + 1] = f.action
    if f.label and f.label ~= "" then parts[#parts + 1] = f.label end
    return table.concat(parts, " ")
end

function M.split_submenu(text)
    local hide = false
    local body = text:match("^hide%s+(%S+%s+%S+.*)$")
    if body then
        hide = true
        text = body
    end
    local seq, id, label = text:match("^(%S+)%s+(%S+)%s*(.-)%s*{$")
    if not seq or seq == "add" or seq == "hide" or not valid_seq(seq) or id == "none" or id == "ignore" or id == "hide" then return nil end
    return { seq = seq, action = id, label = label, hide = hide }
end

function M.block_name(text)
    return text:match("^([^%s{]+)%s*{$")
end

function M.show_names(text)
    if text ~= "show" and not text:find("^show%s") then return nil end
    local names = {}
    for name in text:sub(5):gmatch("%S+") do names[#names + 1] = name end
    return names
end

local function parse_entry(line, where)
    local f = M.split(line)
    if not f then
        warn("warn_invalid_line", { where = where, line = line })
        return nil
    end
    return {
        seq      = f.seq,
        action   = not f.unbind and not f.hide_seq and f.action or nil,
        add      = f.add,
        hide     = f.hide,
        hide_seq = f.hide_seq,
        label    = parse_label(f.label)
    }
end

local function parse_submenu(line, where)
    local f = M.split_submenu(line)
    if not f then
        warn("warn_invalid_line", { where = where, line = line })
        return nil
    end
    return {
        seq     = f.seq,
        action  = f.action,
        add     = false,
        hide    = f.hide,
        label   = parse_label(f.label),
        entries = {}
    }
end

local function parse_file(name, path, builtin)
    local lines = file_lines.read(path)
    if not lines then return nil end
    local file    = name .. "." .. M.ext
    local layout  = { name = name, path = path, builtin = builtin, blocks = {} }
    local defined = {}
    local stack   = {}
    for n, raw in ipairs(lines) do
        local text    = M.strip(raw)
        local where   = file .. ":" .. n
        local current = stack[#stack]
        if current then
            local names = M.show_names(text)
            if text == "}" then
                stack[#stack] = nil
            elseif text == "" then
                if raw:find("^%s*$") then current.entries[#current.entries + 1] = { separator = true } end
            elseif names then
                current.show = names
            elseif text:find("^base%s") then
                warn("warn_invalid_line", { where = where, line = text })
            elseif text:find("{$") then
                local entry = parse_submenu(text, where)
                if entry then
                    current.entries[#current.entries + 1] = entry
                else
                    entry = { entries = {} }
                end
                stack[#stack + 1] = entry
            else
                local entry = parse_entry(text, where)
                if entry then current.entries[#current.entries + 1] = entry end
            end
        elseif text ~= "" then
            local block = M.block_name(text)
            local base  = text:match("^base%s+(%S+)$")
            if block then
                if defined[block] then warn("warn_redefined", { name = block, where = where }) end
                local entry = { name = block, entries = {}, where = where }
                if not defined[block] then layout.blocks[#layout.blocks + 1] = entry end
                for i, b in ipairs(layout.blocks) do
                    if b.name == block then layout.blocks[i] = entry end
                end
                defined[block] = true
                stack[1]       = entry
            elseif base and not layout.base then
                layout.base = base
            else
                warn("warn_invalid_line", { where = where, line = text })
            end
        end
    end
    if stack[1] then warn("warn_unclosed", { name = stack[1].name, where = stack[1].where }) end
    return layout
end

local function unbind(rows, seq)
    for _, row in ipairs(rows) do
        if row.keys then
            for i = #row.keys, 1, -1 do
                if row.keys[i] == seq then table.remove(row.keys, i) end
            end
        end
    end
end

local function hide(rows, seq)
    for _, row in ipairs(rows) do
        if row.keys then
            for _, key in ipairs(row.keys) do
                if key == seq then row.hidden = true end
            end
        end
    end
end

local function collect(rows, action, submenu, found)
    for _, row in ipairs(rows) do
        if not row.separator then
            if row.action == action and (not submenu or row.rows) then
                found[#found + 1] = { row = row, level = rows }
            end
            if row.rows then collect(row.rows, action, submenu, found) end
        end
    end
    return found
end

local function find_row(rows, action, submenu, name)
    local found = collect(rows, action, submenu, {})
    if #found > 1 then
        warn("warn_several_rows", { name = name, action = action }, "menu")
    end
    if found[1] then return found[1].row, found[1].level end
    return nil, rows
end

local function apply(rows, entries, patch, name)
    local pending_sep = false
    for _, entry in ipairs(entries) do
        if entry.separator then
            pending_sep = true
        elseif entry.hide_seq then
            hide(rows, entry.seq)
            pending_sep = false
        else
            local row   = nil
            local level = rows
            if entry.action and (patch or entry.add) then
                row, level = find_row(rows, entry.action, entry.entries ~= nil, name)
            end
            unbind(level, entry.seq)
            if row then
                if entry.add then
                    row.keys[#row.keys + 1] = entry.seq
                else
                    row.keys = { entry.seq }
                end
                if entry.label then row.label = entry.label end
                if entry.hide then row.hidden = true end
                if entry.show then row.show = entry.show end
                if entry.entries then apply(row.rows, entry.entries, true, name) end
            elseif entry.action then
                if pending_sep and #rows > 0 then rows[#rows + 1] = { separator = true } end
                local new = { keys = { entry.seq }, action = entry.action, label = entry.label, hidden = entry.hide, show = entry.show }
                if entry.entries then
                    new.rows = {}
                    apply(new.rows, entry.entries, false, name)
                end
                rows[#rows + 1] = new
            end
            pending_sep = false
        end
    end
end

local function normalize(rows)
    local out = {}
    for _, row in ipairs(rows) do
        if row.separator then
            if #out > 0 and not out[#out].separator then out[#out + 1] = row end
        elseif #row.keys > 0 then
            if row.rows then row.rows = normalize(row.rows) end
            if not row.rows or #row.rows > 0 then out[#out + 1] = row end
        end
    end
    if #out > 0 and out[#out].separator then out[#out] = nil end
    return out
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

function M.blocks(name, visited)
    visited = visited or {}
    local layout = layouts[name]
    if not layout then return nil end
    if visited[name] then
        warn("warn_menu_cycle", { name = name }, "menu")
        return { list = {}, map = {} }
    end
    visited[name] = true
    local out = { list = {}, map = {} }
    if layout.base then
        local base = M.blocks(layout.base, visited)
        if not base then warn("warn_menu_base", { name = layout.base, menu = name }, "menu") end
        for _, b in ipairs(base and base.list or {}) do
            local own               = copy(b)
            out.list[#out.list + 1] = own
            out.map[own.name]       = own
        end
    end
    for _, b in ipairs(layout.blocks) do
        local own = out.map[b.name]
        if own then
            apply(own.rows, b.entries, true, name .. "/" .. b.name)
        else
            own                     = { name = b.name, rows = {} }
            out.list[#out.list + 1] = own
            out.map[b.name]         = own
            apply(own.rows, b.entries, false, name .. "/" .. b.name)
        end
        if b.show then own.show = b.show end
    end
    return out
end

local function expand(blocks, name, above)
    local rows = copy(blocks.map[name].rows)
    above[name] = true
    local function walk(list)
        for _, row in ipairs(list) do
            if row.rows then
                walk(row.rows)
            elseif not row.separator and blocks.map[row.action] and not M.actions[row.action] then
                if above[row.action] then
                    warn("warn_menu_loop", { name = row.action }, "menu")
                    row.keys = {}
                else
                    row.rows = expand(blocks, row.action, above)
                    row.show = row.show or copy(blocks.map[row.action].show)
                end
            end
        end
    end
    walk(rows)
    above[name] = nil
    return rows
end

function M.tree(name)
    local blocks = M.blocks(name)
    if not blocks then return nil end
    for _, b in ipairs(blocks.list) do
        if M.actions[b.name] then warn("warn_menu_action_name", { name = b.name, menu = name }, "menu") end
    end
    if not blocks.map[M.root] then
        warn("warn_menu_no_root", { name = name, root = M.root }, "menu")
        return nil
    end
    return normalize(expand(blocks, M.root, {}))
end

local function builtin_dir()
    return utils.join_path(mp.get_script_directory() or "", "menus")
end

function M.builtin_path(name)
    return utils.join_path(builtin_dir(), name .. "." .. M.ext)
end

function M.path(name)
    if builtins[name] then return M.builtin_path(name) end
    if packs.split(name) then return packs.path(name, M.ext) end
    return utils.join_path(platform.get_conf_dir(), name .. "." .. M.ext)
end

function M.is_builtin(name)
    return builtins[name] == true
end

local function files_in(dir)
    local out = {}
    for _, file in ipairs(utils.readdir(dir, "files") or {}) do
        local name = file:match("^(.+)%." .. M.ext .. "$")
        if name then out[#out + 1] = name end
    end
    table.sort(out, function(a, b)
        if a == M.fallback or b == M.fallback then return a == M.fallback and b ~= M.fallback end
        return a < b
    end)
    return out
end

function M.names()
    return order
end

function M.own()
    local out = {}
    for _, name in ipairs(order) do
        if not builtins[name] then out[#out + 1] = name end
    end
    return out
end

function M.exists(name)
    return layouts[name] ~= nil
end

function M.name_error(name)
    if name == "" or name:find("[%s/\\=#\"{}]") or name:sub(1, 1) == "." then return "menus_bad_name" end
    if builtins[name] then return "menus_builtin_name" end
    return nil
end

function M.active()
    local name = state.opts.selected_menu
    local rows = M.tree(name)
    if rows then return rows end
    if not layouts[name] then warn("warn_menu_undefined", { name = name }, "menu") end
    if name ~= M.fallback then rows = M.tree(M.fallback) end
    return rows or {}
end

function M.load()
    warnings.clear("menus")
    layouts  = {}
    builtins = {}
    order    = {}
    for _, name in ipairs(files_in(builtin_dir())) do
        local layout = parse_file(name, M.builtin_path(name), true)
        if layout then
            layouts[name]     = layout
            builtins[name]    = true
            order[#order + 1] = name
        end
    end
    for _, src in ipairs(packs.files(M.ext)) do
        local layout = parse_file(src.file, src.path, false)
        if layout then
            layouts[src.file] = layout
            order[#order + 1] = src.file
        end
    end
    local dir = platform.get_conf_dir()
    for _, name in ipairs(files_in(dir)) do
        local path = utils.join_path(dir, name .. "." .. M.ext)
        if builtins[name] then
            warn("warn_menu_builtin_name", { name = name .. "." .. M.ext })
        else
            local layout = parse_file(name, path, false)
            if layout then
                layouts[name]     = layout
                order[#order + 1] = name
            end
        end
    end
end

M.load()

return M
