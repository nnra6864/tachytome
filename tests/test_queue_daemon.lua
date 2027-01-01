local t      = ...
local stub   = t.stub
local state  = require 'src.state'
local daemon = require 'src.daemon'
local queue  = require 'src.queue'
local render = require 'src.render'
local notify = require 'src.notify'
local build  = require 'src.build'
require 'src.menu'

local function entry(id, name, st, extra)
    local e = { id = id, owner = 7, state = st, settings = { input_file = "/v/" .. name, output_file = "/out/" .. name, final_name = name, mark_in = 1, mark_out = 5 } }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
end

local function list()
    return {
        entry("a", "a.mkv", "rendering"),
        entry("b", "b.mkv", "waiting"),
        entry("d", "d.mkv", "done"),
        entry("c", "c.mkv", "waiting"),
        entry("e", "e.mkv", "failed", { error = "boom" }),
        entry("f", "hdr.mkv", "failed", { error = "headers" })
    }
end

local function with_shared(jobs, fn)
    local running, read, send, attach = daemon.running, daemon.read, daemon.send, daemon.attach
    local sent = {}
    daemon.attach  = function() sent.attached = #sent end
    daemon.running = function() return true end
    daemon.read    = function(name)
        if name == "queue.json" then return { jobs = jobs } end
        return { log = "line1\nline2", error = "boom" }
    end
    daemon.send    = function(type, fields)
        local req = { type = type }
        for k, v in pairs(fields or {}) do req[k] = v end
        sent[#sent + 1] = req
    end
    local ok, err = pcall(fn, sent)
    daemon.running, daemon.read, daemon.send, daemon.attach = running, read, send, attach
    queue.jobs, queue.failed = {}, {}
    assert(ok, err)
end

local function open_screen()
    require('src.queue_manager').show()
end

local function close_screen()
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
end

t.test("the adapter lists the daemon's jobs, done ones hidden, failed ones apart", function()
    with_shared(list(), function()
        local rows, failed = require('src.queue_daemon').rows()
        t.eq(#rows, 3)
        t.eq({ rows[1].id, rows[2].id, rows[3].id }, { "a", "b", "c" })
        t.eq(rows[1].is_active, true)
        t.eq(rows[2].can_move, true)
        t.eq(rows[2].title, "b.mkv")
        t.eq(#failed, 2)
        t.eq(failed[1].is_failed, true)
        t.eq(failed[1].rec.error, "line2")
        t.eq(failed[2].rec.error, require('src.lang').t("render_error_headers"))
    end)
end)

t.test("the screen puts the daemon's jobs after the local ones and its failed ones after the local failed", function()
    with_shared(list(), function()
        queue.jobs   = { { settings = { final_name = "l1.mkv", input_file = "/v/l1.mkv", output_file = "/out/l1.mkv" }, runtime = {} } }
        queue.failed = { { settings = { final_name = "lost.mkv", input_file = "/v/lost.mkv", output_file = "/out/lost.mkv" }, error = "bad" } }
        open_screen()
        local text = stub.text()
        local at   = {}
        for _, name in ipairs({ "l1.mkv", "a.mkv", "b.mkv", "c.mkv", "lost.mkv", "e.mkv", "hdr.mkv" }) do at[#at + 1] = text:find(name, 1, true) or 0 end
        for i = 1, #at do t.ok(at[i] > 0, "row " .. i .. " listed: " .. text) end
        for i = 2, #at do t.ok(at[i] > at[i - 1], "row " .. i .. " in order") end
        t.eq(text:find("d.mkv", 1, true), nil)
        close_screen()
    end)
end)

t.test("shift moves a waiting job past done ones with a 0-based position", function()
    with_shared(list(), function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("shift+DOWN")
        t.eq(sent, { { type = "move", id = "b", at = 3 } })
        stub.press("DOWN")
        stub.press("shift+DOWN")
        t.eq(#sent, 1)
        stub.press("shift+UP")
        t.eq(sent[2], { type = "move", id = "c", at = 1 })
        close_screen()
    end)
end)

t.test("a running job doesn't move and says so", function()
    with_shared(list(), function(sent)
        local shown = {}
        local show  = notify.show
        notify.show = function(msg, osd) shown[#shown + 1] = msg end
        open_screen()
        stub.press("shift+DOWN")
        notify.show = show
        t.eq(#sent, 0)
        t.eq(shown, { require('src.lang').t("queue_not_running") })
        close_screen()
    end)
end)

t.test("deleting cancels a waiting job at once and a running one after asking", function()
    with_shared(list(), function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("d")
        t.eq(sent, { { type = "cancel", id = "b" } })
        stub.press("UP")
        stub.press("d")
        t.eq(state.ui_owner, "dialog")
        t.eq(#sent, 1)
        stub.press("y")
        t.eq(sent[2], { type = "cancel", id = "a" })
        close_screen()
    end)
end)

t.test("P pauses a running job and resumes a paused one", function()
    local jobs = list()
    with_shared(jobs, function(sent)
        open_screen()
        stub.press("P")
        t.eq(sent, { { type = "pause", id = "a" } })
        close_screen()
    end)
    jobs[1].state = "paused"
    with_shared(jobs, function(sent)
        open_screen()
        stub.press("P")
        t.eq(sent, { { type = "resume", id = "a" } })
        close_screen()
    end)
end)

t.test("retry asks the daemon, dismissing cancels", function()
    with_shared(list(), function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("DOWN")
        stub.press("DOWN")
        stub.press("r")
        t.eq(sent, { { type = "retry", id = "e" } })
        stub.press("l")
        t.eq(state.ui_owner, "log")
        stub.press("ESC")
        stub.press("d")
        t.eq(sent[2], { type = "cancel", id = "e" })
        close_screen()
    end)
end)

t.test("retrying a failure from lost headers submits it again from here and cancels the old one", function()
    with_shared(list(), function(sent)
        local job_async, queue_job = build.job_async, render.queue_job
        build.job_async            = function(settings, done) done({ settings = settings, runtime = {} }) end
        render.queue_job           = function(job) sent[#sent + 1] = { type = "submit", name = job.settings.final_name } end
        open_screen()
        for _ = 1, 4 do stub.press("DOWN") end
        stub.press("r")
        build.job_async, render.queue_job = job_async, queue_job
        t.eq(sent, { { type = "submit", name = "hdr.mkv" }, { type = "cancel", id = "f" } })
        close_screen()
    end)
end)

local function editable(sent_fn)
    local source = stub.tmp .. "/b.mkv"
    local f      = assert(io.open(source, "w"))
    f:write("x")
    f:close()
    local jobs = list()
    jobs[2].settings.input_file  = source
    jobs[2].settings.output_file = stub.tmp .. "/b-out.mkv"
    jobs[2].settings.tracks      = ""
    jobs[2].settings.quality     = 20
    state.restore({})
    stub.props.path            = source
    stub.props["playlist-pos"] = 0
    with_shared(jobs, sent_fn)
    os.remove(source)
end

t.test("editing holds the job, Esc releases it", function()
    local queue_edit = require 'src.queue_edit'
    editable(function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("e")
        t.eq(state.ui_owner, "menu")
        t.eq(sent, { { type = "hold", id = "b" }, attached = 0 })
        t.eq(state.opts.quality, 20)
        queue_edit.cancel()
        t.eq(sent[2], { type = "unhold", id = "b" })
        t.eq(state.ui_owner, "queue")
        close_screen()
    end)
end)

t.test("saving an edit replaces the job keeping its id and owner, then releases it", function()
    local queue_edit = require 'src.queue_edit'
    editable(function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("e")
        local copy   = build.copy_settings(require('src.daemon_jobs').pending()[2].settings)
        copy.quality = 25
        local args   = { "ffmpeg", "-i", copy.input_file, copy.output_file }
        queue_edit.place({ settings = copy, runtime = { args = args, output_arg_index = 4, temp_file = copy.output_file .. ".tmp" } })
        t.eq(#sent, 3)
        t.eq(sent[2].type, "replace")
        t.eq(sent[2].id, "b")
        t.eq(sent[2].owner, 7)
        t.eq(sent[2].settings.quality, 25)
        t.eq(sent[2].args[4], "{output}")
        t.eq(sent[3], { type = "unhold", id = "b" })
        close_screen()
    end)
end)

t.test("a path change replaces the job after the same checks", function()
    local job_async = build.job_async
    editable(function(sent)
        local target = stub.root .. "/moved.mkv"
        build.job_async = function(settings, done)
            done({ settings = settings, runtime = { args = { "ffmpeg", "-i", settings.input_file, settings.output_file }, output_arg_index = 4, temp_file = settings.output_file .. ".tmp", losses = { losses = {}, supported = {} } } })
        end
        open_screen()
        stub.press("DOWN")
        stub.press("p")
        stub.press("ctrl+u")
        for ch in target:gmatch(".") do stub.press(ch) end
        stub.press("ENTER")
        build.job_async = job_async
        t.eq(#sent, 1)
        t.eq(sent[1].type, "replace")
        t.eq(sent[1].id, "b")
        t.eq(sent[1].settings.output_file, target)
        t.eq(sent[1].settings.final_name, "moved.mkv")
        close_screen()
    end)
    build.job_async = job_async
end)

local function change_running_path(target, fn)
    with_shared(list(), function(sent)
        local shown = {}
        local show  = notify.show
        notify.show = function(msg) shown[#shown + 1] = msg end
        open_screen()
        stub.press("p")
        stub.press("ctrl+u")
        for ch in target:gmatch(".") do stub.press(ch) end
        stub.press("ENTER")
        notify.show = show
        fn(sent, shown)
        close_screen()
    end)
end

t.test("a running job gets a new path in place and keeps rendering", function()
    local target = stub.root .. "/moved.mkv"
    change_running_path(target, function(sent)
        t.eq(#sent, 1)
        t.eq(sent[1].type, "settings")
        t.eq(sent[1].writes, require('src.paths').key(target))
        t.eq(sent[1].id, "a")
        t.eq(sent[1].settings.output_file, target)
        t.eq(sent[1].settings.final_name, "moved.mkv")
        t.eq(sent[1].settings.mark_in, 1)
    end)
end)

t.test("a running job can't change its container", function()
    change_running_path(stub.root .. "/moved.mp4", function(sent, shown)
        t.eq(#sent, 0)
        t.eq(shown[#shown], require('src.lang').t("queue_active_container"))
    end)
end)

t.test("saving a light edit of a running job keeps it rendering", function()
    with_shared(list(), function(sent)
        local qd  = require 'src.queue_daemon'
        local old = qd.job_of(qd.rows()[1])
        local new = { settings = build.copy_settings(old.settings), runtime = {} }
        new.settings.trash_source = true
        qd.replace(old, new, true)
        t.eq({ sent[1].type, sent[2].type }, { "settings", "unhold" })
        t.eq(sent[1].settings.trash_source, true)
        t.eq({ sent[1].finish.trash_sources, sent[1].finish.output, sent[1].finish.duration }, { true, "/out/a.mkv", 4 })
    end)
end)

t.test("rows say which device renders, sends or cuts a job and which one a waiting job is pinned to", function()
    local read = daemon.read
    local jobs = {
        entry("a", "a.mkv", "uploading", { running_on = "nas" }),
        entry("b", "b.mkv", "cutting", { running_on = "phone" }),
        entry("c", "c.mkv", "rendering", { running_on = "local" }),
        entry("p", "p.mkv", "waiting", { device = "nas" })
    }
    with_shared(jobs, function(sent)
        local lang  = require 'src.lang'
        daemon.read = function(name)
            if name == "queue.json" then return { jobs = jobs } end
            return { state = "uploading", bytes = 30, total = 60 }
        end
        local rows = require('src.queue_daemon').rows()
        t.eq(rows[1].progress, "nas: " .. lang.t("queue_sending", { percent = 50 }))
        t.eq(rows[2].progress, "phone: " .. lang.t("queue_cutting"))
        t.eq(rows[3].progress, lang.t("queue_progress", { percent = 0 }))
        t.eq(rows[4].device, "nas")
        open_screen()
        stub.press("P")
        t.eq(#sent, 0)
        close_screen()
    end)
    daemon.read = read
end)

t.test("the queue editor has a Device row that pins the job, only with other devices", function()
    local queue_edit = require 'src.queue_edit'
    local live       = require 'src.daemon_devices'
    local lang       = require 'src.lang'
    local actions    = require 'src.actions'
    local list_fn    = live.list
    local names      = { { name = "local", addresses = {}, on = true } }
    live.list        = function() return names end
    editable(function(sent)
        open_screen()
        stub.press("DOWN")
        stub.press("e")
        t.eq(actions.can_pick_device(), false)
        t.eq(stub.text():find(lang.t("menu_device"), 1, true), nil)
        queue_edit.cancel()
        names[2] = { name = "nas", addresses = { "nas" }, on = true }
        stub.press("e")
        t.ok(stub.text():find(lang.t("menu_device"), 1, true), "the row shows")
        t.eq(actions.get_device_display(), lang.t("value_any"))
        stub.press("D")
        stub.press("DOWN")
        stub.press("DOWN")
        stub.press("ENTER")
        t.eq(state.ui_owner, "menu")
        t.eq(actions.get_device_display(), "nas")
        local copy  = build.copy_settings(require('src.daemon_jobs').pending()[2].settings)
        copy.device = queue_edit.device
        local args  = { "ffmpeg", "-i", copy.input_file, copy.output_file }
        queue_edit.place({ settings = copy, runtime = { args = args, output_arg_index = 4, temp_file = copy.output_file .. ".tmp" } })
        t.eq(sent[#sent - 1].type, "replace")
        t.eq(sent[#sent - 1].device, "nas")
        t.eq(queue_edit.device, nil)
        close_screen()
    end)
    live.list = list_fn
end)

t.test("cancelling the last job of a downloaded input deletes the download", function()
    local jobs_mod = require 'src.daemon_jobs'
    local file     = stub.tmp .. "/downloaded.mkv"
    local f        = assert(io.open(file, "w"))
    f:write("x")
    f:close()
    local function there()
        local h = io.open(file, "r")
        if h then h:close() end
        return h ~= nil
    end
    local a, b = entry("dl1", "a.mkv", "waiting"), entry("dl2", "b.mkv", "waiting")
    for _, e in ipairs({ a, b }) do e.settings.input_file, e.settings.download = file, "https://x/v" end
    local jobs  = { a, b }
    local hooks = { finish = function() end, failed = function() end }
    with_shared(jobs, function(sent)
        render.cancel_daemon(a)
        t.eq(sent[#sent], { type = "cancel", id = "dl1" })
        t.eq(jobs_mod.tick(hooks), true, "watches until the daemon drops it")
        t.eq(there(), true)
        table.remove(jobs, 1)
        jobs_mod.tick(hooks)
        t.eq(there(), true, "the other job still reads it")
        render.cancel_daemon(b)
        jobs_mod.tick(hooks)
        t.eq(there(), true, "not before the daemon stopped it")
        table.remove(jobs, 1)
        t.eq(jobs_mod.tick(hooks), false)
        t.eq(there(), false)
    end)
end)

local clip = "/v/clip.mkv"

local function overwrites(id, st, extra)
    local e = entry(id, "clip.mkv", st, extra)
    e.settings.output_file = clip
    return e
end

local function shown_by(fn)
    local shown = {}
    local show  = notify.show
    notify.show = function(msg) shown[#shown + 1] = msg end
    local ok, err = pcall(fn)
    notify.show = show
    assert(ok, err)
    return shown
end

t.test("a source a daemon job overwrites is refused until the job is finished here or failed", function()
    local warning = require('src.lang').t("render_source_overwritten", { name = "clip.mkv" })
    for _, st in ipairs({ "waiting", "cutting", "uploading", "rendering", "paused", "downloading", "done" }) do
        with_shared({ overwrites("ow1", st) }, function()
            t.eq(shown_by(function() t.eq(render.overwritten(clip), true, st) end), { warning })
            t.eq(render.overwritten("/v/other.mkv"), false)
            t.eq(shown_by(function() render.start({ input_file = clip, output_file = "/out/2.mkv", mark_in = 0, mark_out = 1 }, {}) end), { warning })
        end)
    end
    with_shared({ overwrites("ow1", "failed") }, function() t.eq(render.overwritten(clip), false) end)
    with_shared({ overwrites("ow2", "done", { claimed = daemon.client }) }, function()
        local ack
        require('src.daemon_jobs').tick({ finish = function(_, fn) ack = fn end })
        t.ok(queue.overwriter(clip), "still finishing")
        ack()
        t.eq(queue.overwriter(clip), nil)
    end)
end)

t.test("editing a daemon job minds only the jobs that overwrite its source before it", function()
    local qd = require 'src.queue_daemon'
    local function own_of(e) return qd.job_of({ entry = e }) end
    local a, b = entry("a", "clip.mkv", "waiting"), overwrites("b", "waiting")
    with_shared({ a, b }, function()
        t.eq(queue.overwriter(clip, own_of(a)), nil, "b comes later")
        t.eq(queue.overwriter(clip, own_of(b)), nil, "not itself")
        t.eq(queue.overwriter(clip), b)
    end)
    with_shared({ b, a }, function() t.eq(queue.overwriter(clip, own_of(a)), b) end)
    b.state = "rendering"
    with_shared({ a, b }, function() t.eq(queue.overwriter(clip, own_of(a)), b, "b got ahead") end)
    b.state, a.state = "waiting", "failed"
    with_shared({ a, b }, function() t.eq(queue.overwriter(clip, own_of(a)), b, "a failed job goes to the end") end)
    with_shared({ a, b }, function(sent)
        t.eq(#shown_by(function() qd.retry({ entry = a }) end), 1)
        t.eq(#sent, 0)
    end)
end)

t.test("editing a local job minds only the local jobs before it", function()
    local first = { settings = { input_file = clip, output_file = "/out/1.mkv" }, runtime = {} }
    local last  = { settings = { input_file = "/v/x.mkv", output_file = clip }, runtime = {} }
    with_shared({}, function()
        queue.jobs = { first, last }
        t.eq(queue.overwriter(clip, first), nil)
        t.eq(queue.overwriter(clip), last)
        queue.jobs = { last, first }
        t.eq(queue.overwriter(clip, first), last)
    end)
end)

t.test("a daemon job's new path can't be a source later jobs still cut", function()
    local qd = require 'src.queue_daemon'
    local function own_of(e) return qd.job_of({ entry = e }) end
    local a, b = entry("a", "a.mkv", "waiting"), entry("b", "clip.mkv", "waiting")
    with_shared({ a, b }, function()
        t.eq(queue.read_later(own_of(a), clip), true)
        t.eq(queue.read_later(own_of(b), "/v/a.mkv"), false, "a is cut before b")
        t.eq(queue.read_later(own_of(b), clip), false, "its own source")
        b.state = "rendering"
        t.eq(queue.read_later(own_of(b), "/v/a.mkv"), true, "b got ahead")
        b.state = "done"
        t.eq(queue.read_later(own_of(a), clip), false)
        b.state = "failed"
        t.eq(queue.read_later(own_of(a), clip), false)
        b.state = "waiting"
        local own  = { settings = { input_file = "/v/l.mkv", output_file = "/out/l.mkv" }, runtime = {} }
        queue.jobs = { own }
        t.eq(queue.read_later(own, clip), true, "a local job runs next to the daemon's")
        t.eq(queue.read_later(own_of(b), "/v/l.mkv"), true)
    end)
end)

t.test("a render that couldn't be moved says where to, a new path only moves it, other edits render again", function()
    local paths = require 'src.paths'
    local qd    = require 'src.queue_daemon'
    with_shared({ entry("m", "m.mkv", "failed", { error = "move" }) }, function(sent)
        local _, failed = qd.rows()
        t.ok(failed[1].rec.error:find("/out/m.mkv", 1, true))
        local old = qd.job_of(failed[1])
        local new = { settings = build.copy_settings(old.settings), runtime = {} }
        new.settings.output_file = "/elsewhere/m.mkv"
        qd.replace(old, new)
        t.eq({ sent[1].type, sent[1].writes, sent[1].finish.output }, { "settings", paths.key("/elsewhere/m.mkv"), "/elsewhere/m.mkv" })
        t.eq({ sent[2].type, sent[2].id, #sent }, { "retry", "m", 2 })

        local queue_job  = render.queue_job
        local queued     = nil
        render.queue_job = function(job) queued = job end
        new.settings.mark_in = 3
        qd.replace(old, new)
        render.queue_job = queue_job
        t.eq(queued, new)
        t.eq(sent[3].type, "cancel")
    end)
end)
