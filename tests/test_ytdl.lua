local t          = ...
local ytdl       = require 'src.ytdl'
local download   = require 'src.download'
local queue      = require 'src.queue'
local file_lines = require 'src.file_lines'
local utils      = require 'mp.utils'
local daemon     = require 'src.daemon'
local process    = require 'src.process'

local dir = t.stub.tmp

t.test("pages are URLs mpv opens through another stream, yt-dlp is the one mpv found", function()
    t.stub.props["stream-open-filename"] = "edl://a;b"
    t.ok(ytdl.page("https://site/watch?v=1"))
    t.ok(not ytdl.page("/videos/a.mkv"))
    t.stub.props["stream-open-filename"] = "https://host/a.mp4"
    t.ok(not ytdl.page("https://host/a.mp4"))
    t.stub.props["stream-open-filename"] = nil
    t.eq(ytdl.exe(), nil)
    t.stub.props["user-data/mpv/ytdl/path"] = ""
    t.eq(ytdl.exe(), nil)
    t.stub.props["user-data/mpv/ytdl/path"] = "/usr/bin/yt-dlp"
    t.eq(ytdl.exe(), "/usr/bin/yt-dlp")
    t.stub.props["user-data/mpv/ytdl/path"] = nil
end)

t.test("the section is padded and never starts before 0", function()
    local from, to = download.section(12, 20)
    t.eq(from, 7)
    t.eq(to, 22)
    from = download.section(3, 8)
    t.eq(from, 0)
end)

t.test("the command keeps mpv's raw options, the timeline and the progress file", function()
    local cmd = download.command({ exe = "yt-dlp", url = "https://site/watch?v=1", from = 7, to = 22.5, base = "/state/dl/1-1", progress_file = "C:\\Users\\A B\\1-1.progress", raw = { ["cookies-from-browser"] = "firefox", ["no-check-certificates"] = "" } })
    t.eq(cmd, {
        "yt-dlp", "--no-warnings",
        "--cookies-from-browser", "firefox",
        "--no-check-certificates",
        "--no-playlist", "--fixup", "never",
        "--download-sections", "*7.000-22.500",
        "--downloader-args", 'ffmpeg_o:-output_ts_offset 7.000 -progress "C:/Users/A B/1-1.progress"',
        "-o", "/state/dl/1-1.dl.%(ext)s",
        "--print", "after_move:title",
        "--print", "after_move:filepath",
        "--", "https://site/watch?v=1"
    })
    t.eq(download.command({ exe = "yt-dlp", url = "u", from = 0, to = 1, base = "/a%b/1-1", progress_file = "p" })[11], "/a%%b/1-1.dl.%(ext)s")
    t.eq(download.command({ exe = "yt-dlp", url = "u", from = 3, base = "b", progress_file = "p" })[7], "*3.000-inf")
end)

