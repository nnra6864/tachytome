local t        = ...
local stub     = t.stub
local platform = require 'src.platform'
local process  = require 'src.process'
local utils    = require 'mp.utils'
local mp       = require 'mp'

local state_dir = platform.get_state_dir()

local function records(pid)
    local out = {}
    for _, name in ipairs(utils.readdir(state_dir, "files") or {}) do
        if name:match("^process%-" .. pid .. "%-%x+$") then out[#out + 1] = utils.join_path(state_dir, name) end
    end
    return out
end

local function as(pid, fn)
    local getpid, register = utils.getpid, mp.register_event
    local quit             = {}
    utils.getpid           = function() return pid end
    mp.register_event      = function(name, cb) if name == "shutdown" then quit[#quit + 1] = cb end end
    local ok, err          = pcall(fn)
    utils.getpid, mp.register_event = getpid, register
    assert(ok, err)
    return quit
end

local function on(name)
    local was                     = platform.name
    platform.name                 = name
    package.loaded["src.process"] = nil
    local mod                     = require 'src.process'
    platform.name                 = was
    package.loaded["src.process"] = process
    return mod
end

local function spawn()
    local pipe = io.popen("sleep 30 >/dev/null 2>&1 & echo $!")
    local pid  = tonumber(pipe:read("*l"))
    pipe:close()
    local deadline = os.time() + 2
    while not (process.process_comm(pid) == "sleep" and process.process_args(pid)) and os.time() < deadline do os.execute("sleep 0.05") end
    return pid
end

t.test("signal_pid sends the signal to that pid only", function()
    local calls     = {}
    stub.subprocess = function(args) calls[#calls + 1] = args end
    process.signal_pid(1234, "KILL")
    process.signal_pid(99, "STOP")
    t.eq(calls, { { "kill", "-KILL", "1234" }, { "kill", "-STOP", "99" } })
    stub.subprocess = nil
end)

t.test("on Linux a pid's name and args come from /proc", function()
    local pid = spawn()
    t.eq(process.process_comm(pid), "sleep")
    t.eq(process.process_args(pid), "sleep\0" .. "30\0")
    t.eq(process.mpv_alive(pid), false)
    os.execute("kill " .. pid)
    t.eq(process.process_comm(nil), nil)
    t.eq(process.process_args(nil), nil)
end)

t.test("a pid that's gone has no name, args or mpv", function()
    local pid = spawn()
    os.execute("kill " .. pid)
    local deadline = os.time() + 2
    while process.process_comm(pid) and os.time() < deadline do os.execute("sleep 0.05") end
    t.eq(process.process_comm(pid), nil)
    t.eq(process.process_args(pid), nil)
    t.eq(process.mpv_alive(pid), false)
end)

t.test("mpv_alive matches mpv in any case and nothing else", function()
    local comm           = process.process_comm
    local names          = { [1] = "mpv", [2] = "MPV.EXE", [3] = "ffmpeg", [4] = "zeux" }
    process.process_comm = function(pid) return names[pid] end
    t.eq(process.mpv_alive(1), true)
    t.eq(process.mpv_alive(2), true)
    t.eq(process.mpv_alive(3), false)
    t.eq(process.mpv_alive(4), false)
    t.eq(process.mpv_alive(5), false)
    process.process_comm = comm
end)

t.test("on macOS ps gives the name and args", function()
    local mac       = on("macos")
    local calls     = {}
    stub.subprocess = function(args)
        calls[#calls + 1] = args
        if args[3] == "77" then return { status = 0, stdout = args[5] == "comm=" and "/usr/bin/ffmpeg\n" or "ffmpeg -i a.mp4 out.mkv\n" } end
        return { status = 1, stdout = "" }
    end
    t.eq(mac.process_comm(77), "/usr/bin/ffmpeg")
    t.eq(mac.process_args(77), "ffmpeg -i a.mp4 out.mkv")
    t.eq(mac.process_comm(78), nil)
    t.eq(calls[1], { "ps", "-p", "77", "-o", "comm=" })
    stub.subprocess = nil
end)

t.test("on Windows tasklist gives the name, a missing pid gives nothing", function()
    local win       = on("windows")
    stub.subprocess = function(args)
        if args[3] == "PID eq 77" then return { status = 0, stdout = "\"mpv.exe\",\"77\",\"Console\",\"1\",\"80,000 K\"\r\n" } end
        return { status = 0, stdout = "INFO: No tasks are running which match the specified criteria.\r\n" }
    end
    t.eq(win.process_comm(77), "mpv.exe")
    t.eq(win.mpv_alive(77), true)
    t.eq(win.process_comm(78), nil)
    t.eq(win.mpv_alive(78), false)
    t.eq(win.process_args(77), nil)
    stub.subprocess = nil
end)

t.test("an app embedding mpv under another name is alive until its mpv shuts down", function()
    local pid   = spawn()
    local other = on("linux")
    local first = as(pid, process.record_own)
    local twin  = as(pid, other.record_own)
    t.eq(#records(pid), 2)
    t.eq(process.mpv_alive(pid), true)
    process.clean_records()
    t.eq(#records(pid), 2)
    first[1]()
    t.eq(process.mpv_alive(pid), true, "a second mpv in the same app keeps it alive")
    twin[1]()
    t.eq(process.mpv_alive(pid), false)
    t.eq(#records(pid), 0)
    os.execute("kill " .. pid)
end)

t.test("a record of a dead app or a reused pid protects nothing and is cleaned", function()
    local pid = spawn()
    as(pid, process.record_own)
    local f = assert(io.open(records(pid)[1], "w"))
    f:write("1")
    f:close()
    t.eq(process.mpv_alive(pid), false)
    process.clean_records()
    t.eq(#records(pid), 0)
    as(pid, process.record_own)
    t.eq(process.mpv_alive(pid), true)
    os.execute("kill " .. pid)
    local deadline = os.time() + 2
    while process.process_comm(pid) and os.time() < deadline do os.execute("sleep 0.05") end
    t.eq(process.mpv_alive(pid), false)
    process.clean_records()
    t.eq(#records(pid), 0)
end)

t.test("a plain mpv writes no record", function()
    local comm           = process.process_comm
    process.process_comm = function() return "mpv" end
    local quit           = as(88001, process.record_own)
    process.process_comm = comm
    t.eq(#records(88001), 0)
    t.eq(#quit, 0)
end)

t.test("on Windows an app's own name is looked up without blocking and compared", function()
    local win       = on("windows")
    local name      = "zeux.exe"
    stub.subprocess = function() return { status = 0, stdout = "\"" .. name .. "\",\"88002\",\"Console\",\"1\",\"80,000 K\"\r\n" } end
    local async     = mp.command_native_async
    local calls     = {}
    mp.command_native_async = function(cmd, cb) calls[#calls + 1] = cmd.args[1] cb(true, stub.subprocess(cmd.args)) end
    local quit      = as(88002, win.record_own)
    mp.command_native_async = async
    t.eq(calls, { "tasklist" })
    t.eq(win.mpv_alive(88002), true)
    name = "notepad.exe"
    t.eq(win.mpv_alive(88002), false)
    quit[1]()
    t.eq(#records(88002), 0)
    stub.subprocess = nil
end)

t.test("two players in one process have their own client number", function()
    local kept, seen, count = {}, {}, 0
    local was               = package.loaded["src.process"]
    for i = 1, 8 do
        package.loaded["src.process"] = nil
        kept[i]                       = require 'src.process'
        local n                       = kept[i].instance
        t.ok(n >= 0 and n < 1000, n)
        if not seen[n] then count = count + 1 end
        seen[n] = true
    end
    package.loaded["src.process"] = was
    t.ok(count > 1, "all the same")
end)
