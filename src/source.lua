local mp    = require 'mp'
local utils = require 'mp.utils'

local M = {}

local known = {}

local function http(path)
    return path ~= nil and path:lower():match("^https?://") ~= nil
end

function M.remember(path)
    if not http(path) then return end
    local fields = mp.get_property_native("http-header-fields") or {}
    known[path]  = {
        headers    = #fields > 0 and table.concat(fields, "\r\n") .. "\r\n" or nil,
        user_agent = mp.get_property("user-agent"),
        referrer   = mp.get_property("referrer")
    }
end

local function lookup(path)
    if not known[path] and http(path) and path == mp.get_property("path") then M.remember(path) end
    return known[path]
end

function M.has_headers(path)
    local k = lookup(path)
    return k ~= nil and k.headers ~= nil
end

function M.file(path)
    local file = path:match("^appending://(.*)$")
    if not file then return path end
    local whole = file:match("^(.*)%.part$")
    if whole and not utils.file_info(file) and utils.file_info(whole) then return whole end
    return file
end

function M.options(path)
    local out = {}
    local k   = lookup(path)
    if k then
        if k.headers then
            out[#out + 1] = "-headers"
            out[#out + 1] = k.headers
        end
        if k.user_agent and k.user_agent ~= "" then
            out[#out + 1] = "-user_agent"
            out[#out + 1] = k.user_agent
        end
        if k.referrer and k.referrer ~= "" then
            out[#out + 1] = "-referer"
            out[#out + 1] = k.referrer
        end
    end
    return out
end

function M.input(cmd, path, flag)
    for _, v in ipairs(M.options(path)) do cmd[#cmd + 1] = v end
    if flag then cmd[#cmd + 1] = flag end
    cmd[#cmd + 1] = M.file(path)
    return cmd
end

function M.hide(args)
    local out = {}
    for i, v in ipairs(args) do out[i] = args[i - 1] == "-headers" and "<hidden>" or v end
    return out
end

return M
