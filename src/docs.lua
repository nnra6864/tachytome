local mp    = require 'mp'
local utils = require 'mp.utils'
local lang  = require 'src.lang'
local fmt   = require 'src.fmt'

local M = {}

local wiki_dir = utils.join_path(mp.get_script_directory() or "", "wiki")
local cache    = {}

function M.plain(text)
    text = text:gsub("%s*<a id=\"[^\"]*\"></a>%s*$", "")
    text = text:gsub("!%[[^%]]-%]%b()", "")
    text = text:gsub("%[([^%]]-)%]%b()", "%1")
    text = text:gsub("%*%*(.-)%*%*", "%1")
    text = text:gsub("`([^`]*)`", "%1")
    return text
end

local function cells(line)
    local out = {}
    for cell in (line:match("^|(.*)|%s*$") .. "|"):gmatch("(.-)|") do out[#out + 1] = cell:match("^%s*(.-)%s*$") end
    return out
end

local function description(cell)
    local lines = {}
    local list  = {}
    local width = 0
    for part in (cell .. "<br>"):gmatch("(.-)<br>") do
        local word, rest = part:match("^`([^`]+)`%s+(.+)$")
        if word and #lines > 0 then
            list[#list + 1]   = #lines + 1
            width             = math.max(width, fmt.text_len(word))
            lines[#lines + 1] = { word = word, rest = M.plain(rest) }
        else
            lines[#lines + 1] = M.plain(part)
        end
    end
    for _, i in ipairs(list) do
        local l  = lines[i]
        lines[i] = "  " .. l.word .. string.rep(" ", width - fmt.text_len(l.word) + 2) .. l.rest
    end
    return lines
end

function M.parse(text)
    local out   = {}
    local block = nil
    local at    = 0
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        if block then
            if line:match("^```") then
                block = nil
            else
                at = at + 1
                table.insert(block, at, "  " .. line)
            end
        elseif line:match("^```") then
            block = out[line:match("^```(%S+)") or ""] or {}
            at    = math.min(1, #block)
        elseif line:match("^|.*|%s*$") then
            local row = cells(line)
            local key = row[1] and row[1]:match("^`([%w_]+)`$")
            if key and row[2] then out[key] = description(row[2]) end
        end
    end
    return out
end

local function load(code)
    if cache[code] == nil then
        local f = io.open(utils.join_path(wiki_dir, utils.join_path(code, "options.md")), "r")
        cache[code] = f and M.parse(f:read("*a")) or false
        if f then f:close() end
    end
    return cache[code] or {}
end

function M.slug(text)
    return (M.plain(text):lower():gsub("[^%w%s%-_\128-\255]", ""):gsub("%s", "-"))
end

function M.anchor(title)
    return title:match("<a id=\"([^\"]+)\"></a>%s*$") or M.slug(title)
end

local function row_lines(line)
    local first = {}
    local more  = {}
    for _, cell in ipairs(cells(line)) do
        local parts = {}
        for part in (cell .. "<br>"):gmatch("(.-)<br>") do parts[#parts + 1] = M.plain(part) end
        if parts[1] ~= "" then first[#first + 1] = parts[1] end
        for i = 2, #parts do more[#more + 1] = "  " .. parts[i] end
    end
    local out = { table.concat(first, " · ") }
    for _, l in ipairs(more) do out[#out + 1] = l end
    return out
end

local function heading(line)
    local marks, title = line:match("^(#+)%s+(.-)%s*$")
    if marks then return #marks, title end
end

local function section(text, anchor)
    local lines = {}
    local fence = false
    local level = nil
    local title = nil
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        local depth, name = nil, nil
        if not fence then depth, name = heading(line) end
        if line:match("^```") then fence = not fence end
        if level and depth and depth <= level then break end
        if not level and depth and (not anchor or M.anchor(name) == anchor) then
            level = anchor and depth or 0
            title = M.plain(name)
        end
        if level or not anchor then lines[#lines + 1] = line end
    end
    if anchor and not level then return section(text, nil) end
    return lines, title
end

function M.lines(text, anchor)
    local source, title = section(text, anchor)
    local out   = {}
    local fence = false
    local function add(line)
        if line == "" and (#out == 0 or out[#out] == "") then return end
        out[#out + 1] = line
    end
    for _, line in ipairs(source) do
        if line:match("^```") then
            fence = not fence
        elseif fence then
            add("  " .. line)
        elseif heading(line) then
            add("")
            add(M.plain(select(2, heading(line))))
        elseif line:match("^|[%s:|%-]+|%s*$") then
        elseif line:match("^|.*|%s*$") then
            for _, l in ipairs(row_lines(line)) do add(l) end
        else
            for part in (line .. "<br>"):gmatch("(.-)<br>") do add(M.plain(part)) end
        end
    end
    while out[#out] == "" do out[#out] = nil end
    return out, title
end

function M.page(page)
    for _, code in ipairs({ lang.code, "en" }) do
        local path = utils.join_path(wiki_dir, utils.join_path(code, page))
        local f    = io.open(path, "r")
        if f then
            local text = f:read("*a")
            f:close()
            return text, path, code
        end
    end
end

function M.actions(text)
    local out = {}
    local in_actions = false
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        local depth, name = heading(line)
        if depth then in_actions = M.anchor(name) == "actions" end
        if in_actions and line:match("^|.*|%s*$") then
            local row    = cells(line)
            local target = row[2] and row[2]:match("%[[^%]]-%]%(([^%)]+)%)") or "menus.md#actions"
            if target:match("^#") then target = "menus.md" .. target end
            for action in (row[1] or ""):gmatch("`([%w_]+)`") do out[action] = target end
        end
    end
    return out
end

function M.option(key)
    local own = load(lang.code)[key]
    if own then return own end
    local lines = lang.own_lines("opt_" .. key)
    if #lines > 0 then return lines end
    return load("en")[key] or lang.lines("opt_" .. key)
end

return M
