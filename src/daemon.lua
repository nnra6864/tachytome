local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local deps     = require 'src.deps'
local install  = require 'src.daemon_install'

local M = {}

local beat_max    = 10
local poll_every  = 0.25
local poll_ticks  = 20
local touch_every = 5

M.devices = nil

local waiting  = nil
local attached = false
local greeted  = nil
local sent     = nil
local last_ms  = 0
local counter  = 0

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
    return install.find() or deps.find("tachytome")
end

local function live()
    local info = parse(utils.join_path(dir(), "daemon.json"))
    if not info or type(info.beat) ~= "number" or os.time() - info.beat > beat_max then return nil end
    return info
end

function M.running()
    return live() ~= nil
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

local function greet(info)
    greeted = info and info.pid
    sent    = nil
    M.send("hello", { ffmpeg = "ffmpeg" })
end

function M.sync(force)
    local info = attached and live()
    if not info then return end
    if info.pid ~= greeted then greet(info) end
    if not M.devices then return end
    local fields, key = M.devices()
    if key == sent and not force then return end
    sent = key
    M.send("devices", fields)
end

function M.attach()
    if attached then return M.sync() end
    attached = true
    platform.ensure_dir(dir("clients"))
    touch()
    mp.add_periodic_timer(touch_every, function()
        touch()
        M.sync()
    end)
    mp.register_event("shutdown", function() os.remove(client_file()) end)
    greet(live())
    M.sync()
end

return M
