local t          = ...
local stub       = t.stub
local ffmpeg     = require 'src.ffmpeg'
local options    = require 'src.options'
local resolution = require 'src.resolution'
local effects    = require 'src.effects'
local json       = require 'tests.json'

local input = stub.tmp .. "/in.mkv"
local f     = assert(io.open(input, "w"))
f:write("x")
f:close()

local streams = {
    { codec_type = "video", codec_name = "h264", width = 1920, height = 1080, sample_aspect_ratio = "1:1", avg_frame_rate = "30000/1001", color_range = "tv" },
    { codec_type = "audio", codec_name = "aac", sample_rate = "48000", bit_rate = "192000", channels = 2, tags = { title = "Game" } },
    { codec_type = "audio", codec_name = "opus", sample_rate = "48000", channels = 1, tags = { title = "Mic" } },
    { codec_type = "subtitle", codec_name = "subrip" },
    { codec_type = "attachment", codec_name = "ttf" }
}

local format = { format_name = "matroska,webm", start_time = "0.000000" }

local function keyframes(with_dts)
    local lines = {}
    for k = 0, 120, 2 do
        local pts = string.format("%.6f", k)
        lines[#lines + 1] = with_dts and string.format("%s,%.6f,K__", pts, k - 0.033) or pts .. ",K__"
    end
    return table.concat(lines, "\n") .. "\n"
end

stub.subprocess = function(args)
    if args[1] ~= "ffprobe" then return nil end
    local all = table.concat(args, " ")
    if all:find("-show_streams", 1, true) then return { status = 0, stdout = json.encode({ streams = streams, format = format }) } end
    if all:find("format=format_name,start_time -of", 1, true) then return { status = 0, stdout = json.encode({ format = format }) } end
    if all:find("creation_time", 1, true) then return { status = 0, stdout = "2024-05-01T12:00:00.000000Z\n" } end
    if all:find("dts_time", 1, true) then return { status = 0, stdout = keyframes(true) } end
    if all:find("packet=", 1, true) then return { status = 0, stdout = keyframes(false) } end
end

local base = {
    mark_in           = 11,
    mark_out          = 21,
    video_encoder     = "av1",
    quality           = 35,
    preset            = "4",
    accurate_cut      = true,
    lossless_cut      = false,
    audio_encoder     = "copy",
    audio_bitrate     = "",
    tracks            = "",
    keyframe_interval = ""
}

local function render(name, changes, ext)
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    for k, v in pairs(changes or {}) do opts[k] = v end
    local output = stub.tmp .. "/out." .. (ext or "mkv")
    local args, fps, report = ffmpeg.build_args(opts, input, output, "2024-05-01T12:00:00.000000Z")
    local lines = {}
    if not args then
        lines[1] = "error: " .. tostring(fps)
    else
        lines[1] = table.concat(args, "\n")
        lines[2] = "fps: " .. tostring(fps)
        local losses = {}
        for i, loss in ipairs(report.losses) do losses[i] = loss.key .. (#loss.details > 0 and "(" .. table.concat(loss.details, ",") .. ")" or "") end
        lines[3] = "losses: " .. table.concat(losses, " ")
        lines[4] = "supported: " .. table.concat(report.supported, " ")
    end
    local text = (table.concat(lines, "\n") .. "\n"):gsub(stub.tmp:gsub("%p", "%%%0"), "<tmp>")
    t.test(name, function() t.snapshot("ffmpeg_" .. name, text) end)
end

for _, e in ipairs(options.encoders) do
    render("encoder_" .. e.name, { video_encoder = e.name, quality = e.quality, preset = e.preset })
end

render("quality_clamped", { quality = 99 })
render("fast_seek", { accurate_cut = false })
render("lossless", { lossless_cut = true })
render("lossless_mp4", { lossless_cut = true }, "mp4")
render("lossless_webm", { lossless_cut = true }, "webm")
render("lossless_avi", { lossless_cut = true }, "avi")
render("webm", {}, "webm")
render("mov", { video_encoder = "h265", quality = 20, preset = "slower" }, "mov")
render("audio_opus_bitrate", { audio_encoder = "opus", audio_bitrate = "160k" })
render("audio_mp3_container", {}, "mp3")
render("audio_m4a_keep1", { tracks = "keep 1" }, "m4a")
render("tracks_mix", { tracks = "mix 1,2 \"Both\" at 1" })
render("tracks_rename_move", { tracks = "rename 2 \"Voice\" move 2 at 1" })
render("tracks_no_video", { tracks = "keep 1 video none" }, "mka")
render("fps_keyframes", { fps_override = 60, keyframe_interval = "2s" })
render("keyframes_frames", { keyframe_interval = "240" })
render("resolution", { resolution = resolution.build("720p") })
render("resolution_odd", { resolution = resolution.build("1001x1001 fit"), video_encoder = "h265", quality = 20, preset = "slower" })
render("effects", { effects = { { name = "fade", params = {} } } })
render("effects_lossless", { effects = { { name = "fade", params = {} } }, lossless_cut = true })
render("effects_mix", { effects = { { name = "fade", params = {} } }, tracks = "mix 1,2 \"Both\" at 1" })
render("effects_tracks", { effects = { { name = "fade", params = {}, lines = { "tracks \"mic\"", "afade 0@start 1@1" } } } })
render("effects_tracks_all", { effects = { { name = "fade", params = {}, lines = { "tracks 1, \"Mic\"", "afade 0@start 1@1" } } } })
render("effects_tracks_mix", { effects = { { name = "fade", params = {}, lines = { "tracks \"Both\"", "fade 0@start 1@1" } } }, tracks = "mix 1,2 \"Both\" at 1" })
render("mark_zero", { mark_in = 0, mark_out = 5 })
render("bad_tracks", { tracks = "bogus" })

t.test("effects preset loaded", function() t.ok(effects.preset("fade")) end)

local function sub_bsf(changes, ext)
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    for k, v in pairs(changes) do opts[k] = v end
    local args = ffmpeg.build_args(opts, input, stub.tmp .. "/out." .. ext)
    for i, a in ipairs(args) do
        if a == "-bsf:s" then return args[i + 1] end
    end
end

t.test("subtitles end at Mark Out in every cut mode", function()
    t.eq(sub_bsf({}, "mkv"), "setts=duration=min(DURATION\\,10/TB-PTS)", "accurate")
    t.eq(sub_bsf({ accurate_cut = false }, "mkv"), "setts=duration=min(DURATION\\,10/TB-PTS)", "fast")
    t.eq(sub_bsf({ lossless_cut = true }, "mkv"), "setts=duration=min(DURATION\\,11.033/TB-PTS)", "lossless from the keyframe")
    t.eq(sub_bsf({ mark_in = 0, mark_out = 5 }, "mkv"), "setts=duration=min(DURATION\\,5/TB-PTS)", "from the start")
    t.eq(sub_bsf({}, "mp4"), "setts=duration=min(DURATION\\,10/TB-PTS)", "converted subtitles")
end)

t.test("no subtitle filter when no subtitles are kept", function()
    t.eq(sub_bsf({}, "avi"), nil, "avi")
    t.eq(sub_bsf({}, "mka"), nil, "audio only")
end)

t.test("build_job in the background matches the blocking one", function()
    local queue    = require 'src.queue'
    local settings = {}
    for k, v in pairs(base) do settings[k] = v end
    settings.input_file  = input
    settings.output_file = stub.tmp .. "/bg.mkv"
    local sync           = queue.build_job(settings)
    local got            = nil
    stub.defer           = true
    queue.build_job_async(settings, function(job) got = job end)
    t.eq(got, nil)
    t.ok(stub.flush() > 0, "ffprobe ran in the background")
    stub.defer = false
    t.ok(got, "job built")
    got.runtime.temp_id   = sync.runtime.temp_id
    got.runtime.temp_file = sync.runtime.temp_file
    t.eq(got, sync)
end)

local function with_ffmpeg(encoders_out, version_out, fn)
    local prev      = stub.subprocess
    local loaded    = package.loaded["src.ffmpeg"]
    stub.subprocess = function(args)
        if args[1] == "ffmpeg" and args[3] == "-encoders" then return { status = 0, stdout = encoders_out } end
        if args[1] == "ffmpeg" and args[3] == "-version" then return { status = 0, stdout = version_out } end
        return prev(args)
    end
    package.loaded["src.ffmpeg"] = nil
    local ok, err = pcall(fn, require 'src.ffmpeg')
    package.loaded["src.ffmpeg"] = loaded
    stub.subprocess              = prev
    if not ok then error(err, 0) end
end

local function build(mod, changes, ext)
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    for k, v in pairs(changes or {}) do opts[k] = v end
    return mod.build_args(opts, input, stub.tmp .. "/check." .. (ext or "mkv"), nil)
end

local encoders_list = "Encoders:\n V..... = Video\n ------\n V....D libx264              libx264 H.264\n A....D aac                  AAC\n"

t.test("a missing video encoder stops the render with its name", function()
    with_ffmpeg(encoders_list, "ffmpeg version 4.4.2-0ubuntu0.22.04.1 Copyright\n", function(mod)
        local args, err = build(mod)
        t.eq(args, nil)
        t.ok(err:find("libsvtav1", 1, true), "names the encoder")
        t.ok(build(mod, { video_encoder = "h264", quality = 20, preset = "slower" }), "a present encoder renders")
        t.ok(build(mod, { lossless_cut = true }), "lossless needs no encoder")
    end)
end)

t.test("FLV re-encodes Opus before FFmpeg 8 and copies it from 8 on", function()
    local function opus_copied(mod)
        local args = build(mod, { video_encoder = "h264", quality = 20, preset = "slower" }, "flv")
        return table.concat(args, " "):find("-c:a:1 aac", 1, true) == nil
    end
    with_ffmpeg("", "ffmpeg version 7.1.1 Copyright\n", function(mod) t.eq(opus_copied(mod), false) end)
    with_ffmpeg("", "ffmpeg version n8.0.1 Copyright\n", function(mod) t.eq(opus_copied(mod), true) end)
    with_ffmpeg("", "ffmpeg version N-120000-gabc Copyright\n", function(mod) t.eq(opus_copied(mod), true) end)
end)

local function with_hdr10plus(side_data, fn)
    local prev                = stub.subprocess
    streams[1].color_transfer = "smpte2084"
    stub.subprocess           = function(args)
        if args[1] == "ffprobe" and table.concat(args, " "):find("-show_frames", 1, true) then
            return { status = 0, stdout = json.encode({ frames = { { side_data_list = side_data } } }) }
        end
        return prev(args)
    end
    local ok, err = pcall(fn)
    stub.subprocess           = prev
    streams[1].color_transfer = nil
    if not ok then error(err, 0) end
end

local function dropped(changes)
    local _, _, report = build(ffmpeg, changes)
    local keys = {}
    for i, loss in ipairs(report.dropped) do keys[i] = loss.key end
    return keys
end

t.test("HDR10+ is listed as lost by encoders that drop it", function()
    with_hdr10plus({ { side_data_type = "Content light level metadata" }, { side_data_type = "HDR Dynamic Metadata SMPTE2094-40 (HDR10+)" } }, function()
        t.eq(dropped({}), { "loss_hdr10plus" }, "av1")
        t.eq(select(3, build(ffmpeg, {})).encoder, "av1")
        t.eq(dropped({ video_encoder = "aom_av1", quality = 32, preset = "5" }), {}, "aom_av1 keeps it")
        t.eq(dropped({ lossless_cut = true }), {}, "lossless copies it")
        t.eq(dropped({ tracks = "keep 1 video none" }), {}, "no video kept")
    end)
end)

t.test("HDR10 without HDR10+ loses nothing", function()
    with_hdr10plus({ { side_data_type = "Mastering display metadata" } }, function()
        t.eq(dropped({}), {})
    end)
end)

t.test("only PQ video is probed for HDR10+", function()
    local prev      = stub.subprocess
    local probed    = false
    stub.subprocess = function(args)
        if table.concat(args, " "):find("-show_frames", 1, true) then probed = true end
        return prev(args)
    end
    build(ffmpeg, {})
    stub.subprocess = prev
    t.eq(probed, false)
    t.eq(dropped({}), {})
end)

local function seeks(changes)
    local args, _, report = build(ffmpeg, changes)
    local ss              = {}
    for i, a in ipairs(args) do
        if a == "-ss" and args[i + 2] == "-i" then ss[#ss + 1] = args[i + 1] end
        if a == "-seek_timestamp" then ss[#ss + 1] = "abs" end
    end
    return { ss = table.concat(ss, " "), from = report.reads_from, to = report.reads_to }
end

t.test("the report says where the render reads the source from and to", function()
    t.eq(seeks({}), { ss = "abs 10", from = 10, to = 21 }, "accurate seeks to the keyframe")
    t.eq(seeks({ accurate_cut = false }), { ss = "abs 11", from = 11, to = 21 }, "fast seeks to Mark In")
    t.eq(seeks({ lossless_cut = true }), { ss = "abs 8", from = 8, to = 21 }, "lossless seeks to the keyframe before")
    t.eq(seeks({ mark_in = 0, mark_out = 5 }), { ss = "", from = 0, to = 5 }, "from the start reads from the start")
end)

local function starts_at(start, name, fn)
    local function fresh(text)
        local w = assert(io.open(input, "w"))
        w:write(text)
        w:close()
    end
    fresh(name)
    format.start_time, format.format_name = start, name
    local ok, err = pcall(fn)
    format.start_time, format.format_name = "0.000000", "matroska,webm"
    fresh("x")
    if not ok then error(err, 0) end
end

t.test("seeks are absolute when the source starts later, keyframes are found from Mark In", function()
    starts_at("1.500000", "flv", function()
        t.eq(seeks({}), { ss = "abs 12", from = 12, to = 22.5 }, "accurate")
        t.eq(seeks({ accurate_cut = false }), { ss = "abs 12.5", from = 12.5, to = 22.5 }, "fast")
        t.eq(seeks({ mark_in = 0, mark_out = 5 }), { ss = "", from = 1.5, to = 6.5 }, "from the start")
    end)
end)

t.test("a fast cut of a TS seeks to a keyframe, ffmpeg would lose the video before the next one", function()
    starts_at("0.000000", "mpegts", function()
        t.eq(seeks({ accurate_cut = false }), { ss = "abs 10", from = 10, to = 21 })
    end)
end)

t.test("mpv never moves mp4 to 0, so its marks already count the start", function()
    starts_at("1.500000", "mov,mp4,m4a,3gp,3g2,mj2", function()
        t.eq(seeks({}), { ss = "abs 10", from = 10, to = 21 }, "accurate")
        t.eq(seeks({ accurate_cut = false }), { ss = "abs 11", from = 11, to = 21 }, "fast")
        local args = build(ffmpeg, { mark_in = 0, mark_out = 5 })
        t.ok(table.concat(args, " "):find("-itsoffset 1.5 -i", 1, true), "without a seek ffmpeg would move it to 0")
    end)
end)

local function with_rates(rate, packets, fn)
    local prev, name = stub.subprocess, format.format_name
    streams[1].r_frame_rate, streams[1].time_base, format.duration = rate, "1/90000", "120"
    if packets then format.format_name = "mov,mp4,m4a,3gp,3g2,mj2" end
    stub.subprocess = function(args)
        if packets and args[1] == "ffprobe" and table.concat(args, " "):find("packet=pts_time ", 1, true) then return { status = 0, stdout = packets } end
        return prev(args)
    end
    local ok, err = pcall(fn)
    stub.subprocess, format.format_name = prev, name
    streams[1].r_frame_rate, streams[1].time_base, format.duration = nil, nil, nil
    if not ok then error(err, 0) end
end

local function timing(changes)
    local args, _, report = build(ffmpeg, changes)
    local base            = nil
    for i, a in ipairs(args) do
        if a == "-enc_time_base:v" then base = args[i + 1] end
    end
    return { base = base, vfr = report.vfr, frames = report.frames }
end

t.test("VFR sources keep their time base and count their frames", function()
    with_rates("60/1", "10.9\n11.0\n11.1\n11.3\n20.9\n21.0\n", function()
        t.eq(timing({ mark_in = 11, mark_out = 21 }), { base = "1/90000", vfr = true, frames = 4 })
        t.eq(timing({ fps_override = 30 }), { vfr = true }, "a set FPS makes it constant")
        t.eq(timing({ lossless_cut = true }), {}, "a lossless cut copies")
    end)
end)

t.test("a constant frame rate keeps ffmpeg's time base", function()
    with_rates("30000/1001", "11.0\n", function() t.eq(timing({}), { vfr = false }) end)
end)

t.test("MP4 subtitles become SRT in MKV", function()
    streams[4].codec_name = "mov_text"
    local args            = build(ffmpeg, {})
    streams[4].codec_name = "subrip"
    t.ok(table.concat(args, " "):find("-c:s:0 subrip", 1, true))
end)

t.test("an unknown start keeps relative seeks and reports nothing", function()
    format.start_time = nil
    local ok, err     = pcall(function()
        local got = seeks({})
        t.eq(got, { ss = "10" }, "no -seek_timestamp")
    end)
    format.start_time = "0.000000"
    if not ok then error(err, 0) end
end)
