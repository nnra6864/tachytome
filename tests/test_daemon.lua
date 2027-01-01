local t       = ...
local stub    = t.stub
local mp      = require 'mp'
local utils   = require 'mp.utils'
local json    = require 'tests.json'
local daemon  = require 'src.daemon'
local install = require 'src.daemon_install'

local base = require('src.platform').get_state_dir() .. "/daemon"

local function sh(cmd) os.execute(cmd) end

local function write(path, text)
    sh("mkdir -p '" .. path:match("^(.*)/[^/]*$") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

local function beat(age)
    write(base .. "/daemon.json", json.encode({ version = 1, pid = 1, port = 1, beat = os.time() - age }))
end

local function list(sub)
    local out = {}
    local pipe = io.popen("ls '" .. base .. "/" .. sub .. "' 2>/dev/null")
    for line in pipe:lines() do out[#out + 1] = line end
    pipe:close()
    return out
end

local function reset()
    sh("rm -rf '" .. base .. "'")
end

local function with_timers(fn)
    local was    = mp.add_periodic_timer
    local timers = {}
    mp.add_periodic_timer = function(every, cb)
        local timer = { every = every, cb = cb, dead = false }
        timer.kill = function() timer.dead = true end
        timers[#timers + 1] = timer
        return timer
    end
    local ok, err = pcall(fn, timers)
    mp.add_periodic_timer = was
    assert(ok, err)
end

local function with_binary(found, fn)
    local was, find = stub.subprocess, install.find
    install.find    = function() return nil end
    stub.subprocess = function(args)
        if args[1] == "sh" then
            if found then return { status = 0, stdout = found .. "\n", stderr = "" } end
            return { status = 1, stdout = "", stderr = "" }
        end
    end
    local ok, err = pcall(fn)
    stub.subprocess = was
    install.find    = find
    assert(ok, err)
end

t.test("binary prefers bin/tachytome in the script folder, then PATH, then nil", function()
    local root = stub.root
    local dir  = stub.tmp .. "/scriptdir"
    write(dir .. "/bin/tachytome", "x")
    stub.root = dir
    with_binary("/usr/bin/tachytome", function()
        t.eq(daemon.binary(), dir .. "/bin/tachytome")
    end)
    stub.root = stub.tmp .. "/empty"
    with_binary("/usr/bin/tachytome", function()
        t.eq(daemon.binary(), "/usr/bin/tachytome")
    end)
    with_binary(nil, function()
        t.eq(daemon.binary(), nil)
    end)
    stub.root = root
end)

t.test("running is true only for a fresh readable daemon.json", function()
    reset()
    t.eq(daemon.running(), false, "missing")
    beat(3)
    t.eq(daemon.running(), true, "fresh")
    beat(10)
    t.eq(daemon.running(), true, "edge")
    beat(11)
    t.eq(daemon.running(), false, "stale")
    write(base .. "/daemon.json", "{broken")
    t.eq(daemon.running(), false, "broken")
end)

t.test("ensure answers true at once when running", function()
    reset()
    beat(0)
    local got
    daemon.ensure(function(ok) got = ok end)
    t.eq(got, true)
end)

t.test("ensure answers false with no binary", function()
    reset()
    local root = stub.root
    stub.root = stub.tmp .. "/empty"
    with_binary(nil, function()
        local got
        daemon.ensure(function(ok) got = ok end)
        t.eq(got, false)
    end)
    stub.root = root
end)

local function with_start(fn)
    local was      = mp.command_native_async
    local started  = {}
    mp.command_native_async = function(cmd, cb)
        started[#started + 1] = cmd
        if cb then cb(true, { status = 0 }) end
        return {}
    end
    local ok, err = pcall(fn, started)
    mp.command_native_async = was
    assert(ok, err)
end

t.test("ensure starts the daemon detached and polls until it runs", function()
    reset()
    with_binary("/usr/bin/tachytome", function()
        with_start(function(started)
            with_timers(function(timers)
                local got
                daemon.ensure(function(ok) got = ok end)
                t.eq(#started, 1)
                t.eq(started[1].args, { "/usr/bin/tachytome", "--exit-when-idle" })
                t.eq(started[1].detach, true)
                t.eq(started[1].playback_only, false)
                t.eq(timers[1].every, 0.25)
                timers[1].cb()
                timers[1].cb()
                t.eq(got, nil)
                beat(0)
                timers[1].cb()
                t.eq(got, true)
                t.eq(timers[1].dead, true)
            end)
        end)
    end)
end)

t.test("ensure gives up after five seconds", function()
    reset()
    with_binary("/usr/bin/tachytome", function()
        with_start(function()
            with_timers(function(timers)
                local got
                daemon.ensure(function(ok) got = ok end)
                for _ = 1, 19 do timers[1].cb() end
                t.eq(got, nil)
                timers[1].cb()
                t.eq(got, false)
                t.eq(timers[1].dead, true)
            end)
        end)
    end)
end)

t.test("concurrent ensure calls share one start", function()
    reset()
    with_binary("/usr/bin/tachytome", function()
        with_start(function(started)
            with_timers(function(timers)
                local a, b
                daemon.ensure(function(ok) a = ok end)
                daemon.ensure(function(ok) b = ok end)
                t.eq(#started, 1)
                t.eq(#timers, 1)
                beat(0)
                timers[1].cb()
                t.eq({ a, b }, { true, true })
            end)
        end)
    end)
end)

t.test("at converts 1-based to 0-based and keeps nil", function()
    t.eq(daemon.at(1), 0)
    t.eq(daemon.at(5), 4)
    t.eq(daemon.at(nil), nil)
end)

t.test("send writes a valid request and leaves no tmp file", function()
    reset()
    t.ok(daemon.send("cancel", { id = "abc" }))
    local files = list("in")
    t.eq(#files, 1)
    t.ok(files[1]:match("^%d+%-" .. daemon.client .. "%-%d+%.json$"), files[1])
    local f = io.open(base .. "/in/" .. files[1])
    local req = json.decode(f:read("*a"))
    f:close()
    t.eq(req, { type = "cancel", version = 1, client = daemon.client, id = "abc" })
end)

t.test("send names sort in send order", function()
    reset()
    for i = 1, 12 do daemon.send("stay", { i = i }) end
    local files = list("in")
    t.eq(#files, 12)
    for i, name in ipairs(files) do
        local f = io.open(base .. "/in/" .. name)
        local req = json.decode(f:read("*a"))
        f:close()
        t.eq(req.i, i, name)
    end
end)

t.test("read always rereads and drops missing or broken files", function()
    reset()
    write(base .. "/queue.json", '{"version":1,"jobs":[],"claimed":null}')
    t.eq(daemon.read("queue.json"), { version = 1, jobs = {} })
    write(base .. "/queue.json", '{"version":1,"jobs":[],"claimed":5952}')
    t.eq(daemon.read("queue.json").claimed, 5952, "same size, same second")
    write(base .. "/devices.json", "{nope")
    t.eq(daemon.read("devices.json"), nil)
    t.eq(daemon.read("jobs/none.json"), nil)
end)

t.test("attach creates the client file, sends one hello and removes the file on shutdown", function()
    reset()
    with_timers(function(timers)
        daemon.attach()
        daemon.attach()
        t.eq(#timers, 1)
        t.eq(timers[1].every, 5)
        t.ok(io.open(base .. "/clients/" .. daemon.client), "client file")
        sh("rm '" .. base .. "/clients/" .. daemon.client .. "'")
        timers[1].cb()
        t.ok(io.open(base .. "/clients/" .. daemon.client), "touched again")
        local uses  = daemon.uses
        daemon.uses = function() return { "/v/a.mkv" } end
        stub.emit("start-file")
        daemon.uses = uses
        t.eq(daemon.read("clients/" .. daemon.client), { uses = { "/v/a.mkv" } }, "says what it plays right away")
        local files = list("in")
        t.eq(#files, 1)
        local f = io.open(base .. "/in/" .. files[1])
        local req = json.decode(f:read("*a"))
        f:close()
        t.eq(req.type, "hello")
        t.eq(req.ffmpeg, "ffmpeg")
        stub.emit("shutdown")
        t.eq(io.open(base .. "/clients/" .. daemon.client), nil)
    end)
end)

t.test("a daemon that doesn't go with this version is reported once", function()
    local notify, shown = require 'src.notify', {}
    local show          = notify.show
    notify.show         = function(msg, osd) shown[#shown + 1] = { msg, osd } end
    local function run(pid, release)
        write(base .. "/daemon.json", json.encode({ version = 1, pid = pid, port = 1, beat = os.time(), release = release }))
        daemon.sync()
        daemon.sync()
    end
    local ok, err = pcall(function()
        reset()
        with_timers(function()
            daemon.attach()
            run(1001, "9.0.0")
            t.eq(#shown, 1)
            t.ok(shown[1][1]:find("9.0.0", 1, true), "names the version")
            t.eq(shown[1][2], true)
            run(1002, "0.0.1")
            t.eq(#shown, 2)
            run(1003, "3.0.0")
            run(1004, nil)
            t.eq(#shown, 2)
        end)
    end)
    notify.show = show
    reset()
    t.ok(ok, err)
end)

t.test("a request that can't be written fully is never handed to the daemon", function()
    reset()
    local open = io.open
    io.open = function(path, mode)
        local f, err = open(path, mode)
        if not f or mode ~= "wb" then return f, err end
        return {
            write = function(self) return self end,
            close = function()
                f:close()
                return nil, "No space left on device", 28
            end
        }
    end
    local ok, sent = pcall(daemon.send, "submit", { id = "a" })
    io.open = open
    t.eq({ ok, sent }, { true, false })
    t.eq(list("in"), {})
end)

t.test("read tells a missing file from one it can't read or parse", function()
    reset()
    local function problem(name) return select(2, daemon.read(name)) end
    t.eq(problem("queue.json"), "missing")
    write(base .. "/queue.json", "{broken")
    t.eq(problem("queue.json"), "broken")
    write(base .. "/queue.json", "")
    t.eq(problem("queue.json"), "broken")
    write(base .. "/folder.json/x", "x")
    t.eq(problem("folder.json"), "unread")
    write(base .. "/queue.json", '{"jobs":[]}')
    t.eq(problem("queue.json"), nil)
    reset()
end)

t.test("requests lists what the daemon hasn't read yet", function()
    reset()
    t.eq({ daemon.requests() }, { {}, false })
    write(base .. "/in/1-1-1.json", '{"type":"submit","id":"a"}')
    write(base .. "/in/1-1-2.json.tmp", "{")
    t.eq({ daemon.requests() }, { { { type = "submit", id = "a" } }, false })
    write(base .. "/in/1-1-3.json", "{broken")
    t.eq(select(2, daemon.requests()), true)
    reset()
end)
