local t          = ...
local stub       = t.stub
local mp         = require 'mp'
local platform   = require 'src.platform'
local state      = require 'src.state'
local screenshot = require 'src.screenshot'

local dir  = stub.tmp .. "/shots"
local temp = stub.tmp .. "/shots_tmp"
os.execute("mkdir -p '" .. dir .. "' '" .. temp .. "'")

local function on(name)
    local was                        = platform.name
    platform.name                    = name
    package.loaded["src.screenshot"] = nil
    local mod                        = require 'src.screenshot'
    platform.name                    = was
    package.loaded["src.screenshot"] = screenshot
    return mod
end

local function exists(path)
    return platform.file_exists(path)
end

local function list(folder)
    local out  = {}
    local pipe = io.popen("ls -A '" .. folder .. "'")
    for line in pipe:lines() do out[#out + 1] = line end
    pipe:close()
    return out
end

local function setup(opts, replies)
    local saved   = {}
    local calls   = {}
    local shots   = {}
    local command = mp.command_native
    local getenv  = os.getenv
    for k, v in pairs(opts) do
        saved[k]      = state.opts[k]
        state.opts[k] = v
    end
    stub.props = { path = "/v/My Movie.mkv", ["filename/no-ext"] = "My Movie", ["time-pos"] = 83, pid = 77 }
    os.getenv  = function(name)
        if name == "TMPDIR" then return temp end
        return getenv(name)
    end
    mp.command_native = function(cmd)
        if cmd.name ~= "screenshot-to-file" then return command(cmd) end
        shots[#shots + 1] = cmd
        if replies.shot == false then return { status = 1 } end
        local f = assert(io.open(cmd.filename, "w"))
        f:write("img")
        f:close()
        return { status = 0 }
    end
    stub.subprocess = function(args)
        calls[#calls + 1] = args
        local status      = replies[args[1]] or 0
        if args[1] == "ffmpeg" and status == 0 then
            local f = assert(io.open(args[#args], "w"))
            f:close()
        end
        return { status = status, stdout = "", stderr = "" }
    end
    return calls, shots, function()
        for k, v in pairs(saved) do state.opts[k] = v end
        mp.command_native = command
        os.getenv         = getenv
        stub.subprocess   = nil
        stub.props        = {}
        os.execute("rm -rf '" .. dir .. "'/* '" .. temp .. "'/*")
    end
end

t.test("a copied screenshot's temp file is deleted after copying", function()
    local calls, shots, restore = setup({ screenshot_save = false, screenshot_format = "png" }, {})
    screenshot.take()
    t.eq(#shots, 1)
    t.eq(shots[1].filename, temp .. "/tachytome_shot_77_" .. shots[1].filename:match("_(%d+)%.png$") .. ".png")
    t.eq(calls[1][1], "sh")
    t.eq(calls[1][5], shots[1].filename)
    t.eq(calls[1][6], "image/png")
    t.eq(list(temp), {})
    t.eq(list(dir), {})
    restore()
end)

t.test("a temp screenshot is deleted when copying or taking it fails", function()
    local _, _, restore = setup({ screenshot_save = false, screenshot_format = "png" }, { sh = 1 })
    screenshot.take()
    t.eq(list(temp), {})
    restore()
    _, _, restore = setup({ screenshot_save = false, screenshot_format = "png" }, { shot = false })
    screenshot.take()
    t.eq(list(temp), {})
    restore()
end)

t.test("a saved screenshot stays when copying fails", function()
    local calls, shots, restore = setup({ screenshot_save = true, screenshot_dir = dir, screenshot_format = "png" }, { sh = 127 })
    screenshot.take()
    t.eq(shots[1].filename, dir .. "/My_Movie_00-01-23.000.png")
    t.eq(exists(shots[1].filename), true)
    t.eq(calls[1][5], shots[1].filename)
    restore()
end)

t.test("a saved screenshot never overwrites an older one", function()
    local _, shots, restore = setup({ screenshot_save = true, screenshot_dir = dir, screenshot_format = "png" }, {})
    screenshot.take()
    screenshot.take()
    screenshot.take()
    t.eq(shots[1].filename, dir .. "/My_Movie_00-01-23.000.png")
    t.eq(shots[2].filename, dir .. "/My_Movie_00-01-23.000_2.png")
    t.eq(shots[3].filename, dir .. "/My_Movie_00-01-23.000_3.png")
    t.eq(#list(dir), 3)
    restore()
end)

t.test("a file name can't move the screenshot out of its folder", function()
    local _, shots, restore = setup({ screenshot_save = true, screenshot_dir = dir, screenshot_format = "png" }, {})
    stub.props["filename/no-ext"] = "../../etc/pass*wd"
    screenshot.take()
    t.eq(shots[1].filename, dir .. "/....etcpasswd_00-01-23.000.png")
    stub.props["filename/no-ext"] = "/\\:"
    screenshot.take()
    t.eq(shots[2].filename, dir .. "/screenshot_00-01-23.000.png")
    restore()
end)

t.test("a format the clipboard can't take is copied as a temp png that's deleted after, the saved file stays", function()
    local win                   = on("windows")
    local calls, shots, restore = setup({ screenshot_save = true, screenshot_dir = dir, screenshot_format = "webp" }, {})
    win.take()
    local png = calls[1][#calls[1]]
    t.eq(calls[1][1], "ffmpeg")
    t.eq(calls[1][6], shots[1].filename)
    t.ok(png:find(temp, 1, true) == 1 and png:match("%.png$"), "converted in the temp folder")
    t.eq(calls[2][1], "powershell")
    t.ok(calls[2][5]:find(png, 1, true), "copies the converted png")
    t.eq(exists(png), false)
    t.eq(exists(shots[1].filename), true)
    t.eq(list(temp), {})
    restore()
end)

t.test("a failed conversion deletes the temp png and the unsaved shot only", function()
    local win                   = on("windows")
    local calls, shots, restore = setup({ screenshot_save = true, screenshot_dir = dir, screenshot_format = "webp" }, { ffmpeg = 1 })
    win.take()
    t.eq(#calls, 1)
    t.eq(exists(shots[1].filename), true)
    restore()
    calls, shots, restore = setup({ screenshot_save = false, screenshot_format = "webp" }, { ffmpeg = 1 })
    win.take()
    t.eq(list(temp), {})
    restore()
end)

t.test("encoder options are put back after the screenshot", function()
    local _, _, restore = setup({ screenshot_save = false, screenshot_format = "png", screenshot_jpeg_quality = 42 }, {})
    stub.props["screenshot-jpeg-quality"] = "90"
    screenshot.take()
    t.eq(stub.props["screenshot-jpeg-quality"], "90")
    restore()
end)

t.test("no screenshot without a video", function()
    local _, shots, restore = setup({}, {})
    stub.props.path         = nil
    screenshot.take()
    t.eq(shots, {})
    restore()
end)
