local t          = ...
local ytdl       = require 'src.ytdl'
local queue      = require 'src.queue'
local file_lines = require 'src.file_lines'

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
    local from, to = ytdl.section(12, 20)
    t.eq(from, 7)
    t.eq(to, 22)
    from = ytdl.section(3, 8)
    t.eq(from, 0)
end)

t.test("the command keeps mpv's raw options, the timeline and the progress file", function()
    local cmd = ytdl.command("yt-dlp", "https://site/watch?v=1", 7, 22.5, "/state/dl/1-1", "C:\\Users\\A B\\1-1.progress", { ["cookies-from-browser"] = "firefox", ["no-check-certificates"] = "" })
    t.eq(cmd, {
        "yt-dlp", "--no-warnings",
        "--cookies-from-browser", "firefox",
        "--no-check-certificates",
        "--no-playlist", "--fixup", "never",
        "--download-sections", "*7.000-22.500",
        "--downloader-args", 'ffmpeg_o:-output_ts_offset 7.000 -progress "C:/Users/A B/1-1.progress"',
        "-o", "/state/dl/1-1.dl.%(ext)s",
        "--print", "after_move:filepath",
        "--", "https://site/watch?v=1"
    })
    t.eq(ytdl.command("yt-dlp", "u", 0, 1, "/a%b/1-1", "p", nil)[11], "/a%%b/1-1.dl.%(ext)s")
end)

t.test("yt-dlp gets the URL without mpv's ytdl:// prefix", function()
    local cmd = ytdl.command("yt-dlp", "ytdl://ytsearch:big buck bunny", 0, 1, "b", "p", nil)
    t.eq(cmd[#cmd], "ytsearch:big buck bunny")
end)

t.test("errors show yt-dlp's ERROR line, or the last one", function()
    t.eq(ytdl.error_line("[youtube] x: Downloading\nERROR: [youtube] x: Video unavailable\n"), "[youtube] x: Video unavailable")
    t.eq(ytdl.error_line("one\nlast line\n\n"), "last line")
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
