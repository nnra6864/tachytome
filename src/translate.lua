local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local packs      = require 'src.packs'
local lang       = require 'src.lang'

local M = {}

local function read(path)
    if not platform.file_exists(path) then return nil end
    local ok, tbl = lang.load_data(path)
    if ok and type(tbl) == "table" then return tbl end
    return nil
end

local function pack_dirs()
    local out = {}
    for _, pack in ipairs(packs.list()) do out[#out + 1] = utils.join_path(packs.pack_dir(pack), "lang") end
    return out
end

function M.get(tbl, key, path)
    local val = tbl and tbl[key]
    if #path == 0 then
        if type(val) ~= "table" then return val end
        if #val == 0 then return nil end
        local out = {}
        for i, line in ipairs(val) do out[i] = line end
        return out
    end
    for _, k in ipairs(path) do
        if type(val) ~= "table" then return nil end
        val = val[k]
    end
    return val
end

local function empty(tbl)
    return next(tbl) == nil
end

function M.set(tbl, key, path, val)
    local cur = tbl[key]
    if #path == 0 then
        if type(val) == "table" or type(cur) == "table" then
            cur = type(cur) == "table" and cur or {}
            for i = #cur, 1, -1 do cur[i] = nil end
            for i, line in ipairs(type(val) == "table" and val or { val }) do cur[i] = line end
            tbl[key] = not empty(cur) and cur or nil
        else
            tbl[key] = val
        end
        return
    end
    cur = type(cur) == "table" and cur or {}
    local at = cur
    for i = 1, #path - 1 do
        at[path[i]] = type(at[path[i]]) == "table" and at[path[i]] or {}
        at          = at[path[i]]
    end
    at[path[#path]] = val
    if cur.values and empty(cur.values) then cur.values = nil end
    tbl[key] = not empty(cur) and cur or nil
end

function M.text(val)
    if type(val) == "table" then return table.concat(val, "\n") end
    return val
end

function M.parse(text, english)
    if text == "" then return nil end
    if type(english) ~= "table" then return text end
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
    return out
end

function M.dropped(english, text)
    if not english or not text then return {} end
    local have = {}
    for name in text:gmatch("{([%w_]+)}") do have[name] = true end
    local out  = {}
    local seen = {}
    for name in english:gmatch("{([%w_]+)}") do
        if not have[name] and not seen[name] then
            seen[name]    = true
            out[#out + 1] = "{" .. name .. "}"
        end
    end
    return out
end

function M.english()
    local out = {}
    local dirs = pack_dirs()
    table.insert(dirs, 1, lang.script_dir())
    for _, dir in ipairs(dirs) do
        for k, v in pairs(read(utils.join_path(dir, "en.lua")) or {}) do out[k] = lang.merge(out[k], v) end
    end
    return out
end

function M.target(key, code)
    local out = { dir = lang.user_dir(), order = utils.join_path(lang.script_dir(), "en.lua") }
    for _, dir in ipairs(pack_dirs()) do
        local en  = read(utils.join_path(dir, "en.lua")) or {}
        local own = read(utils.join_path(dir, code .. ".lua")) or {}
        if en[key] ~= nil or own[key] ~= nil then out = { dir = dir, order = utils.join_path(dir, "en.lua"), pack = true } end
    end
    return out
end

function M.order(path)
    local out  = { groups = { {} }, values = {}, expanded = {} }
    local last = nil
    for _, line in ipairs(file_lines.read(path) or {}) do
        local key, rest = line:match("^    ([%a_][%w_]*)%s*=%s*(.-)%s*$")
        local values    = line:match("^        values%s*=%s*{(.*)}")
        local group     = out.groups[#out.groups]
        if key then
            last              = key
            out.expanded[key] = rest == "{"
            group[#group + 1] = key
            values            = rest:match("values%s*=%s*{(.-)}")
        elseif line:match("^%s*$") and #group > 0 then
            out.groups[#out.groups + 1] = {}
        end
        if values and last then
            out.values[last] = {}
            for name in values:gmatch("([%a_][%w_]*)%s*=") do table.insert(out.values[last], name) end
        end
    end
    return out
end

local escapes = { ["\\"] = "\\\\", ["\""] = "\\\"", ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }

local function quote(s)
    return "\"" .. s:gsub("[\\\"\n\t\r]", escapes) .. "\""
end

local function name_of(k)
    if k:match("^[%a_][%w_]*$") then return k end
    return "[" .. quote(k) .. "]"
end

local function sorted(tbl)
    local out = {}
    for k in pairs(tbl) do
        if type(k) == "string" then out[#out + 1] = k end
    end
    table.sort(out)
    return out
end

local function inline(tbl, first)
    local keys = {}
    local seen = {}
    for _, k in ipairs(first or {}) do
        if tbl[k] ~= nil then
            seen[k]         = true
            keys[#keys + 1] = k
        end
    end
    for _, k in ipairs(sorted(tbl)) do
        if not seen[k] then keys[#keys + 1] = k end
    end
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = name_of(k) .. " = " .. quote(tbl[k]) end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

local function fields(val)
    local out = {}
    for _, k in ipairs({ "name", "values" }) do
        if val[k] ~= nil then out[#out + 1] = k end
    end
    for _, k in ipairs(sorted(val)) do
        if k ~= "name" and k ~= "values" then out[#out + 1] = k end
    end
    return out
end

local function field_value(v, first)
    return type(v) == "table" and inline(v, first) or quote(v)
end

local function value_lines(val, indent, expanded, first)
    if type(val) ~= "table" then return { quote(val) } end
    local keys = fields(val)
    if expanded == nil then expanded = #val > 1 or val.values ~= nil end
    if not expanded then
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = name_of(k) .. " = " .. field_value(val[k], first) end
        for _, line in ipairs(val) do parts[#parts + 1] = quote(line) end
        return { "{ " .. table.concat(parts, ", ") .. " }" }
    end
    local width = 0
    for _, k in ipairs(keys) do width = math.max(width, #name_of(k)) end
    local items = {}
    for _, k in ipairs(keys) do items[#items + 1] = string.format("%s%-" .. width .. "s = %s", indent .. "    ", name_of(k), field_value(val[k], first)) end
    for _, line in ipairs(val) do items[#items + 1] = indent .. "    " .. quote(line) end
    local out = { "{" }
    for i, item in ipairs(items) do out[#out + 1] = item .. (i < #items and "," or "") end
    out[#out + 1] = indent .. "}"
    return out
end

function M.serialize(tbl, order)
    order        = order or {}
    local placed = {}
    local blocks = {}
    for _, group in ipairs(order.groups or {}) do
        local block = {}
        for _, key in ipairs(group) do
            if tbl[key] ~= nil and not placed[key] then
                placed[key]       = true
                block[#block + 1] = key
            end
        end
        if #block > 0 then blocks[#blocks + 1] = block end
    end
    local rest = {}
    for _, key in ipairs(sorted(tbl)) do
        if not placed[key] then rest[#rest + 1] = key end
    end
    if #rest > 0 then blocks[#blocks + 1] = rest end

    local out = { "return {" }
    for b, block in ipairs(blocks) do
        if b > 1 then out[#out + 1] = "" end
        local width = 0
        for _, key in ipairs(block) do width = math.max(width, #name_of(key)) end
        for i, key in ipairs(block) do
            local lines = value_lines(tbl[key], "    ", (order.expanded or {})[key], (order.values or {})[key])
            lines[1]    = string.format("    %-" .. width .. "s = %s", name_of(key), lines[1])
            if b < #blocks or i < #block then lines[#lines] = lines[#lines] .. "," end
            for _, line in ipairs(lines) do out[#out + 1] = line end
        end
    end
    out[#out + 1] = "}"
    return out
end

local function write(path, tbl, order)
    platform.ensure_dir((utils.split_path(path)))
    return file_lines.write(path, M.serialize(tbl, M.order(order)))
end

function M.save(entry, code, text)
    local english = M.get(M.english(), entry.key, entry.path)
    local val     = M.parse(text, english)
    local dest    = M.target(entry.key, code)
    local path    = utils.join_path(dest.dir, code .. ".lua")
    local tbl     = read(path) or {}
    M.set(tbl, entry.key, entry.path, val)
    if not write(path, tbl, dest.order) then return false, path end
    if dest.pack then
        local user = utils.join_path(lang.user_dir(), code .. ".lua")
        local own  = read(user)
        if own and M.get(own, entry.key, entry.path) ~= nil then
            M.set(own, entry.key, entry.path, nil)
            if not write(user, own, utils.join_path(lang.script_dir(), "en.lua")) then return false, user end
        end
    end
    lang.reload()
    return true
end

function M.export(code)
    local tbl = read(utils.join_path(lang.script_dir(), code .. ".lua")) or {}
    for k, v in pairs(read(utils.join_path(lang.user_dir(), code .. ".lua")) or {}) do tbl[k] = lang.merge(tbl[k], v) end
    local path = utils.join_path(utils.join_path(lang.user_dir(), "export"), code .. ".lua")
    return write(path, tbl, utils.join_path(lang.script_dir(), "en.lua")), path
end

return M
