local t          = ...
local source     = require 'src.source'
local file_lines = require 'src.file_lines'

local dir = t.stub.tmp

t.test("appending:// reads the file, the whole one once .part is gone", function()
    local part = dir .. "/abc-clip.mp4.part"
    t.eq(source.file("/videos/a.mkv"), "/videos/a.mkv")
    t.eq(source.file("appending://" .. part), part)
    file_lines.write_text(part, "x")
    t.eq(source.file("appending://" .. part), part)
    os.rename(part, dir .. "/abc-clip.mp4")
    t.eq(source.file("appending://" .. part), dir .. "/abc-clip.mp4")
end)

t.test("http sources pass the headers mpv used", function()
    local url = "https://host/media/1"
    t.stub.props["http-header-fields"] = { "Authorization: Bearer secret", "X-A: b" }
    t.stub.props["user-agent"]         = "libmpv"
    t.stub.props["referrer"]           = ""
    source.remember(url)
    source.remember("/videos/a.mkv")
    t.ok(source.has_headers(url))
    t.ok(not source.has_headers("/videos/a.mkv"))
    local cmd = source.input({ "ffmpeg", "-ss", "1" }, url, "-i")
    t.eq(cmd, { "ffmpeg", "-ss", "1", "-headers", "Authorization: Bearer secret\r\nX-A: b\r\n", "-user_agent", "libmpv", "-i", url })
    t.eq(source.input({ "ffprobe" }, "/videos/a.mkv"), { "ffprobe", "/videos/a.mkv" })
    t.eq(source.hide(cmd)[5], "<hidden>")
    t.eq(source.hide(cmd)[9], url)
    t.stub.props["http-header-fields"] = nil
    t.stub.props["user-agent"]         = nil
    t.stub.props["referrer"]           = nil
end)
