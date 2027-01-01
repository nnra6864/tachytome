local t          = ...
local stub       = t.stub
local mp         = require 'mp'
local platform   = require 'src.platform'
local process    = require 'src.process'
local queue      = require 'src.queue'
local state      = require 'src.state'
local file_lines = require 'src.file_lines'
local build      = require 'src.build'

local state_dir = platform.get_state_dir()
local dir       = stub.tmp .. "/recovery"
os.execute("mkdir -p '" .. dir .. "'")

local timeouts    = {}
local add_timeout = mp.add_timeout

local function catch()
    mp.add_timeout = function(_, fn)
        timeouts[#timeouts + 1] = fn
        return { kill = function() end, stop = function() end, resume = function() end }
    end
end

local function tick()
    local batch = timeouts
    timeouts    = {}
    for _, fn in ipairs(batch) do fn() end
end

catch()
package.loaded["src.recovery"] = nil
local recovery = require 'src.recovery'
local startup  = table.remove(timeouts)
mp.add_timeout = add_timeout

local function write(path, text)
    local f = assert(io.open(path, "w"))
    f:write(text or "x")
    f:close()
    return path
end

local function touch(name, text)
    return write(dir .. "/" .. name, text)
end

local function exists(path)
    return platform.file_exists(path)
end

local procs = {}

local function fake_processes()
    local comm, args, alive = process.process_comm, process.process_args, process.mpv_alive
    local kills             = {}
    process.process_comm    = function(pid) return procs[pid] and procs[pid].comm end
    process.process_args    = function(pid) return procs[pid] and procs[pid].args end
    process.mpv_alive       = function(pid) return pid == queue.own_pid or (procs[pid] and procs[pid].comm == "mpv") or false end
    stub.subprocess         = function(a)
        if a[1] == "kill" then
            kills[#kills + 1] = a
            return { status = 0, stdout = "", stderr = "" }
        end
    end
    return kills, function()
        while state.ui_owner do stub.press("ESC") end
        tick()
        process.process_comm, process.process_args, process.mpv_alive = comm, args, alive
        stub.subprocess                                              = nil
        mp.add_timeout                                               = add_timeout
        timeouts                                                     = {}
        procs                                                        = {}
    end
end

local function item(name, status, pid, args_have_temp)
    local temp     = touch(build.temp_prefix .. name .. ".mkv")
    local pid_file = touch(name .. ".pid", tostring(pid))
    local input    = touch(name .. ".mp4")
    procs[pid]     = { comm = "ffmpeg", args = "ffmpeg\0-i\0" .. input .. "\0" .. (args_have_temp and temp or dir .. "/elsewhere.mkv") .. "\0" }
    return {
        status   = status,
        settings = { input_file = input, output_file = dir .. "/" .. name .. ".mkv", final_name = name .. ".mkv", mark_in = 0, mark_out = 5 },
        runtime  = { temp_file = temp, pid_file = pid_file }
    }
end

local function write_queue(owner, items)
    local path = state_dir .. "/queue-" .. owner .. ".json"
    file_lines.write_json(path, { owner_pid = owner, items = items })
    return path
end

local function run_startup()
    catch()
    startup()
end

t.test("discarding a crashed queue kills only its own ffmpeg and deletes only its temp files", function()
    local kills, restore = fake_processes()
    local mine           = item("mine", "active", 501, true)
    local other          = item("other", "paused", 502, false)
    local shell          = item("shell", "active", 503, true)
    local waiting        = item("waiting", "queued", 504, true)
    procs[503].comm      = "bash"
    local path           = write_queue(111, { mine, other, shell, waiting })

    run_startup()
    t.ok(stub.text():find("mine.mkv", 1, true), "the dialog lists the queue")
    stub.press("2")
    stub.press("y")

    t.eq(kills, { { "kill", "-KILL", "501" } })
    t.eq(exists(path), false)
    for _, it in ipairs({ mine, other, shell, waiting }) do
        t.eq(exists(it.runtime.temp_file), false, it.settings.final_name .. " temp")
        t.eq(exists(it.settings.input_file), true, it.settings.final_name .. " source")
    end
    t.eq(exists(mine.runtime.pid_file), false)
    t.eq(exists(waiting.runtime.pid_file), true)
    os.remove(waiting.runtime.pid_file)
    restore()
end)

t.test("saying no to discarding goes back and keeps everything", function()
    local kills, restore = fake_processes()
    local mine           = item("undecided", "active", 511, true)
    local path           = write_queue(112, { mine })

    run_startup()
    stub.press("2")
    stub.press("n")
    t.ok(stub.text():find("undecided.mkv", 1, true), "back at the recovery dialog")
    stub.press("3")

    t.eq(kills, {})
    t.eq(exists(path), true)
    t.eq(exists(mine.runtime.temp_file), true)
    t.eq(exists(mine.runtime.pid_file), true)
    os.remove(path)
    restore()
end)

t.test("a queue owned by a running mpv is left alone", function()
    local kills, restore = fake_processes()
    local mine           = item("alive", "active", 521, true)
    procs[222]           = { comm = "mpv" }
    local path           = write_queue(222, { mine })

    run_startup()
    t.ok(not stub.text():find("alive.mkv", 1, true), "no recovery dialog")
    t.eq(kills, {})
    t.eq(exists(path), true)
    t.eq(exists(mine.runtime.temp_file), true)
    os.remove(path)
    restore()
end)

t.test("a broken queue file is kept as .bad once, finished ones are removed, other state files stay", function()
    local _, restore = fake_processes()
    local broken     = state_dir .. "/queue-113.json"
    local finished   = write_queue(114, { { status = "done", settings = { input_file = "/a", output_file = "/b" } } })
    local notes      = state_dir .. "/queue-notes.json"
    for _, p in ipairs({ broken, notes }) do
        local f = assert(io.open(p, "w"))
        f:write("{not json")
        f:close()
    end

    run_startup()
    t.eq(exists(broken), false)
    t.eq(file_lines.read_text(broken .. ".bad"), "{not json")
    t.eq(#queue.scan_files(), 0)
    os.remove(broken .. ".bad")
    t.eq(exists(finished), false)
    t.eq(exists(notes), true)
    os.remove(notes)
    restore()
end)

t.test("a queue file that can't be opened, or a running mpv's broken one, is left alone", function()
    local _, restore = fake_processes()
    local locked     = write(state_dir .. "/queue-117.json", "{}")
    local writing    = write(state_dir .. "/queue-224.json", "{not json")
    procs[224]       = { comm = "mpv" }
    os.execute("chmod 000 '" .. locked .. "'")

    run_startup()
    os.execute("chmod 600 '" .. locked .. "'")
    local kept = { exists(locked), exists(writing) }
    for _, p in ipairs({ locked, writing, locked .. ".bad", writing .. ".bad" }) do os.remove(p) end
    restore()
    t.eq(kept, { true, true })
end)

t.test("recovering a crashed queue kills its ffmpeg and queues what can still render", function()
    local kills, restore = fake_processes()
    local mine           = item("back", "active", 531, true)
    local lost           = item("lost", "queued", 532, true)
    local jobs, paused   = queue.jobs, queue.queue_paused
    os.remove(lost.settings.input_file)
    local path = write_queue(115, { mine, lost })

    run_startup()
    stub.press("1")

    t.eq(kills, { { "kill", "-KILL", "531" } })
    local left = file_lines.read_json(path)
    os.remove(path)
    t.eq(#left.items, 1, "the one without its source is asked about again")
    t.eq(left.owner_pid, 115)
    t.eq({ left.items[1].settings.final_name, left.items[1].status }, { "lost.mkv", "queued" })
    t.eq(exists(mine.runtime.temp_file), false)
    t.eq(exists(lost.runtime.temp_file), true, "it keeps its temp file until then")
    os.remove(lost.runtime.temp_file)
    t.eq(exists(mine.settings.input_file), true)
    t.eq(#queue.jobs, 1)
    t.eq(queue.jobs[1].settings.input_file, mine.settings.input_file)
    t.eq(queue.queue_paused, true)
    queue.jobs, queue.queue_paused = jobs, paused
    queue.total_jobs               = 0
    queue.save()
    os.remove(lost.runtime.pid_file)
    restore()
end)

t.test("leftover temp renders are deleted only when nobody owns them", function()
    local _, restore = fake_processes()
    local sub        = dir .. "/leftovers"
    os.execute("mkdir -p '" .. sub .. "'")
    local orphan     = write(sub .. "/" .. build.temp_prefix .. "orphan.mkv")
    local live       = write(sub .. "/" .. build.temp_prefix .. "live.mkv")
    local saved      = write(sub .. "/" .. build.temp_prefix .. "saved.mkv")
    local movie      = write(sub .. "/movie.mkv")
    local lookalike  = write(sub .. "/tachytome_tmp_x.mkv")
    local jobs       = queue.jobs
    queue.jobs       = { { settings = {}, runtime = { temp_file = live } } }
    procs[223]       = { comm = "mpv" }
    local path       = write_queue(223, { { status = "queued", settings = { input_file = movie, output_file = sub .. "/s.mkv" }, runtime = { temp_file = saved } } })
    local shared     = write(sub .. "/" .. build.temp_prefix .. "daemon.mkv")
    local cut        = write(sub .. "/" .. build.temp_prefix .. "daemon_cut.mkv")
    local daemon     = require 'src.daemon'
    local read       = daemon.read
    daemon.read      = function() return { jobs = { { id = "x", temp = shared, cut = { path = cut, ready = true } } } } end

    catch()
    recovery.check_orphan_temp_files(sub)
    tick()
    local text = stub.text()
    stub.press("2")
    queue.jobs  = jobs
    daemon.read = read
    os.remove(path)
    restore()

    t.ok(text:find("orphan.mkv", 1, true), "the dialog lists the leftover")
    t.ok(not text:find("live.mkv", 1, true), "a live render is not a leftover")
    t.ok(not text:find("saved.mkv", 1, true), "a saved queue's render is not a leftover")
    t.ok(not text:find("daemon", 1, true), "the daemon's renders and cuts are not leftovers")
    t.eq(exists(orphan), false)
    for _, p in ipairs({ live, saved, shared, cut, movie, lookalike }) do t.eq(exists(p), true, p) end
end)

t.test("Enter keeps leftovers and a folder is checked once", function()
    local _, restore = fake_processes()
    local sub        = dir .. "/keep"
    os.execute("mkdir -p '" .. sub .. "'")
    local orphan     = write(sub .. "/" .. build.temp_prefix .. "kept.mkv")

    catch()
    recovery.check_orphan_temp_files(sub)
    tick()
    stub.press("ENTER")
    t.eq(exists(orphan), true)
    recovery.check_orphan_temp_files(sub)
    tick()
    t.eq(state.ui_owner, nil)
    t.eq(exists(orphan), true)
    restore()
end)

t.test("deleting a temp render only removes tachytome temp files", function()
    local user = dir .. "/clip.mkv"
    local temp = dir .. "/" .. build.temp_prefix .. "x.mkv"
    for _, p in ipairs({ user, temp }) do local f = io.open(p, "w") f:write("x") f:close() end
    queue.delete_temp_file(user)
    queue.delete_temp_file(temp)
    t.ok(io.open(user) ~= nil)
    t.ok(io.open(temp) == nil)
    os.remove(user)
end)

t.test("recovering a crashed queue with a daemon running submits its jobs to the daemon", function()
    local _, restore = fake_processes()
    local daemon     = require 'src.daemon'
    local render     = require 'src.render'
    local running, submit = daemon.running, render.submit_daemon
    local sent       = {}
    daemon.running       = function() return true end
    render.submit_daemon = function(job) sent[#sent + 1] = job end
    local jobs           = queue.jobs
    queue.jobs           = {}
    local path           = write_queue(116, { item("viad", "queued", 541, true) })

    run_startup()
    stub.press("1")

    t.eq(#sent, 1)
    t.eq(sent[1].settings.final_name, "viad.mkv")
    t.eq(#queue.jobs, 0)
    t.eq(exists(path), false)
    daemon.running, render.submit_daemon = running, submit
    queue.jobs = jobs
    restore()
end)

t.test("a crashed queue is only removed once its jobs are saved again", function()
    local _, restore   = fake_processes()
    local jobs, paused = queue.jobs, queue.queue_paused
    local write_json   = file_lines.write_json
    local kept         = {}
    for i, fails in ipairs({ true, false }) do
        queue.jobs = {}
        local path = write_queue(118, { item("saved" .. i, "queued", 550 + i, true) })
        run_startup()
        file_lines.write_json = fails and function() return false end or write_json
        stub.press("1")
        file_lines.write_json = write_json
        kept[i]               = exists(path)
        t.eq(#queue.jobs, 1)
        os.remove(path)
    end
    queue.jobs, queue.queue_paused, queue.total_jobs = jobs, paused, 0
    queue.save()
    restore()
    t.eq(kept, { true, false })
end)

t.test("a crashed queue under this mpv's own pid is replaced, not deleted", function()
    local _, restore   = fake_processes()
    local jobs, paused = queue.jobs, queue.queue_paused
    queue.jobs         = {}
    queue.has_saved    = false
    local own          = write_queue(queue.own_pid, { item("reused", "queued", 561, true) })
    run_startup()
    stub.press("1")
    local saved = file_lines.read_json(own)
    queue.jobs, queue.queue_paused, queue.total_jobs = jobs, paused, 0
    queue.save()
    restore()
    t.eq(saved and #saved.items, 1)
end)

t.test("a render without its source is offered again and recovers once the source is back", function()
    local _, restore   = fake_processes()
    local jobs, paused = queue.jobs, queue.queue_paused
    queue.jobs         = {}
    queue.has_saved    = false
    local it           = item("drive", "active", 571, true)
    local input        = it.settings.input_file
    os.remove(input)
    write_queue(queue.own_pid, { it })
    run_startup()
    stub.press("1")
    restore()
    local own, spare = 0, nil
    for _, path in ipairs(queue.scan_files()) do
        if path == queue.path then own = own + 1 else spare = path end
    end
    local first = #queue.jobs
    t.ok(spare, "moved out of this mpv's own file")

    _, restore = fake_processes()
    write(input)
    run_startup()
    t.ok(stub.text():find("drive.mkv", 1, true), stub.text())
    stub.press("1")
    local second, gone, temp = #queue.jobs, not exists(spare), exists(it.runtime.temp_file)
    queue.jobs, queue.queue_paused, queue.total_jobs = jobs, paused, 0
    queue.save()
    os.remove(it.runtime.pid_file)
    restore()
    t.eq({ first, second, gone, temp }, { 0, 1, true, false })
end)

t.test("a running mpv's failed download keeps its queue file, a closed one's doesn't", function()
    local _, restore = fake_processes()
    local failed     = queue.failed
    local jobs       = queue.jobs
    queue.jobs       = {}
    queue.failed     = {
        { settings = { input_file = "/d/1-1.mkv", output_file = "/o.mkv", download = "https://site/1" }, log = {} },
        { settings = { input_file = "/d/plain.mkv", output_file = "/p.mkv" }, log = {} }
    }
    queue.save()
    queue.failed = failed
    local saved  = file_lines.read_json(queue.path)
    queue.jobs   = jobs
    queue.save()
    t.eq(#saved.items, 1)
    t.eq(saved.items[1].status, "failed")

    procs[225]   = { comm = "mpv" }
    local alive  = write_queue(225, saved.items)
    local closed = write_queue(119, saved.items)
    run_startup()
    local dialog = state.ui_owner
    local kept   = { exists(alive), exists(closed) }
    local used   = exists(alive) and queue.saved_elsewhere("/d/1-1.mkv")
    os.remove(alive)
    restore()
    t.eq(dialog, nil)
    t.eq(kept, { true, false })
    t.eq(used, true)
end)
