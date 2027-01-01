local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local deps       = require 'src.deps'
local install    = require 'src.daemon_install'
local process    = require 'src.process'
local ver        = require 'src.version'
local lang       = require 'src.lang'
local notify     = require 'src.notify'

local M = {}

local beat_max    = 10
local poll_every  = 0.25
local poll_ticks  = 20
local touch_every = 5

M.devices = nil
M.uses    = nil
M.client  = (utils.getpid() * 1000 + process.instance) % 2 ^ 32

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

local function client_file(client)
    return utils.join_path(dir("clients"), string.format("%.0f", client))
end

function M.binary()
    local exe       = platform.name == "windows" and "tachytome.exe" or "tachytome"
    local local_bin = utils.join_path(utils.join_path(mp.get_script_directory() or "", "bin"), exe)
    if platform.file_exists(local_bin) then return local_bin end
    return install.find() or deps.find("tachytome")
end

local function live()
    local info = file_lines.load_json(utils.join_path(dir(), "daemon.json"))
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
    local request = { type = type, version = 1, client = M.client }
    for k, v in pairs(fields or {}) do request[k] = v end
    local inbox = dir("in")
    platform.ensure_dir(inbox)
    last_ms = math.max(last_ms + 1, os.time() * 1000)
    counter = counter + 1
    local name = string.format("%.0f-%.0f-%d.json", last_ms, M.client, counter)
    local path = utils.join_path(inbox, name)
    return file_lines.write_json(path, request) and path or false
end

function M.read(name)
    return file_lines.load_json(utils.join_path(dir(), name))
end

function M.requests()
    local found, unsure = {}, false
    local names         = utils.readdir(dir("in"), "files") or {}
    table.sort(names)
    for _, name in ipairs(names) do
        if name:match("%.json$") then
            local request, problem = M.read(utils.join_path("in", name))
            if request then
                found[#found + 1] = request
            elseif problem ~= "missing" then
                unsure = true
            end
        end
    end
    return found, unsure
end

function M.client_age(client)
    local info = utils.file_info(client_file(client))
    if not info or not info.is_file then return nil end
    return os.time() - info.mtime
end

function M.touch()
    if attached then file_lines.write_json(client_file(M.client), { uses = M.uses and M.uses() }) end
end

local function check_version(info)
    local release = info and info.release
    local problem = type(release) == "string" and ver.misfit(release, ver.daemon)
    if problem then notify.show(lang.t("daemon_" .. problem, { version = release }), true, "warn") end
end

local function greet(info)
    greeted = info and info.pid
    sent    = nil
    M.send("hello", { ffmpeg = "ffmpeg" })
    check_version(info)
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
    M.touch()
    mp.add_periodic_timer(touch_every, function()
        M.touch()
        M.sync()
    end)
    mp.register_event("start-file", M.touch)
    mp.observe_property("idle-active", "bool", M.touch)
    mp.register_event("shutdown", function()
        attached = false
        os.remove(client_file(M.client))
    end)
    greet(live())
    M.sync()
end

return M
