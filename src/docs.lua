local mp    = require 'mp'
local utils = require 'mp.utils'
local lang  = require 'src.lang'
local fmt   = require 'src.fmt'

local M = {}

local wiki_dir = utils.join_path(mp.get_script_directory() or "", "wiki")
local cache    = {}

function M.plain(text)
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

function M.option(key)
    local own = load(lang.code)[key]
    if own then return own end
    local lines = lang.own_lines("opt_" .. key)
    if #lines > 0 then return lines end
    return load("en")[key] or lang.lines("opt_" .. key)
end

return M
