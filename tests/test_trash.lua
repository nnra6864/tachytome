local t        = ...
local stub     = t.stub
local mp       = require 'mp'
local trash    = require 'src.trash'
local queue    = require 'src.queue'
local platform = require 'src.platform'
local daemon   = require 'src.daemon'

local dir = stub.tmp .. "/trash"
os.execute("mkdir -p '" .. dir .. "'")

local function touch(name)
    local path = dir .. "/" .. name
    local f    = assert(io.open(path, "w"))
    f:write("x")
    f:close()
    return path
end

local function job(input)
    return { settings = { input_file = input, output_file = dir .. "/out.mkv" }, runtime = {} }
end

local function capture(status)
    local calls     = {}
    stub.subprocess = function(args)
        if args[1] == "gio" or args[1] == "trash" or args[1] == "powershell" or args[1] == "osascript" then
            calls[#calls + 1] = args
            return { status = status or 0, stdout = "", stderr = "" }
        end
    end
    return calls
end

local function reset()
    stub.subprocess = nil
    stub.props      = {}
    queue.jobs      = {}
    queue.failed    = {}
    queue.active    = nil
end

t.test("trashing a file sends only that path to the trash tool", function()
    local path  = touch("a.mp4")
    local other = touch("b.mp4")
    local calls = capture()
    local done  = nil
    trash.now(path, "gio trash", "trash_now", function(ok) done = ok end)
    t.eq(calls, { { "gio", "trash", path } })
    t.eq(done, true)
    trash.now(other, "trash", nil)
    t.eq(calls[2], { "trash", other })
    reset()
end)

t.test("a trash tool that fails reports false", function()
    local path = touch("fail.mp4")
    capture(1)
    local done = nil
    trash.now(path, "gio trash", "trash_now", function(ok) done = ok end)
    t.eq(done, false)
    reset()
end)

t.test("nothing is trashed without a path or a trash tool", function()
    local calls = capture()
    local count = 0
    trash.request(nil, "gio trash", "trash_now", function() count = count + 1 end)
    trash.request(touch("c.mp4"), nil, "trash_now", function() count = count + 1 end)
    t.eq(calls, {})
    t.eq(count, 2)
    t.eq(trash.pending(dir .. "/c.mp4"), false)
    reset()
end)

t.test("a URL is never sent to the trash tool", function()
    local calls = capture()
    local url   = "https://example.com/video.mp4"
    local done  = 0
    trash.request(url, "gio trash", "after_render", function() done = done + 1 end)
    t.eq(calls, {})
    t.eq(done, 1)
    t.eq(trash.pending(url), false)
    queue.jobs = { job(url) }
    trash.request(url, "gio trash", "after_render")
    queue.jobs = {}
    trash.settle(url)
    t.eq(calls, {})
    reset()
end)

t.test("a file is not trashed while the queue still reads it", function()
    local path  = touch("queued.mp4")
    local calls = capture()
    queue.jobs  = { job(path) }
    trash.request(path, "gio trash", "after_render")
    t.eq(calls, {})
    t.eq(trash.pending(path), true)
    trash.settle(path)
    t.eq(calls, {})
    queue.jobs = {}
    trash.settle(path)
    t.eq(calls, { { "gio", "trash", path } })
    t.eq(trash.pending(path), false)
    reset()
end)

t.test("users counts the active render, queued jobs and failed renders", function()
    local path   = dir .. "/used.mp4"
    queue.active = job(path)
    queue.jobs   = { job(path), job(dir .. "/other.mp4") }
    queue.failed = { job(path) }
    t.eq(trash.users(path), 3)
    t.eq(trash.in_use(dir .. "/other.mp4"), true)
    t.eq(trash.in_use(dir .. "/free.mp4"), false)
    reset()
end)

t.test("a file the queue still reads stays put when a failed render keeps it", function()
    local path   = touch("failed.mp4")
    local calls  = capture()
    queue.failed = { job(path) }
    trash.request(path, "gio trash", "after_render")
    trash.settle(path)
    t.eq(calls, {})
    queue.failed = {}
    trash.settle(path)
    t.eq(calls, { { "gio", "trash", path } })
    reset()
end)

t.test("settling one file never trashes another waiting file", function()
    local a     = touch("wait_a.mp4")
    local b     = touch("wait_b.mp4")
    local calls = capture()
    queue.jobs  = { job(a), job(b) }
    trash.request(a, "gio trash", "after_render")
    trash.request(b, "gio trash", "after_render")
    queue.jobs = { job(b) }
    trash.settle(a)
    t.eq(calls, { { "gio", "trash", a } })
    queue.jobs = {}
    trash.settle(a)
    t.eq(#calls, 1)
    trash.settle(b)
    t.eq(calls[2], { "gio", "trash", b })
    reset()
end)

t.test("a cancelled request is never trashed", function()
    local path  = touch("cancel.mp4")
    local calls = capture()
    queue.jobs  = { job(path) }
    trash.request(path, "gio trash", "after_render")
    trash.cancel(path)
    queue.jobs = {}
    trash.settle(path)
    t.eq(calls, {})
    t.eq(trash.pending(path), false)
    reset()
end)

t.test("a request for a file that's gone does nothing", function()
    local path  = touch("gone.mp4")
    local calls = capture()
    queue.jobs  = { job(path) }
    trash.request(path, "gio trash", "after_render")
    os.remove(path)
    queue.jobs = {}
    trash.settle(path)
    t.eq(calls, {})
    t.eq(trash.pending(path), false)
    reset()
end)

t.test("trash now stays trash now when a render asks again, take hands it over once", function()
    local path = touch("take.mp4")
    capture()
    queue.jobs = { job(path) }
    trash.request(path, "gio trash", "trash_now")
    trash.request(path, "gio trash", "after_render")
    t.eq(trash.take(path), "trash_now")
    t.eq(trash.take(path), nil)
    reset()
end)

t.test("trashing removes the file's other playlist entries and waits for the current one to unload", function()
    local path    = touch("playing.mp4")
    local calls   = capture()
    local removed = {}
    local ended   = nil

    local commandv, register = mp.commandv, mp.register_event
    mp.commandv              = function(...) removed[#removed + 1] = { ... } end
    mp.register_event        = function(name, fn) if name == "end-file" then ended = fn end end
    stub.props               = {
        path                    = path,
        ["playlist-pos"]        = 1,
        ["playlist-count"]      = 4,
        ["playlist/0/filename"] = path,
        ["playlist/1/filename"] = path,
        ["playlist/2/filename"] = dir .. "/other.mp4",
        ["playlist/3/filename"] = path
    }
    trash.now(path, "gio trash", "trash_now")
    t.eq(removed, { { "playlist-remove", "3" }, { "playlist-remove", "0" }, { "playlist-remove", "current" } })
    t.eq(calls, {})
    ended()
    t.eq(calls, { { "gio", "trash", path } })
    mp.commandv, mp.register_event = commandv, register
    reset()
end)

t.test("trash commands pass the path as one argument on every platform", function()
    local get   = platform.get_platform
    local calls = capture()
    local path  = "/v/it's \"odd\" $(rm -rf ~).mp4"
    platform.get_platform = function() return "macos" end
    platform.trash_file(path, nil)
    t.eq(calls[1][#calls[1]], path)
    t.ok(not calls[1][5]:find(path, 1, true), "the path stays out of the AppleScript")
    platform.get_platform = function() return "windows" end
    platform.trash_file("C:\\v\\it's.mp4", nil)
    t.ok(calls[2][4]:find("DeleteFile('C:\\v\\it''s.mp4'", 1, true), "quotes are doubled for PowerShell")
    platform.get_platform = function() return "linux" end
    local done = nil
    platform.trash_file(path, nil, function(ok) done = ok end)
    t.eq(done, false)
    t.eq(#calls, 2)
    platform.get_platform = get
    reset()
end)

t.test("a finished render leaves the playing file until playback moves to another file", function()
    local path  = touch("watching.mp4")
    local calls = capture()
    local done  = nil
    stub.props  = { path = path }
    trash.request(path, "gio trash", "after_render", function() done = true end)
    t.eq(done, true)
    t.eq(calls, {})
    t.eq(trash.pending(path), true)
    t.ok(stub.text():find("Goes to the trash when you leave it", 1, true), "the OSD says it's marked")
    stub.emit("start-file")
    t.eq(calls, {})
    stub.props = { path = dir .. "/next.mp4" }
    stub.emit("start-file")
    t.eq(calls, { { "gio", "trash", path } })
    t.eq(trash.pending(path), false)
    t.ok(not stub.text():find("Goes to the trash", 1, true), "the OSD line is gone")
    reset()
end)

t.test("trash now and a new render of the playing file still win over leaving it", function()
    local path  = touch("recut.mp4")
    local calls = capture()
    stub.props  = { path = path }
    trash.request(path, "gio trash", "after_render")
    queue.jobs = { job(path) }
    stub.props = { path = dir .. "/next.mp4" }
    stub.emit("start-file")
    t.eq(calls, {})
    t.eq(trash.pending(path), true)
    queue.jobs = {}
    trash.settle(path)
    t.eq(calls, { { "gio", "trash", path } })
    reset()
end)

t.test("quitting mpv trashes the file it was waiting to leave", function()
    local path  = touch("quit.mp4")
    local calls = capture()
    stub.props  = { path = path }
    trash.request(path, "gio trash", "after_render")
    stub.emit("shutdown")
    t.eq(calls, { { "gio", "trash", path } })
    reset()
end)

local state_dir  = platform.get_state_dir()
local file_lines = require 'src.file_lines'
local utils      = require 'mp.utils'

t.test("a file waiting to be left is saved until it's trashed", function()
    local path  = touch("saved.mp4")
    local saved = state_dir .. "/trash-" .. utils.getpid() .. ".json"
    capture()
    stub.props = { path = path }
    trash.request(path, "gio trash", "after_render")
    local data = file_lines.read_json(saved)
    t.eq(data.items, { { path = path, trash_path = "gio trash", how = "after_render", size = 1, mtime = 0 } })
    stub.props = { path = dir .. "/next.mp4" }
    stub.emit("start-file")
    t.eq(io.open(saved), nil)
    reset()
end)

t.test("a crashed mpv's saved files are offered once its pid is gone, then trashed", function()
    local path   = touch("crashed.mp4")
    local saved  = state_dir .. "/trash-999999.json"
    local calls  = capture()
    file_lines.write_json(saved, { owner_pid = 999999, items = { { path = path, how = "after_render" }, { path = dir .. "/missing.mp4" }, { path = "https://x.com/v.mp4" } } })
    local found = trash.orphans()
    t.eq(#found, 1)
    t.eq(found[1].items, { { path = path, how = "after_render" } })
    trash.adopt(found[1], "gio trash")
    t.eq(calls, { { "gio", "trash", path } })
    t.eq(io.open(saved), nil)
    reset()
end)

local function with_daemon_jobs(entries, fn)
    local read  = daemon.read
    daemon.read = function(name) return name == "queue.json" and { jobs = entries } or nil end
    local ok, err = pcall(fn)
    daemon.read = read
    reset()
    assert(ok, err)
end

local function entry(id, path, st)
    return { id = id, owner = 1, state = st, settings = { input_file = path, output_file = dir .. "/" .. id .. ".mkv" } }
end

t.test("a source the daemon still has to render is never trashed", function()
    local path = touch("daemon.mp4")
    local jobs = { entry("a", path, "done"), entry("b", path, "waiting"), entry("c", path, "failed"), entry("d", dir .. "/other.mp4", "waiting") }
    with_daemon_jobs(jobs, function()
        local calls = capture()
        t.eq(trash.users(path), 2)
        trash.request(path, "gio trash", "after_render")
        t.eq(calls, {})
        t.eq(trash.pending(path), true)
        jobs[2].state, jobs[3].state = "done", "done"
        trash.request(path, "gio trash", "after_render")
        t.eq(calls, { { "gio", "trash", path } })
    end)
end)

t.test("closing mpv leaves a played source the daemon still needs", function()
    local path     = touch("closing.mp4")
    local register = mp.register_event
    local closing  = nil
    mp.register_event = function(name, fn) if name == "shutdown" then closing = fn end end
    package.loaded["src.trash"] = nil
    local fresh    = require 'src.trash'
    package.loaded["src.trash"] = trash
    mp.register_event = register
    local sync     = platform.trash_file_sync
    local sent     = {}
    platform.trash_file_sync = function(p) sent[#sent + 1] = p return true end
    local jobs = { entry("b", path, "rendering") }
    with_daemon_jobs(jobs, function()
        stub.props = { path = path }
        fresh.now(path, "gio trash", "after_render")
        closing()
        t.eq(sent, {})
        jobs[1].state = "done"
        closing()
        t.eq(sent, { path })
    end)
    platform.trash_file_sync = sync
end)

local function restarted(fn)
    local register, periodic = mp.register_event, mp.add_periodic_timer
    local ticks              = {}
    mp.register_event        = function() end
    mp.add_periodic_timer    = function(_, cb)
        ticks[#ticks + 1] = cb
        return { kill = function() ticks = {} end }
    end
    package.loaded["src.trash"] = nil
    local fresh                 = require 'src.trash'
    package.loaded["src.trash"] = trash
    local ok, err               = pcall(fn, fresh, function() for _, cb in ipairs(ticks) do cb() end end)
    mp.register_event, mp.add_periodic_timer = register, periodic
    assert(ok, err)
end

local own_file = state_dir .. "/trash-" .. utils.getpid() .. ".json"

local function saved_items(path)
    return (file_lines.read_json(path or own_file) or {}).items
end

local function leftover(pid, path, extra)
    local saved = state_dir .. "/trash-" .. pid .. ".json"
    local it    = { path = path, trash_path = "gio trash", how = "after_render", size = 1, mtime = 0 }
    for k, v in pairs(extra or {}) do it[k] = v end
    file_lines.write_json(saved, { owner_pid = pid, items = { it } })
    return saved
end

t.test("a source waiting for its other renders is saved until it's trashed or the request is cancelled", function()
    local path  = touch("shared.mp4")
    local calls = capture()
    queue.jobs  = { job(path) }
    trash.request(path, "gio trash", "after_render")
    t.eq(saved_items(), { { path = path, trash_path = "gio trash", how = "after_render", size = 1, mtime = 0 } })
    trash.cancel(path)
    t.eq(io.open(own_file), nil)
    trash.request(path, "gio trash", "after_render")
    queue.jobs = {}
    trash.settle(path)
    t.eq(calls, { { "gio", "trash", path } })
    t.eq(io.open(own_file), nil)
    reset()
end)

t.test("a source a closed mpv was waiting to trash is offered once no render needs it", function()
    local path  = touch("left.mp4")
    local saved = leftover(999998, path)
    local calls = capture()
    local jobs  = { entry("a", path, "waiting") }
    with_daemon_jobs(jobs, function()
        t.eq(trash.orphans(), {})
        t.eq(#saved_items(saved), 1)
        jobs[1] = nil
        local found = trash.orphans()
        t.eq(#found, 1)
        t.eq(calls, {})
        trash.adopt(found[1], "gio trash")
        t.eq(calls, { { "gio", "trash", path } })
        t.eq(io.open(saved), nil)
    end)
end)

t.test("a source another mpv's saved queue still cuts isn't offered or trashed", function()
    local path  = touch("ignored.mp4")
    local saved = leftover(999998, path)
    local other = state_dir .. "/queue-999997.json"
    local calls = capture()
    file_lines.write_json(other, { owner_pid = 999997, items = { { status = "queued", settings = { input_file = path, output_file = "/out/x.mkv" } } } })
    t.eq(trash.orphans(), {})
    trash.request(path, "gio trash", "after_render")
    t.eq(calls, {})
    os.remove(other)
    t.eq(#trash.orphans(), 1)
    trash.settle(path)
    t.eq(calls, { { "gio", "trash", path } })
    os.remove(saved)
    reset()
end)

t.test("a file put in the source's place is never trashed", function()
    local path  = touch("replaced.mp4")
    local saved = leftover(999998, path)
    local calls = capture()
    queue.jobs  = { job(path) }
    trash.request(path, "gio trash", "after_render")
    local f = assert(io.open(path, "w"))
    f:write("a new render")
    f:close()
    queue.jobs = {}
    local found = { path = saved, items = saved_items(saved) }
    t.eq(trash.orphans(), {})
    t.eq(io.open(saved), nil)
    trash.adopt(found, "gio trash")
    trash.settle(path)
    t.eq(calls, {})
    t.eq(trash.pending(path), false)
    reset()
end)

t.test("adopting saves the request before the old file is gone", function()
    local path   = touch("adopted.mp4")
    local saved  = leftover(999998, path)
    local remove = os.remove
    local before = nil
    local found  = trash.orphans()
    queue.jobs   = { job(path) }
    os.remove    = function(p)
        if p == saved then before = saved_items() end
        return remove(p)
    end
    trash.adopt(found[1], "gio trash")
    os.remove = remove
    t.eq(before and before[1].path, path)
    t.eq(io.open(saved), nil)
    trash.cancel(path)
    reset()
end)

t.test("a broken trash file is kept as .bad once, one that can't be read is left alone", function()
    local broken = state_dir .. "/trash-999998.json"
    local locked = state_dir .. "/trash-999997.json"
    file_lines.write_text(broken, "{not json")
    os.execute("mkdir -p '" .. locked .. "'")
    t.eq(trash.orphans(), {})
    t.eq(io.open(broken), nil)
    t.eq(file_lines.read_text(broken .. ".bad"), "{not json")
    t.ok(utils.file_info(locked), "left alone")
    t.eq(utils.file_info(locked .. ".bad"), nil)
    t.eq(trash.orphans(), {})
    os.remove(broken .. ".bad")
    os.remove(locked)
end)

t.test("a source on a drive that's gone is kept for later, a deleted one is forgotten", function()
    local away = leftover(999998, dir .. "/unmounted/a.mp4")
    local gone = leftover(999997, dir .. "/deleted.mp4")
    t.eq(trash.orphans(), {})
    t.eq(#(saved_items(away) or {}), 1)
    t.eq(io.open(gone), nil)
    os.remove(away)
end)

t.test("requests left by an mpv that had this pid are offered and never overwritten", function()
    local path = touch("samepid.mp4")
    leftover(utils.getpid(), path)
    restarted(function(fresh)
        local other = touch("samepid2.mp4")
        queue.jobs  = { job(other) }
        fresh.request(other, "gio trash", "after_render")
        local found = fresh.orphans()
        t.eq(#found, 1)
        t.eq(found[1].items[1].path, path)
        t.eq(saved_items()[1].path, other)
        os.remove(found[1].path)
        fresh.cancel(other)
    end)
    reset()
end)

t.test("a waiting source is trashed once the last job needing it is gone, whoever finished it", function()
    local path = touch("waited.mp4")
    local over = entry("b", dir .. "/y.mp4", "done")
    local jobs = { entry("a", path, "waiting") }
    restarted(function(fresh, tick)
        with_daemon_jobs(jobs, function()
            local calls = capture()
            fresh.request(path, "gio trash", "after_render")
            tick()
            t.eq(calls, {})
            over.settings.output_file = path
            jobs[1]                   = over
            tick()
            t.eq(calls, {}, "a finished render is about to replace it")
            jobs[1] = nil
            tick()
            t.eq(calls, { { "gio", "trash", path } })
            tick()
            t.eq(#calls, 1)
        end)
    end)
end)

t.test("nothing is trashed while the daemon's queue can't be read", function()
    local path   = touch("unsure.mp4")
    local calls  = capture()
    local read   = daemon.read
    local answer = { nil, "broken" }
    daemon.read  = function() return answer[1], answer[2] end
    local ok, err = pcall(function()
        trash.request(path, "gio trash", "after_render")
        t.eq(calls, {})
        t.eq(trash.pending(path), true)
        t.eq(#saved_items(), 1)
        answer = { nil, "missing" }
        trash.settle(path)
        t.eq(calls, { { "gio", "trash", path } })
    end)
    daemon.read = read
    reset()
    assert(ok, err)
end)

local function read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function write_file(path, text)
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

local function daemon_hooks()
    local render   = require 'src.render'
    local jobs     = require 'src.daemon_jobs'
    local running  = daemon.running
    local attach   = daemon.attach
    local watch    = jobs.watch
    local hooks    = nil
    daemon.running = function() return true end
    daemon.attach  = function() end
    jobs.watch     = function(h) hooks = h end
    render.resume_daemon()
    daemon.running, daemon.attach, jobs.watch = running, attach, watch
    return hooks
end

local function finish_twice(settings, between)
    local stats = require 'src.stats'
    local e     = { id = "tw", owner = 1, state = "done", claimed = require 'src.daemon'.client, temp = dir .. "/.tachytome_tmp_tw.mkv", settings = settings }
    local out    = { acks = 0, renders = 0, calls = {} }
    local calls  = out.calls
    local hooks  = daemon_hooks()
    local record = stats.record_render
    stats.record_render = function() out.renders = out.renders + 1 end
    write_file(e.temp, "render")
    settings.final_name = "tw.mkv"
    with_daemon_jobs({ e }, function()
        stub.subprocess = function(args)
            calls[#calls + 1] = args
            os.remove(args[#args])
            return { status = 0, stdout = "", stderr = "" }
        end
        hooks.finish(e, function() out.acks = out.acks + 1 end)
        out.first = #calls
        if between then between() end
        hooks.finish(e, function() out.acks = out.acks + 1 end)
    end)
    stats.record_render = record
    return out
end

t.test("finishing a daemon job again only acks it", function()
    local path = write_file(dir .. "/tw.mkv", "source")
    local out  = finish_twice({ input_file = path, output_file = path, trash_path = "gio trash", trash_source = true })
    t.eq(out.first, 1)
    t.eq(#out.calls, 1)
    t.eq(out.acks, 2)
    t.eq(out.renders, 1)
    t.eq(read_file(path), "render")

    local source = dir .. "/tw-source.mkv"
    write_file(source, "source")
    out = finish_twice({ input_file = source, output_file = path, trash_path = "gio trash", trash_source = true }, function() write_file(source, "put back") end)
    t.eq(out.first, 2)
    t.eq(#out.calls, 2)
    t.eq(read_file(path), "render")
    t.eq(read_file(source), "put back")

    out = finish_twice({ input_file = source, output_file = path })
    t.eq(out.acks, 2)
    t.eq(read_file(path), "render", "without a trash tool nothing is deleted either")
end)

t.test("a daemon job whose render and output are both gone says so and keeps the source", function()
    local notify = require 'src.notify'
    local show   = notify.show
    local shown  = {}
    notify.show  = function(msg) shown[#shown + 1] = msg end
    local source = write_file(dir .. "/tw-kept.mkv", "source")
    local output = dir .. "/tw-lost.mkv"
    local out    = finish_twice({ input_file = source, output_file = output, trash_path = "gio trash" }, function()
        os.remove(output)
        shown = {}
    end)
    notify.show  = show
    t.eq(shown, { require('src.lang').t("render_move_failed", { path = output }) })
    t.eq(out.acks, 2)
    t.eq(#out.calls, 0)
    t.eq(read_file(source), "source")
end)

t.test("a local render whose temp file is gone leaves the file it would replace", function()
    local render = require 'src.render'
    local path   = write_file(dir .. "/local.mkv", "source")
    local calls  = {}
    stub.subprocess = function(args)
        if args[1] == "gio" then calls[#calls + 1] = args end
        return { status = 0, stdout = "", stderr = "" }
    end
    local args = { "ffmpeg", "-i", path, path }
    local j    = { settings = { input_file = path, output_file = path, final_name = "local.mkv", trash_path = "gio trash" }, runtime = { args = args, output_arg_index = 4, temp_file = dir .. "/.tachytome_tmp_none.mkv" } }
    queue.jobs = { j }
    render.process_queue()
    t.eq(queue.active, nil)
    t.eq(calls, {})
    t.eq(read_file(path), "source")
    reset()
end)

t.test("trashing the open file waits while the daemon's queue can't be read", function()
    local actions    = require 'src.actions'
    local state      = require 'src.state'
    local path       = touch("open.mp4")
    local calls      = capture()
    local read, tool = daemon.read, state.trash_path
    daemon.read      = function() return nil, "unread" end
    state.trash_path = "gio trash"
    stub.props       = { path = path }
    actions.trash_source()
    stub.press("y")
    local waiting    = trash.pending(path)
    trash.cancel(path)
    daemon.read, state.trash_path = read, tool
    reset()
    t.eq(waiting, true)
    t.eq(calls, {})
end)

local function with_daemon_trash(data, entries, fn)
    local read, send = daemon.read, daemon.send
    local sent       = {}
    daemon.read      = function(name)
        if name == "trash.json" then return data end
        return name == "queue.json" and { jobs = entries or {} } or nil
    end
    daemon.send = function(type, fields) sent[#sent + 1] = { type, fields.path } end
    local ok, err = pcall(fn, sent)
    daemon.read, daemon.send = read, send
    reset()
    assert(ok, err)
end

t.test("a file the daemon is about to trash counts as waiting, and cancelling keeps it", function()
    local path = touch("by daemon.mp4")
    with_daemon_trash({ items = { { path = path } } }, nil, function(sent)
        t.eq({ trash.pending(path), trash.pending(dir .. "/other.mp4") }, { true, false })
        trash.cancel(dir .. "/other.mp4")
        t.eq(sent, {})
        trash.cancel(dir .. "/./by daemon.mp4")
        t.eq(sent, { { "keep", path } })
    end)
end)

t.test("playing a file the daemon is about to trash says so until it's left", function()
    local path = touch("watched.mp4")
    local function shown() return select(2, stub.text():gsub("Goes to the trash when you leave it", "")) end
    trash.refresh_osd()
    local before = shown()
    with_daemon_trash({ items = { { path = path } } }, nil, function()
        stub.props = { path = path }
        trash.refresh_osd()
        t.eq(shown(), before + 1)
        stub.props = { path = dir .. "/next.mp4" }
        trash.refresh_osd()
        t.eq(shown(), before)
    end)
end)

t.test("what the daemon trashed is said once, by the mpv that rendered it, and leaves every playlist", function()
    local notify   = require 'src.notify'
    local show     = notify.show
    local command  = mp.commandv
    local said     = {}
    local removed  = {}
    notify.show    = function(msg) said[#said + 1] = msg end
    mp.commandv    = function(...) removed[#removed + 1] = { ... } end
    local data     = { trashed = { { n = 4, path = dir .. "/before.mp4", ok = true, owner = daemon.client } } }
    local lang     = require 'src.lang'
    with_daemon_trash(data, nil, function()
        stub.props = { path = "/b", ["playlist-pos"] = 1, ["playlist-count"] = 2, ["playlist/0/filename"] = dir .. "/mine.mp4", ["playlist/1/filename"] = "/b" }
        trash.follow()
        t.eq(said, {})
        data.trashed[2] = { n = 5, path = dir .. "/mine.mp4", ok = true, owner = daemon.client }
        data.trashed[3] = { n = 6, path = dir .. "/stuck.mp4", ok = false, owner = daemon.client }
        data.trashed[4] = { n = 7, path = dir .. "/theirs.mp4", ok = true, owner = daemon.client + 1 }
        trash.follow()
        trash.follow()
        t.eq(said, { lang.t("trash_done"), lang.t("trash_failed") })
        t.eq(removed, { { "playlist-remove", "0" } })
    end)
    notify.show, mp.commandv = show, command
end)

t.test("the daemon hears about every file this mpv needs: playing, its own renders, failed ones and starting ones", function()
    local jobs  = require 'src.daemon_jobs'
    local first = { settings = { input_file = "/v/starting.mp4" } }
    with_daemon_trash({}, nil, function()
        stub.props   = { path = "/v/x/../playing.mp4" }
        queue.active = { settings = { input_file = "/v/active.mp4" } }
        queue.jobs   = { { settings = { input_file = "/j/list", joined = { { path = "/v/1.mp4" }, { path = "/v/2.mp4" } } } }, { settings = { input_file = "https://x/v" } } }
        queue.failed = { { settings = { input_file = "/v/active.mp4" } }, { settings = { input_file = "/v/failed.mp4" } } }
        jobs.start(first)
        local uses = daemon.uses()
        jobs.stop(first)
        t.eq(uses, { "/v/playing.mp4", "/v/active.mp4", "/j/list", "/v/1.mp4", "/v/2.mp4", "/v/failed.mp4", "/v/starting.mp4" })
    end)
end)
