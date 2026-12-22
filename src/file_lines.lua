local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'

local M = {}

local cross_drive = 18

local function free_name(path)
    local name = path .. ".old"
    local i    = 1
    while utils.file_info(name) do
        i    = i + 1
        name = path .. ".old" .. i
    end
    return name
end

function M.replace(src, dst)
    local ok, err, code = os.rename(src, dst)
    if ok or platform.name ~= "windows" or not utils.file_info(src) or not utils.file_info(dst) then return ok, err, code end
    local old = free_name(dst)
    if not os.rename(dst, old) then return ok, err, code end
    ok, err, code = os.rename(src, dst)
    if ok then
        os.remove(old)
    else
        os.rename(old, dst)
    end
    return ok, err, code
end

local function copy_args(src, dst)
    if platform.name ~= "windows" then return { "cp", "--", src, dst } end
    local command = "$ErrorActionPreference = 'Stop'; Copy-Item -LiteralPath %s -Destination %s"
    return { "powershell", "-NoProfile", "-Command", command:format(platform.ps_quote(src), platform.ps_quote(dst)) }
end

function M.set_aside(path)
    local ok, err = M.replace(path, path .. ".bad")
    mp.msg.warn(ok and "Can't parse " .. path .. ", kept as .bad" or "Can't parse or move " .. path .. ": " .. tostring(err))
end

function M.move(src, dst, callback)
    local ok, err, code = M.replace(src, dst)
    if ok or code ~= cross_drive then return callback(ok, err) end
    local _, name = utils.split_path(src)
    local folder  = utils.split_path(dst)
    if folder == utils.split_path(src) then return callback(ok, err) end
    local part = utils.join_path(folder, name)
    mp.command_native_async({
        name           = "subprocess",
        args           = copy_args(src, part),
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, result, error)
        local copied, copy_err = false, result and result.stderr or error
        if result and result.status == 0 then copied, copy_err = M.replace(part, dst) end
        os.remove(copied and src or part)
        callback(copied, copy_err)
    end)
end

function M.read_text(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    return text
end

function M.resolve(path)
    if platform.name == "windows" then return path end
    local res    = utils.subprocess({ args = { "readlink", "-f", path }, cancellable = false })
    local target = res and res.status == 0 and (res.stdout or ""):gsub("\n$", "") or ""
    return target ~= "" and target or path
end

function M.write_text(path, text)
    local tmp = path .. ".tmp"
    local f   = io.open(tmp, "wb")
    if not f then
        mp.msg.warn("Failed to write " .. path)
        return false
    end
    local ok, err = f:write(text)
    local closed, close_err = f:close()
    if ok and not closed then ok, err = closed, close_err end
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
    return M.write_text(M.resolve(path), #lines > 0 and table.concat(lines, eol) .. eol or "")
end

function M.read_json(path)
    local text = M.read_text(path)
    if not text then return nil end
    return utils.parse_json(text)
end

function M.load_json(path)
    local f, _, code = io.open(path, "rb")
    if not f then return nil, code == 2 and "missing" or "unread" end
    local text = f:read("*a")
    f:close()
    if not text then return nil, "unread" end
    local ok, value = pcall(utils.parse_json, text)
    if ok and type(value) == "table" then return value end
    return nil, "broken"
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
