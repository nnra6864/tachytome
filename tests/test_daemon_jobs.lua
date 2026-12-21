local t      = ...
local stub   = t.stub
local mp     = require 'mp'
local daemon = require 'src.daemon'
local jobs   = require 'src.daemon_jobs'
local render = require 'src.render'
local queue  = require 'src.queue'

local function job(args, input, extra)
    local settings = { input_file = input, output_file = "/out/a.mkv", final_name = "a.mkv", mark_in = 1, mark_out = 5 }
    for k, v in pairs(extra or {}) do settings[k] = v end
    return { settings = settings, runtime = { args = args, output_arg_index = #args, temp_file = "/out/a.tmp.mkv", duration = 4 } }
end

t.test("daemon_job puts placeholders where the input and output go and leaves the job alone", function()
    local j    = job({ "ffmpeg", "-ss", "1", "-i", "/v/a.mp4", "-c:v", "libsvtav1", "-crf", "30", "/out/a.tmp.mkv" }, "/v/a.mp4")
    local d    = jobs.daemon_job(j)
    t.eq(d.args, { "ffmpeg", "-ss", "1", "-i", "{input}", "-c:v", "libsvtav1", "-crf", "30", "{output}" })
    t.eq(j.runtime.args[5], "/v/a.mp4")
    t.eq(j.runtime.args[10], "/out/a.tmp.mkv")
    t.eq(d.input, { path = "/v/a.mp4" })
    t.eq(d.temp, "/out/a.tmp.mkv")
    t.eq(d.needs.encoder, "libsvtav1")
    t.eq(#d.needs.features, 0)
    t.eq(d.owner, 4242)
    t.eq(#d.id, 32)
    t.eq(d.id:match("^%x+$") ~= nil, true)
    t.eq(d.settings, j.settings)
end)

t.test("daemon_job keeps URL headers out of args and lossless copies need no encoder", function()
    local j = job({ "ffmpeg", "-headers", "A: 1\r\nB: 2\r\n", "-user_agent", "ua", "-i", "https://x/y.mp4", "-c:v", "copy", "-bsf:v", "setts=ts=1", "/out/a.tmp.mkv" }, "https://x/y.mp4")
    local d = jobs.daemon_job(j)
    t.eq(d.args[3], "{headers}")
    t.eq(d.args[7], "{input}")
    t.eq(d.input, { url = "https://x/y.mp4", headers = { "A: 1", "B: 2" } })
    t.eq(d.needs.encoder, nil)
    t.eq(d.needs.features, { "setts" })
    t.eq(j.runtime.args[3], "A: 1\r\nB: 2\r\n")
end)

local function with_daemon(queue_json, ages, fn)
    local read, send, age = daemon.read, daemon.send, daemon.client_age
    local sent = {}
    daemon.read       = function(name)
        if name == "queue.json" then return { jobs = queue_json } end
        return { log = "boom", error = "boom" }
    end
    daemon.send       = function(type, f) sent[#sent + 1] = { type = type, id = f.id } end
    daemon.client_age = function(pid) return ages[pid] end
    local ok, err = pcall(fn, sent)
    daemon.read, daemon.send, daemon.client_age = read, send, age
    assert(ok, err)
end

local function hooks(log)
    return {
        finish = function(entry, ack) log[#log + 1] = "finish " .. entry.id; ack() end,
        failed = function(entry) log[#log + 1] = "failed " .. entry.id end
    }
end

t.test("the owner claims its done job, then finishes and acks once claimed", function()
    local log = {}
    with_daemon({ { id = "a", owner = 4242, state = "done" } }, {}, function(sent)
        t.eq(jobs.tick(hooks(log)), true)
        t.eq(sent, { { type = "claim", id = "a" } })
    end)
    with_daemon({ { id = "a", owner = 4242, state = "done", claimed = 4242 } }, {}, function(sent)
        jobs.tick(hooks(log))
        t.eq(log, { "finish a" })
        t.eq(sent, { { type = "ack", id = "a" } })
    end)
end)

t.test("another client's done job is claimed only when its owner is gone", function()
    local log = {}
    with_daemon({ { id = "b", owner = 7, state = "done" } }, { [7] = 3 }, function(sent)
        t.eq(jobs.tick(hooks(log)), false)
        t.eq(#sent, 0)
    end)
    with_daemon({ { id = "b", owner = 7, state = "done" } }, { [7] = 30 }, function(sent)
        t.eq(jobs.tick(hooks(log)), true)
        t.eq(sent, { { type = "claim", id = "b" } })
    end)
    with_daemon({ { id = "c", owner = 8, state = "done" } }, {}, function(sent)
        jobs.tick(hooks(log))
        t.eq(sent, { { type = "claim", id = "c" } })
    end)
end)

t.test("a job claimed by someone else is skipped", function()
    local log = {}
    with_daemon({ { id = "d", owner = 4242, state = "done", claimed = 99 } }, {}, function(sent)
        t.eq(jobs.tick(hooks(log)), true)
        t.eq(#sent, 0)
        t.eq(#log, 0)
    end)
end)

t.test("a failed own job is reported once and stays in the daemon", function()
    local log = {}
    with_daemon({ { id = "e", owner = 4242, state = "failed" } }, {}, function(sent)
        jobs.tick(hooks(log))
        t.eq(jobs.tick(hooks(log)), false)
        t.eq(log, { "failed e" })
        t.eq(#sent, 0)
    end)
end)

t.test("queue_job uses the Lua renderer when there is no daemon", function()
    local was = daemon.ensure
    daemon.ensure = function(done) done(false) end
    local ok, err = pcall(function()
        queue.jobs = {}
        local j = job({ "ffmpeg", "-i", "/v/a.mp4", "/out/a.tmp.mkv" }, "/v/a.mp4")
        queue.editing = j
        render.queue_job(j)
        t.eq(queue.jobs[1], j)
    end)
    queue.editing = nil
    queue.jobs    = {}
    daemon.ensure = was
    assert(ok, err)
end)

t.test("resume_daemon does nothing without a daemon and attaches and watches with one", function()
    local running, attach, watch = daemon.running, daemon.attach, jobs.watch
    local calls = {}
    daemon.attach = function() calls[#calls + 1] = "attach" end
    jobs.watch    = function() calls[#calls + 1] = "watch" end
    local ok, err = pcall(function()
        daemon.running = function() return false end
        render.resume_daemon()
        t.eq(calls, {})
        daemon.running = function() return true end
        render.resume_daemon()
        t.eq(calls, { "attach", "watch" })
    end)
    daemon.running, daemon.attach, jobs.watch = running, attach, watch
    assert(ok, err)
end)
