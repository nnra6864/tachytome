local t        = ...
local platform = require 'src.platform'

t.test("ps_quote doubles every kind of single quote", function()
    t.eq(platform.ps_quote("C:\\a.mkv"), "'C:\\a.mkv'")
    t.eq(platform.ps_quote("Don't.mkv"), "'Don''t.mkv'")
    t.eq(platform.ps_quote("Don\226\128\153t \226\128\152x\226\128\154\226\128\155.mkv"), "'Don\226\128\153\226\128\153t \226\128\152\226\128\152x\226\128\154\226\128\154\226\128\155\226\128\155.mkv'")
end)

t.test("which asks sh with the tool as an argument, never through interpolation", function()
    local seen
    local was = t.stub.subprocess
    t.stub.subprocess = function(args)
        seen = args
        return { status = 0, stdout = "/usr/bin/ffmpeg\n", stderr = "" }
    end
    local ok, path = platform.which("ff mpeg; x", "linux")
    t.stub.subprocess = was
    t.ok(ok)
    t.eq(path, "/usr/bin/ffmpeg")
    t.eq(seen, { "sh", "-c", 'command -v "$1"', "sh", "ff mpeg; x" })
end)

t.test("which reports a missing tool and Windows keeps where", function()
    local was = t.stub.subprocess
    t.stub.subprocess = function() return { status = 1, stdout = "", stderr = "" } end
    local ok = platform.which("nope", "linux")
    t.stub.subprocess = was
    t.eq(ok, false)
    t.eq(platform.which_args("ffmpeg", "windows"), { "cmd", "/c", "where", "ffmpeg" })
end)