t.test("yt-dlp gets the URL without mpv's ytdl:// prefix", function()
    local cmd = download.command({ exe = "yt-dlp", url = "ytdl://ytsearch:big buck bunny", from = 0, to = 1, base = "b", progress_file = "p" })
    t.eq(cmd[#cmd], "ytsearch:big buck bunny")
end)

t.test("errors show yt-dlp's ERROR line, or the last one", function()
    t.eq(download.error_line("[youtube] x: Downloading\nERROR: [youtube] x: Video unavailable\n"), "[youtube] x: Video unavailable")
    t.eq(download.error_line("one\nlast line\n\n"), "last line")
end)

t.test("a download is deleted once no job uses it", function()
    local file = dir .. "/1-1.mkv"
    file_lines.write_text(file, "x")
    local settings = { input_file = file, download = "https://site/watch?v=1", output_file = dir .. "/out.mkv" }
    local job      = { settings = settings, runtime = {} }
    queue.jobs     = { job }
    t.eq(queue.download_of(file), settings)
    queue.release(settings)
    t.ok(io.open(file, "r") ~= nil)
    queue.jobs = {}
    t.eq(queue.download_of(file), nil)
    queue.release({ input_file = file })
    t.ok(io.open(file, "r") ~= nil)
    queue.release(settings)
    t.eq(io.open(file, "r"), nil)
end)

t.test("a pending download's output counts as taken", function()
    local d         = { settings = { output_file = dir .. "/taken.mkv" } }
    queue.downloads = { d }
    t.eq(queue.overwriter(dir .. "/taken.mkv"), d)
    t.ok(queue.is_path_in_use(dir .. "/taken.mkv"))
    queue.downloads = {}
    t.ok(not queue.is_path_in_use(dir .. "/taken.mkv"))
end)

local state_dir = require('src.platform').get_state_dir()
local downloads = state_dir .. "/downloads"

local function download(name)
    os.execute("mkdir -p '" .. downloads .. "'")
    local path = downloads .. "/" .. name
    file_lines.write_text(path, "x")
    return path
end

local function with_queue(fn)
    local read, requests, alive = daemon.read, daemon.requests, process.mpv_alive
    local shared = { jobs = {}, requests = {} }
    daemon.read       = function()
        if shared.problem then return nil, shared.problem end
        return { jobs = shared.jobs }
    end
    daemon.requests   = function() return shared.requests, false end
    process.mpv_alive = function() return false end
    local ok, err = pcall(fn, shared)
    daemon.read, daemon.requests, process.mpv_alive = read, requests, alive
    queue.failed = {}
    os.execute("rm -rf '" .. downloads .. "'")
    assert(ok, err)
end

local function entry(path, st)
    return { id = "d", owner = 999999, state = st, settings = { input_file = path, output_file = "/out/a.mkv", download = "https://site/1" } }
end

t.test("cleaning keeps downloads daemon jobs, unread requests and failed renders need", function()
    with_queue(function(shared)
        local waiting, failed = download("999999-1.mkv"), download("999999-2.mkv")
        local request, mine   = download("999999-3.mkv"), download("999999-4.mkv")
        local unused          = download("999999-5.mkv")
        shared.jobs           = { entry(waiting, "waiting"), entry(failed, "failed") }
        shared.requests       = { { type = "submit", id = "r", settings = entry(request).settings } }
        queue.failed          = { { settings = { input_file = mine } } }
        ytdl.clean()
        for _, path in ipairs({ waiting, failed, request, mine }) do t.ok(utils.file_info(path), path) end
        t.eq(utils.file_info(unused), nil)
    end)
end)

t.test("cleaning keeps the download of another mpv's failed render that came from a recovered queue", function()
    with_queue(function()
        local path  = download("999999-1.mkv")
        local other = state_dir .. "/queue-999996.json"
        file_lines.write_json(other, { owner_pid = 999996, items = { { status = "failed", settings = entry(path).settings, runtime = {} } } })
        ytdl.clean()
        local kept = utils.file_info(path)
        os.remove(other)
        t.ok(kept)
        ytdl.clean()
        t.eq(utils.file_info(path), nil)
    end)
end)

t.test("a job cancelled right before mpv closed leaves a download the next start cleans", function()
    with_queue(function(shared)
        local path  = download("999999-1.mkv")
        shared.jobs = { entry(path, "waiting") }
        ytdl.clean()
        t.ok(utils.file_info(path), "the daemon hasn't read the cancel yet")
        shared.jobs = {}
        ytdl.clean()
        t.eq(utils.file_info(path), nil)
    end)
end)

t.test("nothing is cleaned while a queue can't be read, no daemon is fine", function()
    with_queue(function(shared)
        local path   = download("999999-1.mkv")
        local broken = state_dir .. "/queue-999998.json"
        for _, problem in ipairs({ "broken", "unread" }) do
            shared.problem = problem
            ytdl.clean()
            t.ok(utils.file_info(path), problem)
        end
        shared.problem = "missing"
        file_lines.write_text(broken, "{not json")
        ytdl.clean()
        t.ok(utils.file_info(path), "broken queue file")
        os.remove(broken)
        ytdl.clean()
        t.eq(utils.file_info(path), nil)
    end)
end)

t.test("downloads of a queue kept as .bad stay", function()
    with_queue(function()
        local own, named, other = download("999998-1.mkv"), download("999997-1.mkv"), download("999997-2.mkv")
        local shared, shared_bad = download("999997-3.mkv"), state_dir .. "/daemon/queue.json.bad"
        os.execute("mkdir -p '" .. state_dir .. "/daemon'")
        file_lines.write_text(shared_bad, '{"jobs":[{"input":{"path":"' .. shared)
        local bad = state_dir .. "/queue-999998.json.bad"
        file_lines.write_text(bad, '{"items":[{"settings":{"input_file":"' .. named)
        ytdl.clean()
        os.remove(bad)
        os.remove(shared_bad)
        t.ok(utils.file_info(shared))
        t.ok(utils.file_info(own))
        t.ok(utils.file_info(named))
        t.eq(utils.file_info(other), nil)
    end)
end)

t.test("a download only daemon jobs use is still one, and stays while they need it", function()
    with_queue(function(shared)
        local path  = download("999999-1.mkv")
        shared.jobs = { entry(path, "waiting") }
        local found = queue.download_of(path)
        t.eq(found and found.download, "https://site/1")
        t.eq(queue.download_of(downloads .. "/other.mkv"), nil)
        queue.release(found)
        t.ok(utils.file_info(path))
        shared.problem = "broken"
        queue.release(entry(path).settings)
        t.ok(utils.file_info(path))
        shared.problem = nil
        shared.jobs    = { entry(path, "done") }
        queue.release(entry(path).settings)
        t.eq(utils.file_info(path), nil)
    end)
end)
