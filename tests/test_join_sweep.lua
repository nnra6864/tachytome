local t          = ...
local stub       = t.stub
local mp         = require 'mp'
local utils      = require 'mp.utils'
local paths      = require 'src.paths'
local queue      = require 'src.queue'
local trash      = require 'src.trash'
local stats      = require 'src.stats'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local join       = require 'src.join'
local join_sweep = require 'src.join_sweep'
local ytdl       = require 'src.ytdl'
local build      = require 'src.build'

local dir = stub.tmp .. "/joined"
os.execute("mkdir -p '" .. dir .. "' '" .. join.dir() .. "'")

local function touch(path, text)
    assert(file_lines.write_text(path, text or "x"))
    return path
end

local function exists(path)
    return utils.file_info(path) ~= nil
end

local function make(name, clips, pid)
    local path   = touch(join.dir() .. "/" .. (pid or queue.own_pid) .. "-" .. name .. ".mkv")
    local joined = {}
    for i, clip in ipairs(clips) do
        local file = dir .. "/" .. clip
        local info = utils.file_info(file) or utils.file_info(touch(file, string.rep("x", i * 100)))
        joined[i]  = { path = file, size = info.size, mtime = info.mtime, duration = i * 10 }
    end
    return { input_file = path, joined = joined, output_file = dir .. "/" .. name .. "_out.mkv", trash_path = "gio trash", trash_source = true }
end

