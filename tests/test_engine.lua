local t    = ...
local stub = t.stub
local json = require 'tests.json'

local no_player = require 'tests.no_player'

local input = stub.tmp .. "/Some Clip.mkv"
local f     = assert(io.open(input, "w"))
f:write("x")
f:close()

local probed = {
    format  = { format_name = "matroska,webm", start_time = "1.500000", duration = "120.000000", size = "1" },
    streams = {
        { index = 0, codec_type = "video", codec_name = "h264", width = 1920, height = 1080, avg_frame_rate = "60/1", r_frame_rate = "60/1", time_base = "1/1000" },
        { index = 1, codec_type = "audio", codec_name = "aac", sample_rate = "48000", channels = 2, time_base = "1/1000", tags = { title = "Game" } },
        { index = 2, codec_type = "audio", codec_name = "opus", sample_rate = "48000", channels = 1, time_base = "1/1000", tags = { title = "Mic" } },
        { index = 3, codec_type = "subtitle", codec_name = "ass", time_base = "1/1000" }
    }
}

local function ffprobe(args)
    if args[#args]:find("_cut1", 1, true) then return { status = 0, stdout = json.encode(probed) } end
    if args[1] ~= "ffprobe" then return nil end
    local all = table.concat(args, " ")
    if all:find("missing.mkv", 1, true) then return { status = 1, stdout = "" } end
    if all:find("creation_time", 1, true) then return { status = 0, stdout = "2024-05-01T12:00:00.000000Z\n" } end
    if all:find("packet=pts_time,flags", 1, true) then
        local lines = {}
        for k = 0, 120, 4 do lines[#lines + 1] = string.format("%.6f,K__", k + 1.5) end
        return { status = 0, stdout = table.concat(lines, "\n") .. "\n" }
    end
    if all:find("packet=", 1, true) then return nil end
    return { status = 0, stdout = json.encode(probed) }
end

local function listing(dir)
    local pipe = io.popen("find '" .. dir .. "' | sort")
    local out  = pipe:read("*a")
    pipe:close()
    return out
end

local function ask(request)
    local out  = nil
    local full = { type = "make", id = "abc", client = 7, file = input, mark_in = 11, mark_out = 41 }
    for key, val in pairs(request) do full[key] = val end
    full.options            = full.options or {}
    full.options.output_dir = full.options.output_dir or ""
    no_player.run(function(args) return ffprobe(args) end, function()
        require('src.engine').run(full, function(answer) out = answer end)
    end, no_player.daemon())
    return out
end

local function in_mpv(opts)
    local props, process = stub.props, stub.subprocess
    local state          = require 'src.state'
    local build          = require 'src.build'
    local snap           = state.snapshot()
    stub.props           = { path = input, ["container-fps"] = 60, ["demuxer-start-time"] = 1.5, duration = 120, ["file-size"] = 1, ["track-list"] = { { type = "video", id = 1 }, { type = "audio", id = 1, codec = "aac" }, { type = "audio", id = 2, codec = "opus" } } }
    stub.subprocess      = ffprobe
    state.restore({})
    for key, val in pairs(opts) do state.set(key, val) end
    state.set("output_dir", "")
    local job = assert(build.checked_job(build.settings({
        input_file     = input,
        input_size     = 1,
        input_duration = 120,
        output_file    = require('src.paths').resolve_absolute_path("", state.opts, require('src.tracks').container()),
        mark_in        = 11,
        mark_out       = 41,
        resolution     = require('src.resolution').snapshot()
    }, input, 60)))
    local entry = require('src.daemon_entry').of(job)
    state.restore(snap)
    stub.props      = props
    stub.subprocess = process
    return entry
end

local renders = {
    { name = "the defaults",       opts = {} },
    { name = "a lossless cut",     opts = { lossless_cut = true } },
    { name = "tracks and a mix",   opts = { tracks = "mix 1,2 \"Both\" at 1", audio_encoder = "opus" } },
    { name = "audio only",         opts = { tracks = "drop 2 video none" } },
    { name = "another resolution", opts = { resolution_enabled = true, resolution = "720p" } },
    { name = "another encoder",    opts = { video_encoder = "h265", quality = 20, preset = "slower", container = "mov", tracks = "keep 1" } }
}

for _, r in ipairs(renders) do
    t.test("a request makes what mpv would: " .. r.name, function()
        local got, want = ask({ options = r.opts, accept_losses = true }), in_mpv(r.opts)
        t.eq(got.ok, true, got.text)
        t.eq(got.job.args, want.args)
        t.eq(got.job.input, want.input)
        t.eq(got.output, want.settings.output_file)
        t.eq(got.job.needs, want.needs)
    end)
end

t.test("a made job has what the daemon needs to queue it", function()
    local out = ask({ device = "phone" })
    t.eq({ out.job.id, out.job.owner, out.job.device }, { "abc", 7, "phone" })
    t.eq(out.job.cut_ext, ".mkv")
    t.eq(out.job.finish.output, stub.tmp .. "/Some_Clip_Remuxed.mkv")
    t.eq(out.job.finish.trash_sources, true)
    t.eq({ out.name, out.mark_in, out.mark_out, out.length }, { "Some_Clip_Remuxed.mkv", 11, 41, 30 })
end)

t.test("a picked encoder brings its own quality and preset, like in the menu", function()
    local settings = ask({ options = { video_encoder = "nv_h264" } }).job.settings
    t.eq({ settings.quality, settings.preset }, { 20, "p7" })
    settings = ask({ options = { video_encoder = "nv_h264", quality = 28 } }).job.settings
    t.eq({ settings.quality, settings.preset }, { 28, "p7" })
end)

t.test("presets go on in order, options on top, and what got turned off is told", function()
    local sharing = ask({ presets = { "sharing" }, accept_losses = true })
    t.eq(sharing.ok, true, sharing.text)
    local got = ask({ options = { lossless_cut = true } })
    t.eq(got.turned_off, { "accurate_cut" })
end)

t.test("marks past the file are its ends, without marks it's all of it", function()
    local out = ask({ mark_in = -5, mark_out = 500 })
    t.eq({ out.mark_in, out.mark_out }, { 0, 120 })
    local file = { type = "make", id = "a", client = 1, file = input, options = { output_dir = "" } }
    no_player.run(ffprobe, function() require('src.engine').run(file, function(a) out = a end) end, no_player.daemon())
    t.eq({ out.mark_in, out.mark_out }, { 0, 120 })
end)

t.test("a request that can't be rendered says why", function()
    local function refused(request)
        local out = ask(request)
        t.eq(out.ok, false)
        t.eq(out.job, nil)
        return { out.code, out.text }
    end
    t.eq(refused({ options = { nope = 1 } }), { "option", "Unknown option 'nope'" })
    t.eq(refused({ options = { configs = "a" } }), { "option", "Unknown option 'configs'" })
    t.eq(refused({ options = { quality = 99 } }), { "option", "Invalid Quality: 99, av1 takes 0 to 63" })
    t.eq(refused({ options = { lossless_cut = "maybe" } }), { "option", "Invalid Lossless Cut: maybe" })
    t.eq(refused({ options = { effects_presets = "fade, bogus" } }), { "option", "effects_presets: unknown effect 'bogus'" })
    t.eq(refused({ options = { tracks = "bogus" } }), { "option", "Tracks: unknown 'bogus'" })
    t.eq(refused({ options = { resolution = "bogus", resolution_enabled = true } }), { "option", "Resolution: unknown 'bogus'" })
    t.eq(refused({ presets = { "nope" } }), { "preset", "Unknown preset 'nope'" })
    t.eq(refused({ file = stub.tmp .. "/missing.mkv" }), { "file", "Could not open " .. stub.tmp .. "/missing.mkv" })
    t.eq(refused({ mark_in = 50 }), { "marks", "Invalid marks, In 00:00:50.000 must be before Out 00:00:41.000" })
    t.eq(refused({ type = "bogus" })[1], "error")
end)

t.test("lossy changes and an existing output are asked about first", function()
    local mp4 = { container = "mp4" }
    local out = ask({ options = mp4 })
    t.eq({ out.ok, out.code, out.text }, { false, "losses", "Render anyway?" })
    t.ok(#out.lines > 1, "says what's lost")
    t.eq(ask({ options = mp4, accept_losses = true }).ok, true)

    out = ask({ output = "Some Clip.mkv", options = { space_replacement = " " } })
    t.eq({ out.ok, out.code, out.text }, { false, "exists", "That's the source file" })
    t.eq(ask({ output = "Some Clip.mkv", options = { space_replacement = " " }, overwrite = true }).ok, true)
    t.eq(ask({ output = "other" }).taken.code, "exists", "for an output another request takes meanwhile")
end)

t.test("the engine makes the cut of a job, or says why there is none", function()
    local span     = { format = "matroska,webm", start = 0, reads_from = 10, reads_to = 21, streams = { { type = "video", time_base = "1/1000" } } }
    local settings = { input_file = input, extract = span }
    t.eq(ask({ type = "cut", settings = settings, base = "/out/a_cut1" }), { ok = true, path = "/out/a_cut1.mkv" })
    span.format = "avi"
    t.eq(ask({ type = "cut", settings = settings, base = "/out/a_cut1" }), { ok = false, code = "extract_container" })
end)

local function touch(name)
    local path = stub.tmp .. "/" .. name
    local file = assert(io.open(path, "w"))
    file:write("x")
    file:close()
    return path
end

t.test("the engine joins clips, and a render of them knows what it was made from", function()
    local joining    = true
    local real       = ffprobe
    local one, two   = touch("one.mkv"), touch("two.mkv")
    ffprobe          = function(args)
        if args[1] ~= "ffmpeg" or not joining then return real(args) end
        local out = assert(io.open(args[#args], "w"))
        out:close()
        return { status = 0, stdout = "", stderr = "" }
    end
    local got        = ask({ type = "join", id = "j1", files = { one, two } })
    joining, ffprobe = false, real
    t.eq({ got.ok, got.seams, got.files }, { true, { 120 }, { one, two } })
    t.ok(got.file:match("/daemon/joins/j1%.mkv$"), got.file)
    local made = ask({ file = got.file })
    t.eq(made.output, stub.tmp .. "/one_Remuxed.mkv")
    t.eq({ made.job.finish.sources[1].path, made.job.finish.sources[2].path }, { one, two })
    t.eq(ask({ type = "join", id = "j2", files = { one } }).code, "join")
    t.eq(ask({ type = "join", id = "j2", files = { one, stub.tmp .. "/missing.mkv" } }).code, "file")
end)

t.test("a page is downloaded around the marks, rendered from there, and not downloaded twice", function()
    local page, real  = "https://site/watch?v=1", ffprobe
    local commands    = {}
    ffprobe           = function(args)
        local all = table.concat(args, " ")
        if args[1] == "which" or args[1] == "sh" and all:find("yt-dlp", 1, true) then return { status = 0, stdout = "/usr/bin/yt-dlp\n" } end
        if args[1]:find("yt%-dlp$") then
            commands[#commands + 1] = args
            return { status = 0, stdout = "A Page\n" .. touch("d1.dl.mkv") .. "\n" }
        end
        if all:find("csv=p=0", 1, true) and all:find("format=start_time", 1, true) then return { status = 0, stdout = "6.000\n" } end
        if args[1] == "ffmpeg" then
            local out = io.open(args[#args], "w")
            if out then out:close() end
            return { status = 0, stdout = "", stderr = "" }
        end
        if args[#args] == page or all:find(page, 1, true) then return { status = 1, stdout = "" } end
        return real(args)
    end
    local options     = { output_dir = stub.tmp }
    local first       = ask({ id = "d1", file = page, options = options })
    local again       = ask({ id = "d2", file = page, options = options })
    ffprobe           = real
    t.eq(first.code, nil, first.text)
    t.eq(#commands, 1)
    t.eq({ first.mark_in, first.mark_out }, { 11, 41 }, "the marks are those of the page")
    t.ok(first.name:find("^A_Page"), first.name)
    t.ok(first.job.input.path:find("/daemon/downloads/d1%.mkv$"), first.job.input.path)
    t.eq(first.job.settings.download, page)
    t.eq({ first.job.settings.mark_in, first.job.settings.mark_out }, { 5, 35 })
    t.eq(again.job.input.path, first.job.input.path)
end)

t.test("two requests at once never share a temp file", function()
    t.ok(ask({ id = "r1" }).job.temp:find("-r1-1", 1, true), "named by the request")
end)

t.test("a check says what a render would be and queues nothing", function()
    local out = ask({ check = true })
    t.eq({ out.ok, out.length, out.job, out.taken }, { true, 30 })
    t.eq(ask({ check = true, options = { lossless_cut = "maybe" } }).code, "option")
end)

t.test("a UI gets every option of a render with its text, values and range", function()
    local out   = ask({ type = "describe", options = { language = "sr-Latn", video_encoder = "h264", on_text = nil } })
    local found = {}
    for _, option in ipairs(out.options) do found[option.key] = option end
    t.eq(found.glow_size, nil, "nothing about mpv's screens")
    t.eq(found.screenshot_format, nil)
    t.eq({ found.quality.type, found.quality.value, found.quality.min, found.quality.max }, { "number", 20, 0, 51 })
    t.eq(found.preset.value, "slower")
    t.eq({ found.lossless_cut.choices[1].value, found.lossless_cut.choices[2].value }, { true, false })
    t.eq(found.video_encoder.choices[1].value, "av1")
    t.ok(#found.video_encoder.choices[1].about > 0, "what the encoder is good for")
    t.eq(found.video_encoder.section_name, "Video")
    for key, option in pairs(found) do t.ok(option.name ~= key and #option.about > 0 and option.default ~= nil, key .. " has its text") end
    local names = {}
    for _, preset in ipairs(out.presets) do names[preset.name] = preset.options end
    t.ok(names.sharing and #names.sharing > 0 and names.sharing[1].shown, "the presets that ship")
end)

t.test("the answers come in the language of the request", function()
    t.eq(ask({ options = { language = "sr-Latn", nope = 1 } }).text, "Nepoznata opcija 'nope'")
    t.eq(ask({ options = { language = "../x" } }).code, "option")
end)

t.test("the engine writes no configs", function()
    local before = listing(stub.config_home)
    ask({})
    t.eq(listing(stub.config_home), before)
end)

t.test("the engine loads nothing of the UI", function()
    no_player.run(ffprobe, function()
        require 'src.engine'
        local found = {}
        for name in pairs(package.loaded) do
            local mod = name:match("^src%.(.+)$")
            if mod and (mod:match("^ui") or mod:match("^updat")) then found[#found + 1] = mod end
        end
        for _, name in ipairs({ "view", "actions", "render", "queue", "deps", "menu", "text_edit", "screenshot" }) do
            if package.loaded["src." .. name] then found[#found + 1] = name end
        end
        t.eq(found, {})
    end, no_player.daemon())
end)
