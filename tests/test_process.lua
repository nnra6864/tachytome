local t        = ...
local stub     = t.stub
local platform = require 'src.platform'
local process  = require 'src.process'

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
