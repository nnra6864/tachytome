local t     = ...
local stub  = t.stub
local state = require 'src.state'
local deps  = require 'src.deps'

local function with_system(found, status, fn)
    local ran = {}
    local was = stub.subprocess
    stub.subprocess = function(args)
        if args[1] == "sh" then
            if found[args[5]] then return { status = 0, stdout = "/usr/bin/" .. args[5] .. "\n", stderr = "" } end
            return { status = 1, stdout = "", stderr = "" }
        end
        if args[1] == "pkexec" then
            ran[#ran + 1] = table.concat(args, " ")
            return { status = status or 0, stdout = "", stderr = "" }
        end
    end
    local ok, err = pcall(fn, ran)
    stub.subprocess = was
    while state.ui_owner do stub.press("ESC") end
    assert(ok, err)
end

t.test("a missing tool installs through pkexec and the package manager after asking", function()
    with_system({ pacman = true, pkexec = true }, nil, function(ran)
        local installed = false
        deps.offer("ytdlp", function() installed = true end)
        t.eq(state.ui_owner, "dialog")
        t.ok(stub.text():find("sudo pacman -S --needed --noconfirm yt-dlp", 1, true), stub.text())
        stub.press("y")
        t.eq(ran, { "pkexec pacman -S --needed --noconfirm yt-dlp" })
        t.ok(installed, "continues once installed")
    end)
end)

t.test("every install asks the same single question", function()
    local lang    = require 'src.lang'
    local updater = require 'src.updater'
    local was     = updater.remote
    updater.remote = function(cb) cb({ web = "https://github.com/nnra6864/tachytome" }) end
    local ok, err = pcall(with_system, { pacman = true, pkexec = true }, nil, function()
        for name, open in pairs({
            FFmpeg                      = function() deps.offer("ffmpeg") end,
            ["yt-dlp"]                  = function() deps.offer("ytdlp") end,
            [lang.t("dep_daemon_name")] = function() deps.offer_daemon(function() end) end
        }) do
            open()
            local _, count = stub.text():gsub("%?", "")
            t.eq(count, 1, name)
            t.ok(stub.text():find(lang.t("dep_install", { name = name }), 1, true), stub.text())
            stub.press("ESC")
        end
    end)
    updater.remote = was
    assert(ok, err)
end)

t.test("a failed install shows the command and copies it", function()
    with_system({ ["apt-get"] = true, pkexec = true }, 127, function()
        deps.offer("ffmpeg")
        stub.press("y")
        t.ok(stub.text():find("Install FFmpeg with", 1, true), stub.text())
        stub.press("1")
        t.eq(stub.props["clipboard/text"], "sudo apt-get install -y ffmpeg")
    end)
end)

t.test("dismissing the password popup skips like No", function()
    with_system({ pacman = true, pkexec = true }, 126, function()
        local skipped = false
        deps.offer("ytdlp", nil, function() skipped = true end)
        stub.press("y")
        t.ok(skipped, "carries on without it")
        t.eq(state.ui_owner, nil)
    end)
end)

t.test("without pkexec the command is shown right away, no manager says so", function()
    with_system({ dnf = true }, nil, function(ran)
        deps.offer("ytdlp")
        t.ok(stub.text():find("sudo dnf install -y yt-dlp", 1, true), stub.text())
        t.eq(ran, {})
        stub.press("ESC")
        deps.offer("ytdlp")
        t.eq(state.ui_owner, "dialog")
    end)
    with_system({}, nil, function()
        deps.offer("ytdlp")
        t.eq(state.ui_owner, nil)
        t.ok(stub.text():find("yt-dlp is missing, install it with your package manager", 1, true), stub.text())
    end)
    for _, ov in ipairs(stub.overlays) do ov:remove() end
end)

t.test("yt-dlp is found on PATH when mpv doesn't know it", function()
    local ytdl = require 'src.ytdl'
    with_system({ ["yt-dlp"] = true }, nil, function()
        t.eq(ytdl.exe(), "/usr/bin/yt-dlp")
    end)
end)
