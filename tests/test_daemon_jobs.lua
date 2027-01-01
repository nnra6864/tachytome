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
    t.eq(d.owner, daemon.client)
    t.eq(#d.id, 32)
    t.eq(tonumber(d.id:sub(1, 8), 16), daemon.client, "no other player can make the same id")
    t.eq(#d.id, 32)
    t.eq(d.id:match("^%x+$") ~= nil, true)
    t.eq(d.settings, j.settings)
end)

t.test("daemon progress counts frames like local renders, not ffmpeg's timestamps", function()
    local j = job({ "ffmpeg", "-i", "/v/a.mp4", "/out/a.tmp.mkv" }, "/v/a.mp4")
    j.runtime.total_frames = 100
    local d = jobs.daemon_job(j)
    t.eq(j.settings.total_frames, nil)
    local percent = render.read_progress("frame=50\nfps=10\nout_time_us=99000000\n", jobs.runtime_of(d))
    t.eq(percent, 50)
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

t.test("only this player's waiting renders that may go there, or one that's there, wait for a device", function()
    local function waits(entry)
        entry.owner = entry.owner or daemon.client
        return { jobs.waits_for({ entry }, "desk") }
    end
    t.eq(waits({ state = "waiting" }), { true, false })
    t.eq(waits({ state = "waiting", device = "desk" }), { true, true })
    t.eq(waits({ state = "rendering", running_on = "desk" }), { true, false })
    t.eq(waits({ state = "waiting", device = "local" }), { false })
    t.eq(waits({ state = "rendering", running_on = "local" }), { false })
    t.eq(waits({ state = "waiting", owner = daemon.client + 1 }), { false })
    t.eq({ jobs.waits_for({}, "desk") }, { false })
end)

t.test("the owner claims its done job, then finishes and acks once claimed", function()
    local log = {}
    with_daemon({ { id = "a", owner = daemon.client, state = "done" } }, {}, function(sent)
        t.eq(jobs.tick(hooks(log)), true)
        t.eq(sent, { { type = "claim", id = "a" } })
    end)
    with_daemon({ { id = "a", owner = daemon.client, state = "done", claimed = daemon.client } }, {}, function(sent)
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
    with_daemon({ { id = "d", owner = daemon.client, state = "done", claimed = 99 } }, {}, function(sent)
        t.eq(jobs.tick(hooks(log)), true)
        t.eq(#sent, 0)
        t.eq(#log, 0)
    end)
end)

t.test("a failed own job is reported once and stays in the daemon", function()
    local log = {}
    with_daemon({ { id = "e", owner = daemon.client, state = "failed" } }, {}, function(sent)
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

t.test("resume_daemon does nothing without a daemon, attaches and watches with one, starts it when remote is on or jobs are left", function()
    local read, ensure = daemon.read, daemon.ensure
    local requests     = daemon.requests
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
        daemon.running = function() return false end
        daemon.read    = function() return { on = true } end
        daemon.ensure  = function(done)
            calls[#calls + 1] = "start"
            done(true)
        end
        render.resume_daemon()
        t.eq(calls, { "attach", "watch", "start", "attach", "watch" })
        calls = {}
        for _, state in ipairs({ "waiting", "rendering", "done" }) do
            daemon.read = function(name) return name == "queue.json" and { jobs = { { id = "f", state = "failed" }, { id = "l", state = state } } } or nil end
            render.resume_daemon()
            t.eq(calls, { "start", "attach", "watch" }, state)
            calls = {}
        end
        daemon.read = function(name) return name == "queue.json" and { jobs = { { id = "f", state = "failed" } } } or nil end
        render.resume_daemon()
        t.eq(calls, {}, "only failed ones")
        daemon.requests = function() return { { type = "submit", id = "s", settings = {} } }, false end
        render.resume_daemon()
        t.eq(calls, { "start", "attach", "watch" }, "a job the daemon never read")
    end)
    daemon.read, daemon.ensure = read, ensure
    daemon.requests            = requests
    daemon.running, daemon.attach, jobs.watch = running, attach, watch
    assert(ok, err)
end)

local function with_files(data, info, fn)
    local read, send, running = daemon.read, daemon.send, daemon.running
    local sent = {}
    daemon.read    = function(name)
        if name == "queue.json" then return data end
        return info
    end
    daemon.send    = function(type, f) sent[#sent + 1] = type .. (f and f.id and (" " .. f.id) or "") end
    daemon.running = function() return true end
    local ok, err = pcall(fn, sent)
    daemon.read, daemon.send, daemon.running = read, send, running
    assert(ok, err)
end

t.test("a rendering own daemon job draws its progress and the overlay goes when none is active", function()
    local entry = { id = "p", owner = daemon.client, state = "rendering", settings = { final_name = "a.mkv", mark_in = 0, mark_out = 10 } }
    local other = { id = "q", owner = daemon.client, state = "waiting", settings = { final_name = "b.mkv" } }
    local attach, watch = daemon.attach, jobs.watch
    local hooks_real
    daemon.attach = function() end
    jobs.watch    = function(h) hooks_real = h end
    local before = #stub.overlays
    local ok, err = pcall(function()
        with_files({ jobs = { entry, other } }, { progress = "out_time_us=5000000\nspeed=1.0x" }, function()
            render.resume_daemon()
            hooks_real.progress(jobs.active({ entry, other }))
            local ov = stub.overlays[#stub.overlays]
            t.eq(#stub.overlays, before + 1)
            t.eq(ov.shown, true)
            t.eq(ov.data:find("%[1/2%]") ~= nil, true)
            t.eq(ov.data:find("50") ~= nil, true)
            hooks_real.progress(jobs.active({ other }))
            t.eq(ov.shown, false)
        end)
    end)
    daemon.attach, jobs.watch = attach, watch
    assert(ok, err)
end)

t.test("renders of other players show their progress too, until they end or the daemon is gone", function()
    local function theirs(id, state) return { id = id, owner = daemon.client + 1, state = state, settings = { final_name = id .. ".mkv", mark_in = 0, mark_out = 10 } } end
    local list   = { theirs("a", "rendering"), theirs("b", "waiting") }
    local age    = daemon.client_age
    local shown  = {}
    local hooks  = { progress = function(active, total) shown = { #active, total } end }
    daemon.client_age = function() return 1 end
    local ok, err = pcall(with_files, { jobs = list }, {}, function()
        t.eq(jobs.tick(hooks), true, "watches while it renders")
        t.eq(shown, { 1, 2 })
        daemon.running = function() return false end
        t.eq(jobs.tick(hooks), false)
        t.eq(shown, { 0, 0 })
        daemon.running = function() return true end
        list[1].state  = "waiting"
        t.eq(jobs.tick(hooks), false)
        t.eq(shown, { 0, 2 })
    end)
    daemon.client_age = age
    assert(ok, err)
end)

t.test("pause, resume and queue_pause are chosen by the daemon job state", function()
    local mine = function(state) return { id = "p", owner = daemon.client, state = state, settings = { final_name = "a.mkv" } } end
    with_files({ jobs = { mine("rendering") } }, {}, function(sent)
        render.toggle_pause()
        t.eq(sent, { "pause p" })
    end)
    with_files({ jobs = { mine("paused") } }, {}, function(sent)
        render.toggle_pause()
        t.eq(sent, { "resume p" })
    end)
    with_files({ jobs = { { id = "w", owner = 1, state = "waiting" } } }, {}, function(sent)
        render.toggle_pause()
        t.eq(sent, { "queue_pause" })
    end)
    with_files({ paused = true, jobs = { { id = "w", owner = 1, state = "waiting" } } }, {}, function(sent)
        render.toggle_pause()
        t.eq(sent, { "queue_resume" })
    end)
    with_files({ jobs = {} }, {}, function(sent)
        render.toggle_pause()
        t.eq(sent, {})
    end)
end)

t.test("renders other players started pause and resume too, and the menu shows it", function()
    local function theirs(id, state) return { id = id, owner = daemon.client + 1, state = state, settings = { final_name = id .. ".mkv" } } end
    with_files({ jobs = { theirs("a", "rendering"), theirs("b", "waiting") } }, {}, function(sent)
        t.eq(render.is_paused(), false)
        render.toggle_pause()
        t.eq(sent, { "pause a" })
    end)
    with_files({ jobs = { theirs("a", "paused"), theirs("b", "waiting") } }, {}, function(sent)
        t.eq(render.is_paused(), true)
        render.toggle_pause()
        t.eq(sent, { "resume a" })
    end)
    with_files({ jobs = { theirs("a", "paused"), theirs("c", "rendering") } }, {}, function(sent)
        t.eq(render.is_paused(), false)
        render.toggle_pause()
        t.eq(sent, { "pause c" })
    end)
    with_files({ paused = true, jobs = {} }, {}, function() t.eq(render.is_paused(), true) end)
end)

t.test("a pause the daemon hasn't read yet already counts", function()
    local requests = daemon.requests
    local unread   = { { type = "pause", id = "a" } }
    daemon.requests = function() return unread, false end
    local ok, err = pcall(with_files, { jobs = { { id = "a", owner = 1, state = "rendering", settings = { final_name = "a.mkv" } } } }, {}, function(sent)
        t.eq(render.is_paused(), true)
        render.toggle_pause()
        t.eq(sent, { "resume a" })
        unread[2] = { type = "resume", id = "a" }
        t.eq(render.is_paused(), false)
        unread = { { type = "queue_pause" }, { type = "pause", id = "a" } }
        t.eq(jobs.pausing().queue, true)
    end)
    daemon.requests = requests
    assert(ok, err)
end)

t.test("a local render in this mpv still pauses through the Lua renderer while a daemon runs", function()
    with_files({ jobs = { { id = "p", owner = daemon.client, state = "rendering", settings = { final_name = "a.mkv" } } } }, {}, function(sent)
        queue.jobs[1] = { settings = { final_name = "local.mkv" }, runtime = {} }
        local ok, err = pcall(render.toggle_pause)
        queue.jobs[1]      = nil
        queue.queue_paused = false
        assert(ok, err)
        t.eq(sent, {})
    end)
end)

t.test("is_path_in_use sees a daemon job's output unless it failed", function()
    local function listed(state) return { jobs = { { id = "x", owner = 1, state = state, settings = { output_file = "/nowhere/q.mkv" } } } } end
    with_files(listed("waiting"), {}, function()
        t.eq(queue.is_path_in_use("/nowhere/q.mkv"), true)
        t.eq(queue.is_path_in_use("/nowhere/other.mkv"), false)
    end)
    with_files(listed("failed"), {}, function()
        t.eq(queue.is_path_in_use("/nowhere/q.mkv"), false)
    end)
end)

t.test("several active renders draw a line each, with the device that has them", function()
    local lang    = require 'src.lang'
    local entries = {
        { id = "a", owner = daemon.client, state = "rendering", running_on = "nas",   settings = { final_name = "a.mkv", mark_in = 0, mark_out = 10 } },
        { id = "b", owner = daemon.client, state = "rendering", running_on = "local", settings = { final_name = "b.mkv", mark_in = 0, mark_out = 10 } },
        { id = "c", owner = daemon.client, state = "waiting",   settings = { final_name = "c.mkv" } }
    }
    local attach, watch = daemon.attach, jobs.watch
    local hooks_real
    daemon.attach = function() end
    jobs.watch    = function(h) hooks_real = h end
    with_files({ jobs = entries }, { progress = "out_time_us=5000000\nspeed=1.0x" }, function(sent)
        render.resume_daemon()
        hooks_real.progress(jobs.active(entries))
        local lines = {}
        for line in (stub.overlays[#stub.overlays].data .. "\\N"):gmatch("(.-)\\N") do lines[#lines + 1] = line end
        t.eq(#lines, 2)
        t.ok(lines[1]:find("[1/3] " .. lang.t("render_progress_on", { name = "a", device = "nas", progress = "50%" }), 1, true), lines[1])
        t.ok(lines[2]:find("[2/3] " .. lang.t("render_progress", { name = "b", progress = "50%" }), 1, true), lines[2])
        hooks_real.progress(jobs.active({}))
        render.toggle_pause()
        t.eq(sent, { "pause a", "pause b" })
        entries[1].state, entries[2].state = "paused", "paused"
        hooks_real.progress(jobs.active(entries))
        t.ok(stub.overlays[#stub.overlays].data:find(lang.t("queue_paused_job", { name = "a" }), 1, true), "says it's paused")
        hooks_real.progress(jobs.active({}))
        render.toggle_pause()
        t.eq({ sent[3], sent[4] }, { "resume a", "resume b" })
    end)
    daemon.attach, jobs.watch = attach, watch
end)

local span = { format = "matroska,webm", start = 0, reads_from = 10, reads_to = 21, streams = { { type = "video", time_base = "1/1000" } } }

t.test("a job says it can be cut only when the cut is exact and smaller, and keeps what cutting needs", function()
    local function made(input, losses, duration)
        local j = job({ "ffmpeg", "-i", input, "/out/a.tmp.mkv" }, input, { input_duration = duration })
        j.runtime.losses = losses
        return jobs.daemon_job(j)
    end
    local d = made("/v/a.mkv", span, 60)
    t.eq(d.can_cut, true)
    t.eq(d.cut_ext, ".mkv")
    t.eq(d.settings.extract, span)
    t.eq(made("/v/a.mkv", span, nil).can_cut, true)
    t.eq(made("https://x/a.mkv", span, 60).can_cut, nil)
    t.eq(made("https://x/a.mkv", span, 60).cut_ext, nil)
    t.eq(made("/v/a.avi", { format = "avi", start = 0, reads_from = 10, reads_to = 21, streams = span.streams }, 60).can_cut, nil)
    local whole = { format = span.format, start = 0, reads_from = 0, reads_to = 60, streams = span.streams }
    t.eq(made("/v/a.mkv", whole, 60).can_cut, nil)
    t.eq(made("/v/a.mkv", whole, 90).can_cut, true)
end)

local function with_cuts(fn)
    local extract = require 'src.extract'
    local run, read, send, age, now = extract.run, daemon.read, daemon.send, daemon.client_age, mp.get_time
    local c = { sent = {}, runs = {}, cancelled = 0, time = 100 }
    c.entry = { id = "k" .. tostring(fn), owner = daemon.client, state = "cutting", can_cut = true, running_on = "nas", temp = "/out/.tachytome_tmp_1.mkv", settings = { input_file = "/v/a.mkv", extract = span } }
    extract.run       = function(input, _, base, done)
        c.runs[#c.runs + 1] = { input = input, base = base, done = done }
        return function() c.cancelled = c.cancelled + 1 end
    end
    daemon.read       = function() return { jobs = { c.entry } } end
    daemon.send       = function(type, f) c.sent[#c.sent + 1] = { type = type, path = f.path, ok = f.ok } end
    daemon.client_age = function() return c.age end
    mp.get_time       = function() return c.time end
    c.tick = function() return jobs.tick({}) end
    local ok, err = pcall(fn, c)
    c.entry.state = "failed"
    c.entry.owner = 1
    c.tick()
    extract.run, daemon.read, daemon.send, daemon.client_age, mp.get_time = run, read, send, age, now
    assert(ok, err)
end

t.test("the owner claims a cut once, makes it when the daemon agrees and says it's there", function()
    with_cuts(function(c)
        t.eq(c.tick(), true)
        c.tick()
        t.eq(#c.sent, 1)
        local path = c.sent[1].path
        t.eq(c.sent[1].type, "cut_claim")
        t.ok(path:find("^/out/%.tachytome_tmp_1_cut%d+%-%d+%.mkv$"), path)
        t.eq(#c.runs, 0)
        c.entry.claimed, c.entry.cut = daemon.client, { path = path, ready = false }
        c.tick()
        c.tick()
        t.eq(#c.runs, 1)
        t.eq(c.runs[1].base .. ".mkv", path)
        c.runs[1].done(path)
        t.eq(c.sent[2], { type = "cut", path = path, ok = true })
    end)
end)

t.test("a cut that can't be made says so, one that's not wanted any more is stopped", function()
    with_cuts(function(c)
        c.tick()
        c.entry.claimed, c.entry.cut = daemon.client, { path = c.sent[1].path, ready = false }
        c.tick()
        c.runs[1].done(nil, "extract_tags")
        t.eq(c.sent[2].ok, false)
    end)
    with_cuts(function(c)
        c.tick()
        c.entry.claimed, c.entry.cut = daemon.client, { path = c.sent[1].path, ready = false }
        c.tick()
        c.entry.state, c.entry.claimed, c.entry.cut = "waiting", nil, nil
        c.tick()
        t.eq(c.cancelled, 1)
        c.entry.state = "cutting"
        c.tick()
        t.eq(#c.sent, 2)
        t.ok(c.sent[2].path ~= c.sent[1].path, "another path")
    end)
end)

t.test("another mpv cuts only when the owner is gone, and leaves a claimed one alone", function()
    with_cuts(function(c)
        c.entry.owner, c.age = 7, 3
        t.eq(c.tick(), false)
        t.eq(#c.sent, 0)
        c.entry.claimed = 9
        c.age = 30
        c.tick()
        t.eq(#c.sent, 0)
        c.entry.claimed = nil
        t.eq(c.tick(), true)
        t.eq(c.sent[1].type, "cut_claim")
    end)
end)

local function at_time(fn)
    local now   = mp.get_time
    local clock = { time = 1000 }
    mp.get_time = function() return clock.time end
    local ok, err = pcall(fn, clock)
    mp.get_time = now
    assert(ok, err)
end

t.test("a finished job the daemon still lists is acked again after a while, not finished again", function()
    local log = {}
    at_time(function(clock)
        with_daemon({ { id = "again", owner = daemon.client, state = "done", claimed = daemon.client } }, {}, function(sent)
            jobs.tick(hooks(log))
            jobs.tick(hooks(log))
            t.eq(#sent, 1)
            clock.time = clock.time + 6
            jobs.tick(hooks(log))
            t.eq(sent, { { type = "ack", id = "again" }, { type = "ack", id = "again" } })
            t.eq(log, { "finish again" })
        end)
    end)
end)

t.test("a job that fails again after it ran again is reported again", function()
    local log   = {}
    local entry = { id = "twice", owner = daemon.client, state = "failed" }
    with_daemon({ entry }, {}, function()
        jobs.tick(hooks(log))
        entry.state = "rendering"
        jobs.tick(hooks(log))
        entry.state = "failed"
        jobs.tick(hooks(log))
        jobs.tick(hooks(log))
        t.eq(log, { "failed twice", "failed twice" })
    end)
end)

t.test("a retry that fails before it was seen running is reported, the old failure isn't", function()
    local log     = {}
    local request = stub.tmp .. "/retry.json"
    with_daemon({ { id = "fast", owner = daemon.client, state = "failed" } }, {}, function()
        jobs.tick(hooks(log))
        daemon.send = function() return request end
        local f = assert(io.open(request, "w"))
        f:close()
        jobs.retry("fast")
        t.eq(jobs.tick(hooks(log)), true, "watches until the daemon took it")
        jobs.tick(hooks(log))
        t.eq(#log, 1)
        os.remove(request)
        jobs.tick(hooks(log))
        t.eq(#log, 1, "queue.json is read again first")
        jobs.tick(hooks(log))
        t.eq(#log, 2)
        t.eq(jobs.tick(hooks(log)), false)
    end)
end)

local function with_submits(fn)
    local lang   = require 'src.lang'
    local notify = require 'src.notify'
    local names  = { "read", "send", "running", "attach", "ensure" }
    local was    = {}
    local show   = notify.show
    local watch  = jobs.watch
    local c      = { jobs = {}, up = true, shown = {}, requests = 0, sends = true, lang = lang }
    for _, name in ipairs(names) do was[name] = daemon[name] end
    daemon.read    = function(name) return name == "queue.json" and { jobs = c.jobs } or nil end
    daemon.running = function() return c.up end
    daemon.attach  = function() end
    daemon.ensure  = function(done) c.ensured = done end
    daemon.send    = function(type, f)
        c.last = { type = type, id = f.id }
        if not c.sends then return false end
        c.requests = c.requests + 1
        c.request  = stub.tmp .. "/submit-" .. c.requests .. ".json"
        assert(io.open(c.request, "w")):close()
        return c.request
    end
    jobs.watch     = function(h) c.hooks = h end
    notify.show    = function(msg) c.shown[#c.shown + 1] = msg end
    c.tick         = function() return jobs.tick(c.hooks) end
    c.job          = function(input, output) return job({ "ffmpeg", "-i", input, "/out/a.tmp.mkv" }, input, { output_file = output }) end
    queue.jobs, queue.failed, queue.queue_paused = {}, {}, true
    local ok, err = pcall(at_time, function(clock)
        c.clock = clock
        fn(c)
    end)
    queue.jobs, queue.failed, queue.queue_paused, queue.total_jobs = {}, {}, false, 0
    for _, name in ipairs(names) do daemon[name] = was[name] end
    notify.show, jobs.watch = show, watch
    assert(ok, err)
end

local function taken(c)
    os.remove(c.request)
    c.jobs = { { id = c.last.id, owner = daemon.client, state = "waiting", settings = { input_file = "/v/s.mkv", output_file = "/v/o.mkv" } } }
end

t.test("a job counts from the moment it's queued, once, until the daemon drops it", function()
    with_submits(function(c)
        render.queue_job(c.job("/v/s.mkv", "/v/o.mkv"))
        t.eq(jobs.users("/v/s.mkv"), 1, "while the daemon starts")
        t.ok(queue.overwriter("/v/o.mkv"))
        t.eq(#jobs.pending(), 0)
        c.ensured(true)
        t.eq(c.last.type, "submit")
        t.eq(jobs.users("/v/s.mkv"), 1, "before queue.json has it")
        t.ok(queue.overwriter("/v/o.mkv"))
        t.eq(c.tick(), true)
        taken(c)
        t.eq(jobs.users("/v/s.mkv"), 1)
        t.eq(#jobs.pending(), 1)
        c.jobs = {}
        t.eq(jobs.users("/v/s.mkv"), 0)
        t.eq(#queue.jobs, 0)
    end)
end)

t.test("a job that can't be sent renders here", function()
    with_submits(function(c)
        local j = c.job("/v/s.mkv", "/v/o.mkv")
        c.sends = false
        render.queue_job(j)
        c.ensured(true)
        t.eq(queue.jobs, { j })
        t.eq(jobs.users("/v/s.mkv"), 0, "only the local queue has it")
    end)
    with_submits(function(c)
        local j = c.job("/v/s.mkv", "/v/s.mkv")
        c.sends = false
        c.jobs  = { { id = "first", owner = daemon.client, state = "waiting", settings = { input_file = "/v/s.mkv", output_file = "/v/1.mkv" } } }
        render.queue_job(j)
        c.ensured(true)
        t.eq(queue.jobs, { j })
        t.eq(c.shown[#c.shown], c.lang.t("queue_added_waits", { name = j.settings.final_name }))
        t.eq(#queue.failed, 0)
    end)
end)

t.test("a job says which files it reads and writes, in one spelling", function()
    local entry = jobs.daemon_job(job({ "ffmpeg", "-i", "/v/a.mkv", "/v/x.tmp" }, "/v/./a.mkv", { output_file = "/v/sub/../b.mkv" }))
    t.eq({ entry.reads, entry.writes }, { "/v/a.mkv", "/v/b.mkv" })
    entry = jobs.daemon_job(job({ "ffmpeg", "-i", "https://x/a", "/v/x.tmp" }, "https://x/a", { output_file = "/v/b.mkv" }))
    t.eq({ entry.reads, entry.writes }, { nil, "/v/b.mkv" })
end)

t.test("a render here waits for the daemon's and earlier ones with the same file, the others go first", function()
    with_submits(function(c)
        local was, ran = stub.subprocess, {}
        local save     = queue.save
        local function local_job(input, output)
            return { settings = { input_file = input, output_file = output, final_name = output:match("[^/]+$") }, runtime = { args = { "ffmpeg", "-i", input, output }, output_arg_index = 4, temp_file = output .. ".tmp", duration = 1 } }
        end
        local function run()
            ran = {}
            render.process_queue()
            return ran
        end
        queue.save      = function() end
        stub.subprocess = function(args)
            for i, arg in ipairs(args) do
                if args[i - 1] == "-i" then ran[#ran + 1] = arg end
            end
            return { status = 1, stdout = "", stderr = "" }
        end
        local ok, err = pcall(function()
            queue.queue_paused = false
            c.jobs             = { { id = "a", owner = daemon.client, state = "waiting", settings = { input_file = "/v/clip.mkv", output_file = "/v/1.mkv" } } }
            queue.jobs         = { local_job("/v/b.mkv", "/v/clip.mkv"), local_job("/v/clip.mkv", "/v/c.mkv"), local_job("/v/d.mkv", "/v/e.mkv"), local_job("/v/f.mkv", "/v/1.mkv") }
            t.eq(run(), { "/v/d.mkv" })
            t.eq(#queue.jobs, 3)
            for _, st in ipairs({ "rendering", "done" }) do
                c.jobs[1].state = st
                t.eq(run(), {}, st)
            end
            c.jobs[1].state = "failed"
            t.eq(run(), { "/v/b.mkv", "/v/clip.mkv", "/v/f.mkv" })
        end)
        stub.subprocess = was
        queue.save      = save
        assert(ok, err)
    end)
end)

t.test("a job that shares a file with one rendering here goes after it here, not to the daemon", function()
    with_submits(function(c)
        local first, second = c.job("/v/s.mkv", "/v/o.mkv"), c.job("/v/x.mkv", "/v/s.mkv")
        queue.jobs = { first }
        render.queue_job(second)
        c.ensured(true)
        t.eq(queue.jobs, { first, second })
        t.eq(c.last, nil)
    end)
    with_submits(function(c)
        queue.jobs = { c.job("/v/s.mkv", "/v/o.mkv") }
        render.queue_job(c.job("/v/s.mkv", "/v/p.mkv"))
        c.ensured(true)
        t.eq(c.last.type, "submit", "reading the same source is fine")
        t.eq(#queue.jobs, 1)
        taken(c)
        jobs.pending()
    end)
end)

t.test("a job the daemon never read because it died is taken back and renders here", function()
    with_submits(function(c)
        local j = c.job("/v/s.mkv", "/v/o.mkv")
        render.submit_daemon(j)
        c.clock.time = c.clock.time + 60
        t.eq(c.tick(), true)
        t.eq(#queue.jobs, 0, "a slow daemon may still take it")
        c.up = false
        c.tick()
        c.clock.time = c.clock.time + 4
        c.tick()
        t.eq(#queue.jobs, 0)
        c.clock.time = c.clock.time + 2
        c.tick()
        t.eq(queue.jobs, { j })
        t.eq(io.open(c.request), nil, "a new daemon can't render it too")
        t.eq(c.tick(), false)
    end)
end)

t.test("a job the daemon took and lost is listed as failed", function()
    with_submits(function(c)
        local j = c.job("/v/s.mkv", "/v/o.mkv")
        render.submit_daemon(j)
        os.remove(c.request)
        c.tick()
        t.eq(#queue.failed, 0)
        c.clock.time = c.clock.time + 6
        c.tick()
        t.eq(#queue.jobs, 0)
        t.eq(queue.failed[1].settings, j.settings)
        t.eq(c.shown, { c.lang.t("render_failed", { name = "a.mkv", error = c.lang.t("render_error_lost") }) })
        t.eq(jobs.users("/v/s.mkv"), 0)
    end)
end)

t.test("a job cancelled before the daemon listed it is just gone", function()
    with_submits(function(c)
        render.submit_daemon(c.job("/v/s.mkv", "/v/o.mkv"))
        local request = c.request
        local gone    = false
        jobs.cancel(c.last.id, function() gone = true end)
        os.remove(request)
        c.tick()
        t.eq(gone, false)
        c.clock.time = c.clock.time + 6
        c.tick()
        c.tick()
        t.eq(gone, true)
        t.eq(#queue.jobs + #queue.failed, 0)
    end)
end)

t.test("a downloaded input stays while a job the daemon just got reads it", function()
    with_submits(function(c)
        local input = stub.tmp .. "/submitted-download.mkv"
        assert(io.open(input, "w")):close()
        local j             = c.job(input, "/v/o.mkv")
        j.settings.download = "https://x/v"
        render.submit_daemon(j)
        queue.release(j.settings)
        local f = io.open(input)
        t.ok(f, "still there")
        f:close()
        taken(c)
        jobs.pending()
        c.jobs = {}
        queue.release(j.settings)
        t.eq(io.open(input), nil)
    end)
end)

t.test("a queue that can't be read counts as needing every file, a missing one doesn't", function()
    local read, answer = daemon.read, { nil, "missing" }
    local path         = t.stub.tmp .. "/unsure.mkv"
    local f            = assert(io.open(path, "w"))
    f:close()
    daemon.read = function() return answer[1], answer[2] end
    local ok, err = pcall(function()
        t.eq(jobs.in_use(path), false)
        t.eq(jobs.read_later(path), false)
        for _, bad in ipairs({ { nil, "broken" }, { nil, "unread" }, { {} } }) do
            answer = bad
            t.eq(jobs.in_use(path), true)
            t.eq(jobs.users(path), 0)
            t.eq(jobs.read_later(path), true)
            t.eq(jobs.read_later(path .. ".new"), false)
        end
    end)
    daemon.read = read
    os.remove(path)
    assert(ok, err)
end)

t.test("a submit the daemon hasn't read yet protects its source, once", function()
    local requests  = daemon.requests
    local settings  = { input_file = "/v/in.mkv", output_file = "/out/in.mkv" }
    daemon.requests = function() return { { type = "submit", id = "s", settings = settings }, { type = "hold", id = "h" } }, false end
    local ok, err   = pcall(function()
        with_daemon({}, {}, function() t.eq(jobs.users("/v/in.mkv"), 1) end)
        with_daemon({ { id = "s", state = "waiting", settings = settings } }, {}, function() t.eq(jobs.users("/v/in.mkv"), 1) end)
    end)
    daemon.requests = requests
    assert(ok, err)
end)

t.test("a job isn't called lost while the daemon's queue can't be read", function()
    with_submits(function(c)
        render.submit_daemon(c.job("/v/s.mkv", "/v/o.mkv"))
        os.remove(c.request)
        local read  = daemon.read
        daemon.read = function() return nil, "unread" end
        c.tick()
        c.clock.time = c.clock.time + 6
        c.tick()
        t.eq(#queue.failed, 0)
        t.eq(jobs.users("/v/s.mkv"), 1)
        daemon.read = read
        c.tick()
        c.clock.time = c.clock.time + 6
        c.tick()
        t.eq(#queue.failed, 1)
    end)
end)

t.test("a job says what the daemon does once it's rendered, a download counts as its URL, a join as its clips", function()
    local args = { "ffmpeg", "-i", "/v/a.mp4", "/out/a.tmp.mkv" }
    t.eq(jobs.daemon_job(job(args, "/v/a.mp4", { input_size = 1000, input_duration = 9.5, trash_path = "gio trash", trash_source = true })).finish, {
        output        = "/out/a.mkv",
        trash         = "gio trash",
        trash_sources = true,
        sources       = { { path = "/v/a.mp4", size = 1000, duration = 9.5 } },
        duration      = 4
    })
    local download = jobs.daemon_job(job(args, "/v/a.mp4", { download = "https://x/v", input_size = 7 })).finish
    t.eq(download.sources, { { path = "https://x/v", size = 7 } })
    t.eq(download.trash_sources, false)
    local clips  = { { path = "/v/1.mp4", size = 1, mtime = 5, duration = 2 }, { path = "/v/2.mp4", size = 2, mtime = 6, duration = 3 } }
    local joined = jobs.daemon_job(job(args, "/v/list", { joined = clips })).finish
    t.eq(joined.sources, clips)
end)

t.test("a job the daemon finishes is never claimed, its owner shows it once and acks it", function()
    local log    = {}
    local entry  = { id = "fin", owner = daemon.client, state = "done", finish = { output = "/out/a.mkv", sources = {} }, settings = { input_file = "/v/a.mkv", output_file = "/out/a.mkv" } }
    local h      = hooks(log)
    h.finished   = function(e) log[#log + 1] = "finished " .. e.id end
    at_time(function(clock)
        with_daemon({ entry }, {}, function(sent)
            t.eq(jobs.tick(h), true)
            t.eq({ sent, log }, { {}, {} })
            t.ok(jobs.shares_file({ input_file = "/out/a.mkv", output_file = "/out/b.mkv" }), "not moved yet")
            entry.finished = { output_size = 10, render_s = 2 }
            t.ok(not jobs.shares_file({ input_file = "/out/a.mkv", output_file = "/out/b.mkv" }), "moved")
            t.eq(jobs.overwriter("/out/a.mkv"), nil)
            t.eq(jobs.unfinished(), false)
            t.eq(jobs.tick(h), true)
            jobs.tick(h)
            t.eq(log, { "finished fin" })
            t.eq(sent, { { type = "ack", id = "fin" } })
            clock.time = clock.time + 6
            jobs.tick(h)
            t.eq(#sent, 2)
            t.eq(#log, 1)
        end)
        entry.owner = 7
        with_daemon({ entry }, { [7] = 30 }, function(sent)
            t.eq(jobs.tick(h), false)
            t.eq({ #sent, #log }, { 0, 1 })
        end)
    end)
end)
