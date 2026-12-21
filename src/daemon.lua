local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local deps     = require 'src.deps'

local M = {}

local beat_max    = 10
local poll_every  = 0.25
local poll_ticks  = 20
local touch_every = 5

local waiting  = nil
local attached = false
local last_ms  = 0
local counter  = 0
local cache    = {}

local function dir(sub)
    local base = utils.join_path(platform.get_state_dir(), "daemon")
    if not sub then return base end
    return utils.join_path(base, sub)
end

local function read_text(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function parse(path)
    local text = read_text(path)
    if not text or text == "" then return nil end
    local ok, value = pcall(utils.parse_json, text)
    if ok and type(value) == "table" then return value end
    return nil
end

local function write_text(path, text)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(text)
    f:close()
    return true
end

function M.binary()
    local exe       = platform.name == "windows" and "tachytome.exe" or "tachytome"
    local local_bin = utils.join_path(utils.join_path(mp.get_script_directory() or "", "bin"), exe)
    if platform.file_exists(local_bin) then return local_bin end
    return deps.find("tachytome")
end

function M.running()
    local info = parse(utils.join_path(dir(), "daemon.json"))
    if not info or type(info.beat) ~= "number" then return false end
    return os.time() - info.beat <= beat_max
end

local function finish(ok)
    local list = waiting
    waiting = nil
    for _, done in ipairs(list) do done(ok) end
end

local function poll()
    local ticks = 0
    local timer
    timer = mp.add_periodic_timer(poll_every, function()
        ticks = ticks + 1
        local up = M.running()
        if not up and ticks < poll_ticks then return end
        timer:kill()
        finish(up)
    end)
end

function M.ensure(done)
    if M.running() then return done(true) end
    if waiting then
        waiting[#waiting + 1] = done
        return
    end
    local binary = M.binary()
    if not binary then return done(false) end
    waiting = { done }
    mp.command_native_async({ name = "subprocess", args = { binary, "--exit-when-idle" }, playback_only = false, detach = true }, function() end)
    poll()
end

function M.at(index)
    if index == nil then return nil end
    return index - 1
end

function M.send(type, fields)
    local request = { type = type, version = 1, client = utils.getpid() }
    for k, v in pairs(fields or {}) do request[k] = v end
    local inbox = dir("in")
    platform.ensure_dir(inbox)
    last_ms = math.max(last_ms + 1, os.time() * 1000)
    counter = counter + 1
    local name = string.format("%d-%d-%d.json", last_ms, utils.getpid(), counter)
    local path = utils.join_path(inbox, name)
    if not write_text(path .. ".tmp", utils.format_json(request)) then return false end
    return os.rename(path .. ".tmp", path) and true or false
end

function M.read(name)
    local path = utils.join_path(dir(), name)
    local info = utils.file_info(path)
    if not info or not info.is_file then
        cache[name] = nil
        return nil
    end
    local hit = cache[name]
    if hit and hit.mtime == info.mtime and hit.size == info.size then return hit.value end
    local value = parse(path)
    cache[name] = { mtime = info.mtime, size = info.size, value = value }
    return value
end

function M.read_fresh(name)
    return parse(utils.join_path(dir(), name))
end

function M.client_age(pid)
    local info = utils.file_info(utils.join_path(dir("clients"), tostring(pid)))
    if not info or not info.is_file then return nil end
    return os.time() - info.mtime
end

local function client_file()
    return utils.join_path(dir("clients"), tostring(utils.getpid()))
end

local function touch()
    write_text(client_file(), tostring(os.time()))
end

function M.attach()
    if attached then return end
    attached = true
    platform.ensure_dir(dir("clients"))
    touch()
    mp.add_periodic_timer(touch_every, touch)
    mp.register_event("shutdown", function() os.remove(client_file()) end)
    M.send("hello", { ffmpeg = "ffmpeg" })
end

return M