local function run(fn)
    local trashed   = {}
    stub.subprocess = function(args)
        if args[1] ~= "gio" then return end
        trashed[#trashed + 1] = args[3]:match("[^/]*$")
        os.remove(args[3])
        return { status = 0, stdout = "", stderr = "" }
    end
    local ok, err   = pcall(fn, trashed)
    for _, entry in ipairs(join.all()) do join.forget(entry.path) end
    os.execute("rm -f '" .. dir .. "'/* '" .. join.dir() .. "'/*")
    stub.subprocess = nil
    stub.props      = {}
    queue.active    = nil
    queue.jobs      = {}
    queue.failed    = {}
    queue.editing   = nil
    if not ok then error(err, 0) end
end

local function nothing() end

t.test("clips are trashed only after the last render that uses them", function()
    run(function(trashed)
        local one   = make("one", { "a.mkv", "b.mkv" })
        local two   = { input_file = one.input_file, joined = one.joined, output_file = dir .. "/two.mkv", trash_path = "gio trash" }
        local alone = { input_file = dir .. "/b.mkv", output_file = dir .. "/alone.mkv", trash_path = "gio trash" }
        queue.jobs  = { { settings = two }, { settings = alone } }
        t.eq(trash.users(dir .. "/a.mkv"), 1)
        t.eq(trash.users(dir .. "/b.mkv"), 2)
        t.eq(trash.users({ dir .. "/a.mkv", dir .. "/b.mkv" }), 2, "every render once")
        trash.request_sources(one, "after_render", nothing)
        t.eq(trashed, {})
        queue.jobs = { { settings = alone } }
        trash.request_sources(two, "after_render", nothing)
        t.eq(trashed, { "a.mkv" })
        queue.jobs = {}
        trash.settle(dir .. "/b.mkv")
        t.eq(trashed, { "a.mkv", "b.mkv" })
    end)
end)

t.test("clips stay while their join is playing and go when it's left", function()
    run(function(trashed)
        local one = make("play", { "c.mkv", "d.mkv" })
        join.adopt(one)
        stub.props.path = one.input_file
        trash.request_sources(one, "after_render", nothing)
        t.eq(trashed, {})
        stub.props.path = dir .. "/d.mkv"
        stub.emit("start-file")
        t.eq(trashed, { "c.mkv" }, "the one playing now waits")
        stub.props.path = "/other.mkv"
        stub.emit("start-file")
        t.eq(trashed, { "c.mkv", "d.mkv" })
    end)
end)

t.test("a clip that changed or got overwritten by the render isn't trashed", function()
    run(function(trashed)
        local one       = make("over", { "e.mkv", "f.mkv", "g.mkv" })
        one.output_file = dir .. "/e.mkv"
        touch(dir .. "/f.mkv", "something else")
        local done = false
        trash.request_sources(one, "after_render", function() done = true end)
        t.eq(trashed, { "g.mkv" })
        t.ok(done, "the queue goes on")
    end)
end)

t.test("trashing a playing join trashes its clips and leaves it", function()
    run(function(trashed)
        local one = make("now", { "h.mkv", "i.mkv" })
        join.adopt(one)
        stub.props     = { path = one.input_file, ["playlist-pos"] = 0, ["playlist-count"] = 1 }
        local commands = {}
        mp.commandv    = function(...) commands[#commands + 1] = table.concat({ ... }, " ") end
        local ok, err  = pcall(trash.join_now, one.input_file, "gio trash", false)
        mp.commandv    = nothing
        t.ok(ok, err)
        t.eq(trashed, { "h.mkv", "i.mkv" })
        t.eq(commands, { "playlist-remove current" })
    end)
end)

t.test("a join is deleted once it's left and no render needs it", function()
    run(function()
        local one = make("left", { "j.mkv", "k.mkv" })
        join.adopt(one)
        join_sweep.sweep()
        t.ok(exists(one.input_file), "not opened yet")
        stub.props.path = one.input_file
        join_sweep.sweep()
        queue.jobs      = { { settings = one } }
        stub.props.path = "/other.mkv"
        join_sweep.sweep()
        t.ok(exists(one.input_file), "a render needs it")
        t.ok(join.of(one.input_file), "still known")
        queue.jobs = {}
        queue.release(one)
        t.ok(not exists(one.input_file), "the render was the last")
        t.ok(exists(dir .. "/j.mkv"), "clips are left alone")
        join_sweep.sweep()
        t.eq(join.of(one.input_file), nil)
        t.eq(paths.origin(one.input_file), one.input_file)
    end)
end)

t.test("a join stays while it's playing, editing a render or failed", function()
    run(function()
        local one = make("stays", { "l.mkv", "m.mkv" })
        join.adopt(one)
        stub.props.path = one.input_file
        join_sweep.sweep()
        queue.release(one)
        t.ok(exists(one.input_file), "playing")
        queue.editing   = {}
        stub.props.path = "/edited.mkv"
        join_sweep.sweep()
        t.ok(exists(one.input_file), "editing another render goes back to it")
        queue.editing = nil
        queue.failed  = { { settings = one } }
        join_sweep.sweep()
        t.ok(exists(one.input_file), "a failed render can be retried")
        queue.failed = {}
        join_sweep.sweep(true)
        t.ok(not exists(one.input_file), "quitting")
    end)
end)

t.test("only files in the joins folder are ever deleted", function()
    run(function()
        local clip = touch(dir .. "/" .. queue.own_pid .. "-mine.mkv")
        t.eq(queue.release_join(clip), false)
        t.ok(exists(clip), "kept")
    end)
end)

t.test("joins of a crashed mpv are cleaned unless a render needs them", function()
    run(function()
        local gone = make("1", { "n.mkv" }, 3999999)
        local used = make("2", { "n.mkv" }, 3999999)
        queue.jobs = { { settings = used } }
        ytdl.clean()
        t.ok(not exists(gone.input_file), "gone")
        t.ok(exists(used.input_file), "used")
    end)
end)

t.test("a saved job brings its join's clips back, for its name and folder", function()
    run(function()
        local one  = make("saved", { "o.mkv", "p.mkv" })
        local item = queue.read_item(utils.parse_json(utils.format_json({ status = "queued", settings = build.copy_settings(one) })))
        t.eq(item.settings.joined, one.joined)
        t.eq(join.of(one.input_file).clips, { dir .. "/o.mkv", dir .. "/p.mkv" })
        t.eq(paths.source_dir(one.input_file), dir .. "/")
    end)
end)

t.test("stats of a join are split between its clips and add up", function()
    run(function()
        local path = platform.get_state_dir() .. "/stats.json"
        local one  = make("stats", { "q.mkv", "r.mkv", "s.mkv" })
        os.remove(path)
        stats.record_render({ input_file = one.input_file, joined = one.joined, input_size = 600, input_duration = 60, output_size = 100, output_duration = 30, render_time = 6 })
        local data = file_lines.read_json(path)
        t.eq(data.renders.files.input_size, 600)
        t.eq(data.kept[one.input_file], nil)
        t.eq(data.kept[dir .. "/q.mkv"].input_size, 100)
        t.eq(data.kept[dir .. "/q.mkv"].output_size, 16)
        t.eq(data.kept[dir .. "/r.mkv"].output_size, 33)
        t.eq(data.kept[dir .. "/s.mkv"].output_size, 51)
        for _, clip in ipairs(one.joined) do stats.record_trash(clip.path, "after_render") end
        local all = stats.totals("trashed")
        t.eq(all.input_size, 600)
        t.eq(all.output_size, 100)
        t.ok(math.abs(all.input_duration - 60) < 1e-6 and math.abs(all.output_duration - 30) < 1e-6, "times")
        os.remove(path)
    end)
end)

t.test("a join goes after its clips in the playlist, or after the current one", function()
    run(function()
        local state = require 'src.state'
        local one   = make("spot", { "t.mkv", "u.mkv" })
        join.adopt(one)
        local function spot(pos, files)
            stub.props = { ["playlist-pos"] = pos, ["playlist-count"] = #files }
            for i, file in ipairs(files) do stub.props["playlist/" .. (i - 1) .. "/filename"] = file end
            return join.spot(one.input_file)
        end
        local a, b = dir .. "/t.mkv", dir .. "/u.mkv"
        t.eq(spot(1, { "/v/1.mkv", a, b, "/v/2.mkv" }), 3)
        t.eq(spot(1, { "/v/1.mkv", b, a, "/v/2.mkv" }), 3, "newest first")
        t.eq(spot(0, { a, b }), 1, "nothing after them")
        t.eq(spot(2, { a, b, one.input_file }), 3, "only an older join after them")
        t.eq(spot(0, { "/v/1.mkv", "/v/2.mkv" }), 1, "clips aren't in the playlist")
        state.opts.join_next = "clip"
        t.eq(spot(1, { "/v/1.mkv", a, b, "/v/2.mkv" }), 2)
        state.opts.join_next = "after"
    end)
end)
