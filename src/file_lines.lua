local mp    = require 'mp'
local utils = require 'mp.utils'

local M = {}

function M.replace(src, dst)
    local ok, err = os.rename(src, dst)
    if not ok then
        os.remove(dst)
        ok, err = os.rename(src, dst)
    end
    return ok, err
end

function M.read_text(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    return text
end

function M.write_text(path, text)
    local tmp = path .. ".tmp"
    local f   = io.open(tmp, "wb")
    if not f then
        mp.msg.warn("Failed to write " .. path)
        return false
    end
    local ok, err = f:write(text)
    f:close()
    if ok then ok, err = M.replace(tmp, path) end
    if not ok then
        os.remove(tmp)
        mp.msg.warn("Failed to write " .. path .. ": " .. tostring(err))
        return false
    end
    return true
end

function M.read(path)
    local text = M.read_text(path)
    if not text then return nil end
    local eol   = text:find("\r\n", 1, true) and "\r\n" or "\n"
    local lines = {}
    for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    if text == "" or text:sub(-1) == "\n" then lines[#lines] = nil end
    return lines, eol
end

function M.write(path, lines, eol)
    eol = eol or "\n"
    return M.write_text(path, #lines > 0 and table.concat(lines, eol) .. eol or "")
end

function M.read_json(path)
    local text = M.read_text(path)
    if not text then return nil end
    return utils.parse_json(text)
end

function M.write_json(path, data)
    local text = utils.format_json(data)
    if not text then
        mp.msg.warn("Failed to encode " .. path)
        return false
    end
    return M.write_text(path, text)
end

function M.same(a, b)
    if a == nil or b == nil then return a == b end
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

function M.blank(line)
    return line == nil or line:match("^%s*$") ~= nil
end

function M.comment(line)
    return line ~= nil and line:match("^%s*#") ~= nil
end

return M
