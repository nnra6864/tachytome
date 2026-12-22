local t     = ...
local stub  = t.stub
local json  = require 'tests.json'
local paths = require 'src.paths'

if os.getenv("FFMPEG") ~= "1" then return end
local found = os.execute("command -v ffmpeg >/dev/null 2>&1 && command -v ffprobe >/dev/null 2>&1")
if found ~= 0 and found ~= true then return end

local dir = stub.tmp .. "/live"
os.execute("mkdir -p '" .. dir .. "'")

local function quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return "" end
    local text = f:read("*a")
    f:close()
    return text
end

local function exec(args)
    local parts = {}
    for i, a in ipairs(args) do parts[i] = quote(a) end
    local out  = dir .. "/stdout"
    local err  = dir .. "/stderr"
    local code = os.execute(table.concat(parts, " ") .. " </dev/null >" .. quote(out) .. " 2>" .. quote(err))
    return { status = (code == 0 or code == true) and 0 or 1, stdout = read(out), stderr = read(err) }
end

local subs = table.concat({
    "1", "00:00:00,500 --> 00:00:02,000", "first", "",
    "2", "00:00:03,000 --> 00:00:09,000", "runs past mark out", ""
}, "\n")
local srt = dir .. "/in.srt"
local f   = assert(io.open(srt, "w"))
f:write(subs)
f:close()

local input = dir .. "/in.mkv"
local made  = exec({
    "ffmpeg", "-y", "-v", "error",
    "-f", "lavfi", "-i", "testsrc=size=320x240:rate=25:duration=10",
    "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=10",
    "-f", "lavfi", "-i", "sine=frequency=880:sample_rate=48000:duration=10",
    "-i", srt,
    "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s",
    "-c:v", "libx264", "-preset", "ultrafast", "-g", "25", "-pix_fmt", "yuv420p",
    "-c:a", "aac", "-c:s", "srt",
    "-metadata:s:a:0", "title=Game", "-metadata:s:a:1", "title=Mic",
    input
})
t.test("live: the test clip is made", function() t.eq(made.status, 0, made.stderr) end)
if made.status ~= 0 then return end

local builder                = package.loaded["src.ffmpeg"]
package.loaded["src.ffmpeg"] = nil
stub.subprocess              = exec
local ffmpeg                 = require 'src.ffmpeg'
local extract                = require 'src.extract'

local mark_in, mark_out = 2.5, 6.5

local base = {
    mark_in           = mark_in,
    mark_out          = mark_out,
    video_encoder     = "av1",
    quality           = 50,
    preset            = "12",
    accurate_cut      = true,
    lossless_cut      = false,
    audio_encoder     = "copy",
    audio_bitrate     = "",
    tracks            = "",
    keyframe_interval = ""
}

local audio_only = { mka = true, opus = true, ogg = true, oga = true, m4a = true, mp3 = true, aac = true, flac = true, wav = true }
local with_subs  = { mkv = true, mp4 = true, webm = true, mov = true, m4v = true }

local function probe_out(path)
    local res = exec({ "ffprobe", "-v", "error", "-show_format", "-show_streams", "-of", "json", path })
    if res.status ~= 0 then return nil end
    return json.decode(res.stdout)
end

local function kinds(info)
    local out = { video = 0, audio = 0, subtitle = 0 }
    for _, s in ipairs(info.streams) do
        if out[s.codec_type] then out[s.codec_type] = out[s.codec_type] + 1 end
    end
    return out
end

local function sub_end(path)
    local res  = exec({ "ffprobe", "-v", "error", "-select_streams", "s:0", "-show_entries", "packet=pts_time,duration_time", "-of", "csv=p=0", path })
    local last = 0
    for line in res.stdout:gmatch("[^\r\n]+") do
        local pts, dur = line:match("^([%d%.]+),([%d%.]+)")
        if pts then last = math.max(last, tonumber(pts) + tonumber(dur)) end
    end
    return last
end

local function render(name, ext, changes, check)
    t.test("live: " .. name, function()
        local opts = {}
        for k, v in pairs(base) do opts[k] = v end
        for k, v in pairs(changes or {}) do opts[k] = v end
        local output    = dir .. "/" .. name .. "." .. ext
        local args, err = ffmpeg.build_args(opts, input, output)
        t.ok(args, "builds: " .. tostring(err))
        local res = exec(args)
        t.eq(res.status, 0, res.stderr)
        local info = probe_out(output)
        os.remove(output)
        t.ok(info, "ffprobe reads it")
        local length = tonumber(info.format.duration)
        local slack  = opts.accurate_cut and not opts.lossless_cut and 0.15 or 1.1
        local got    = kinds(info)
        t.ok(math.abs(length - (opts.mark_out - opts.mark_in)) <= slack, string.format("duration %.3f", length))
        t.eq(got.video, audio_only[ext] and 0 or 1, "video streams")
        t.ok(got.audio >= 1, "audio kept")
        if with_subs[ext] then t.eq(got.subtitle, 1, "subtitles kept") end
        if check then check(info, got, output, args) end
    end)
end

local no_av1 = { avi = true, flv = true, wmv = true, ts = true, mov = true, m4v = true }

local function fits(ext)
    if no_av1[ext] then return { video_encoder = "h264", quality = 30, preset = "ultrafast" } end
    return {}
end

for _, ext in ipairs(paths.containers) do
    render("accurate_" .. ext, ext, fits(ext))
end

render("fast_mkv", "mkv", { accurate_cut = false })
render("lossless_mkv", "mkv", { lossless_cut = true }, function(info)
    t.eq(info.streams[1].codec_name, "h264", "video copied")
end)
render("lossless_mp4", "mp4", { lossless_cut = true })
render("lossless_from_start", "mkv", { lossless_cut = true, mark_in = 0 })

render("both_tracks_mkv", "mkv", {}, function(_, got)
    t.eq(got.audio, 2, "both audio tracks")
end)

render("mix_mkv", "mkv", { tracks = "mix 1,2 \"Both\" at 1" }, function(info, got)
    t.eq(got.audio, 3, "the mix and both tracks")
    local first = nil
    for _, s in ipairs(info.streams) do
        if s.codec_type == "audio" and not first then first = s end
    end
    t.eq(first.tags and (first.tags.title or first.tags.TITLE), "Both")
end)

render("effects_mkv", "mkv", { effects = { { name = "fade", params = {} } } })
render("effects_lossless_mkv", "mkv", { effects = { { name = "fade", params = {} } }, lossless_cut = true }, function(info)
    t.ok(info.streams[1].codec_name ~= "h264", "effects re-encode a lossless cut")
end)

t.test("live: an MKV subtitle line ends at Mark Out", function()
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    local output = dir .. "/subs_end.mkv"
    local args   = ffmpeg.build_args(opts, input, output)
    if not table.concat(args, " "):find("-bsf:s", 1, true) then return end
    t.eq(exec(args).status, 0)
    local last = sub_end(output)
    os.remove(output)
    t.ok(last <= mark_out - mark_in + 0.05, string.format("last line ends at %.3f", last))
end)

local hdr_json = dir .. "/hdr10plus.json"
local hj       = assert(io.open(hdr_json, "w"))
hj:write([[{"JSONInfo":{"HDR10plusProfile":"B","Version":"1.0"},"SceneInfo":[{"BezierCurveData":{"Anchors":[100,200,300,400,500,600,700,800,900],"KneePointX":100,"KneePointY":100},"LuminanceParameters":{"AverageRGB":1000,"LuminanceDistributions":{"DistributionIndex":[1,5,10,25,50,75,90,95,99],"DistributionValues":[10,50,100,250,500,750,900,950,990]},"MaxScl":[4000,4000,4000]},"NumberOfWindows":1,"TargetedSystemDisplayMaximumLuminance":400,"SceneFrameIndex":0,"SceneId":0,"SequenceFrameIndex":0}],"SceneInfoSummary":{"SceneFirstFrameIndex":[0],"SceneFrameNumbers":[75]}}]])
hj:close()
local hdr_input = dir .. "/hdr10plus.mkv"
local hdr_made  = exec({
    "ffmpeg", "-y", "-v", "error",
    "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=25:duration=3",
    "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=3",
    "-pix_fmt", "yuv420p10le", "-c:v", "libx265",
    "-x265-params", "dhdr10-info=" .. hdr_json .. ":hdr10=1:colorprim=bt2020:transfer=smpte2084:colormatrix=bt2020nc:log-level=error",
    "-color_trc", "smpte2084", "-color_primaries", "bt2020", "-colorspace", "bt2020nc",
    "-c:a", "aac", hdr_input
})

local function keeps_hdr10plus(path)
    local res = exec({ "ffprobe", "-v", "error", "-select_streams", "v:0", "-read_intervals", "%+#1", "-show_frames", "-show_entries", "frame=side_data_list", "-of", "json", path })
    return res.stdout:find("HDR10+", 1, true) ~= nil
end

if hdr_made.status == 0 and keeps_hdr10plus(hdr_input) then
    local function hdr_opts(changes)
        local opts = {}
        for k, v in pairs(base) do opts[k] = v end
        opts.mark_in, opts.mark_out = 0.5, 2.5
        for k, v in pairs(changes) do opts[k] = v end
        return opts
    end

    t.test("live: SVT-AV1 lists HDR10+ as lost", function()
        local _, _, report = ffmpeg.build_args(hdr_opts({}), hdr_input, dir .. "/hdr_svt.mkv")
        t.eq(#report.dropped, 1)
    end)

    t.test("live: libaom keeps HDR10+ and loses nothing", function()
        local output            = dir .. "/hdr_aom.mkv"
        local args, _, report   = ffmpeg.build_args(hdr_opts({ video_encoder = "aom_av1", quality = 50, preset = "6" }), hdr_input, output)
        t.eq(#report.dropped, 0)
        t.eq(exec(args).status, 0)
        t.ok(keeps_hdr10plus(output), "HDR10+ in the output")
        os.remove(output)
    end)
end

local function write(path, text)
    local w = assert(io.open(path, "w"))
    w:write(text)
    w:close()
end

local cut_srt = dir .. "/cut.srt"
write(cut_srt, table.concat({
    "1", "00:00:01,000 --> 00:00:05,000", "spans Mark In", "",
    "2", "00:00:06,000 --> 00:00:07,000", "inside", "",
    "3", "00:00:10,500 --> 00:00:11,500", "near the end", ""
}, "\n"))
local chapters = dir .. "/chapters.txt"
write(chapters, ";FFMETADATA1\ntitle=Cut\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=4000\ntitle=One\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=4000\nEND=12000\ntitle=Two\n")
local font = dir .. "/font.ttf"
write(font, "not really a font")

local mkv_src  = dir .. "/cut_src.mkv"
local mkv_made = exec({
    "ffmpeg", "-y", "-v", "error",
    "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=25:duration=12",
    "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=12",
    "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=12",
    "-i", cut_srt, "-i", chapters,
    "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s", "-map_metadata", "4", "-map_chapters", "4",
    "-c:v", "libx264", "-preset", "veryfast", "-bf", "3", "-g", "50", "-pix_fmt", "yuv420p",
    "-c:a:0", "aac", "-c:a:1", "libopus", "-c:s", "srt",
    "-attach", font, "-metadata:s:t", "mimetype=application/x-truetype-font",
    "-metadata:s:a:0", "title=Game", "-metadata:s:a:1", "title=Mic",
    mkv_src
})

local function phone(path, rates, extra)
    local raw  = path .. ".raw.mp4"
    local args = { "ffmpeg", "-y", "-v", "error" }
    local pads = ""
    for i, rate in ipairs(rates) do
        for _, a in ipairs({ "-f", "lavfi", "-i", string.format("testsrc2=size=320x240:rate=%d:duration=4", rate) }) do args[#args + 1] = a end
        pads = pads .. string.format("[%d:v]", i - 1)
    end
    for _, a in ipairs({
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=" .. (4 * #rates),
        "-filter_complex", pads .. "concat=n=" .. #rates .. ":v=1:a=0,format=yuv420p[v]",
        "-map", "[v]", "-map", #rates .. ":a", "-fps_mode", "passthrough",
        "-c:v", "libx265", "-x265-params", "log-level=error:keyint=30", "-tag:v", "hvc1", "-c:a", "aac",
        raw
    }) do args[#args + 1] = a end
    local made = exec(args)
    if made.status ~= 0 then return made end
    args = { "ffmpeg", "-y", "-v", "error", "-display_rotation", "90", "-i", raw }
    for _, a in ipairs(extra.inputs or {}) do args[#args + 1] = a end
    for _, a in ipairs({ "-map", "0", "-c", "copy", "-metadata", "location=+44.8000+020.4000/", "-movflags", "use_metadata_tags" }) do args[#args + 1] = a end
    for _, a in ipairs(extra.args or {}) do args[#args + 1] = a end
    args[#args + 1] = path
    made = exec(args)
    os.remove(raw)
    return made
end

local timecode   = { args = { "-timecode", "01:00:00:00" } }
local phone_src  = dir .. "/cut_phone.mp4"
local vfr_src    = dir .. "/cut_vfr.mp4"
local lang_src   = dir .. "/cut_lang.mp4"
local srp_src    = dir .. "/cut_srp.mp4"
local phone_made = phone(phone_src, { 30, 30 }, timecode)
local vfr_made   = phone(vfr_src, { 30, 60 }, timecode)
local srp_made   = phone(srp_src, { 30, 30 }, { args = { "-timecode", "01:00:00:00", "-metadata:s:a:0", "language=srp" } })
local lang_made  = phone(lang_src, { 30, 30 }, {
    inputs = { "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=8", "-i", cut_srt },
    args   = { "-map", "1:a", "-map", "2:s", "-c:a:1", "aac", "-c:s", "mov_text", "-metadata:s:a:0", "language=srp", "-metadata:s:a:1", "language=fil", "-metadata:s:s:0", "language=srp" }
})

t.test("live: the cut only sources are made", function()
    t.eq(mkv_made.status, 0, mkv_made.stderr)
    t.eq(phone_made.status, 0, phone_made.stderr)
    t.eq(vfr_made.status, 0, vfr_made.stderr)
    t.eq(srp_made.status, 0, srp_made.stderr)
    t.eq(lang_made.status, 0, lang_made.stderr)
end)

local function lines(args)
    local res = exec(args)
    return res.status == 0 and res.stdout or ("failed: " .. res.stderr)
end

local function frames(path)
    return lines({ "ffmpeg", "-v", "error", "-i", path, "-map", "0:v?", "-map", "0:a?", "-map", "0:s?", "-c:v", "rawvideo", "-enc_time_base:v", "1/1000", "-c:a", "pcm_f32le", "-c:s", "copy", "-f", "framemd5", "-" })
end

local muxer_tags = { major_brand = true, minor_version = true, compatible_brands = true, vendor_id = true, encoder = true }

local function clean_tags(entry)
    local tags = {}
    for k, v in pairs(entry.tags or {}) do
        if not muxer_tags[k:lower()] then tags[k:lower()] = v end
    end
    entry.tags = tags
    return json.encode(entry)
end

local function layout(path, vfr)
    local res = exec({ "ffprobe", "-v", "error", "-show_entries", "format=duration:format_tags:stream=index,codec_type,codec_name,codec_tag_string,profile,width,height,pix_fmt,sample_rate,channels,channel_layout,r_frame_rate,avg_frame_rate,time_base,duration:stream_tags:stream_disposition:stream_side_data:chapter=start_time,end_time:chapter_tags", "-show_chapters", "-of", "json", path })
    if res.status ~= 0 then return "failed: " .. res.stderr end
    local info = json.decode(res.stdout)
    local out  = {}
    for _, s in ipairs(info.streams or {}) do
        if vfr then s.r_frame_rate, s.avg_frame_rate = nil, nil end
        if vfr and s.codec_tag_string == "tmcd" then s.time_base = nil end
        out[#out + 1] = clean_tags(s)
    end
    for _, c in ipairs(info.chapters or {}) do out[#out + 1] = clean_tags(c) end
    out[#out + 1] = clean_tags(info.format or {})
    return table.concat(out, "\n")
end

local function keyframes(path)
    local out = {}
    for line in lines({ "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "packet=pts_time,flags", "-of", "csv=p=0", path }):gmatch("[^\r\n]+") do
        local pts, flags = line:match("^(.-),(.*)$")
        if flags and flags:find("K", 1, true) then out[#out + 1] = pts end
    end
    return out
end

local function size(path)
    local f = io.open(path, "rb")
    if not f then return 0 end
    local n = f:seek("end")
    f:close()
    return n
end

local function swapped(args, from, to, output)
    local out = {}
    for i, a in ipairs(args) do out[i] = (a == from and args[i - 1] == "-i") and to or a end
    out[#out] = output
    return out
end

local function split(text)
    local out = {}
    for line in text:gmatch("[^\r\n]+") do out[#out + 1] = line end
    return out
end

local function same_text(got, want, label)
    if got == want then return end
    local a, b = split(got), split(want)
    local diff = {}
    for i = 1, math.max(#a, #b) do
        if a[i] ~= b[i] and #diff < 6 then diff[#diff + 1] = string.format("%d: %s | %s", i, tostring(a[i]), tostring(b[i])) end
    end
    error(label .. "\n    " .. table.concat(diff, "\n    "), 2)
end

local function contains(list, value)
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end

local function cut_case(name, src, ext, changes, small)
    t.test("live: a render from the extract matches the source, " .. name, function()
        local opts = {}
        for k, v in pairs(base) do opts[k] = v end
        opts.video_encoder, opts.quality, opts.preset = "h264", 30, "ultrafast"
        for k, v in pairs(changes) do opts[k] = v end
        local from_src            = dir .. "/" .. name .. "_src." .. ext
        local from_cut            = dir .. "/" .. name .. "_cut." .. ext
        local args, err, report   = ffmpeg.build_args(opts, src, from_src)
        t.ok(args, "builds: " .. tostring(err))
        local cut, why, detail = nil, nil, nil
        extract.run(src, report, dir .. "/" .. name .. "_extract", function(path, reason, stderr) cut, why, detail = path, reason, stderr end)
        t.ok(cut, "extracts: " .. tostring(why) .. " " .. tostring(detail))
        local first = keyframes(cut)[1]
        t.ok(contains(keyframes(src), first), "the first keyframe keeps its source pts " .. tostring(first))
        t.ok(tonumber(first) <= report.reads_from, "the extract starts at or before where the render reads")
        local res = exec(args)
        t.eq(res.status, 0, res.stderr)
        res = exec(swapped(args, src, cut, from_cut))
        t.eq(res.status, 0, res.stderr)
        same_text(layout(from_cut, report.vfr), layout(from_src, report.vfr), "same layout, tags, chapters and duration")
        same_text(frames(from_cut), frames(from_src), "same frames, samples and subtitles")
        if small ~= false then t.ok(size(cut) < size(src), "the extract is smaller") end
        os.remove(from_src)
        os.remove(from_cut)
        os.remove(cut)
    end)
end

local modes = {
    accurate = {},
    audio    = { audio_encoder = "aac" },
    fast     = { accurate_cut = false },
    lossless = { lossless_cut = true }
}

local plain_src  = dir .. "/no_default.mkv"
local plain_made = exec({ "ffmpeg", "-y", "-v", "error", "-i", mkv_src, "-map", "0", "-c", "copy", "-disposition:a", "0", plain_src })

local spans = {
    { name = "mkv",          src = mkv_src,   ext = "mkv", mark_in = 5.3, mark_out = 8.7 },
    { name = "mkv_keyframe", src = mkv_src,   ext = "mkv", mark_in = 4,   mark_out = 6 },
    { name = "mkv_start",    src = mkv_src,   ext = "mkv", mark_in = 0.3, mark_out = 3,    small = false },
    { name = "mkv_end",      src = mkv_src,   ext = "mkv", mark_in = 9,   mark_out = 11.9 },
    { name = "no_default",   src = plain_src, ext = "mkv", mark_in = 5.3, mark_out = 8.7 },
    { name = "phone",        src = phone_src, ext = "mkv", mark_in = 3.3, mark_out = 5.2 },
    { name = "phone_mp4",    src = phone_src, ext = "mp4", mark_in = 3.3, mark_out = 5.2 },
    { name = "phone_key",    src = phone_src, ext = "mp4", mark_in = 4,   mark_out = 5 },
    { name = "phone_start",  src = phone_src, ext = "mkv", mark_in = 0.2, mark_out = 2,    small = false },
    { name = "phone_end",    src = phone_src, ext = "mp4", mark_in = 6,   mark_out = 7.95 },
    { name = "lang",         src = lang_src,  ext = "mp4", mark_in = 4.2, mark_out = 6.5 },
    { name = "lang_mov",     src = lang_src,  ext = "mov", mark_in = 2.5, mark_out = 6.2 }
}

if mkv_made.status == 0 and plain_made.status == 0 and phone_made.status == 0 and lang_made.status == 0 then
    for _, span in ipairs(spans) do
        for mode, changes in pairs(modes) do
            local opts = { mark_in = span.mark_in, mark_out = span.mark_out }
            for k, v in pairs(changes) do opts[k] = v end
            cut_case(span.name .. "_" .. mode, span.src, span.ext, opts, span.small)
        end
    end
end

local function refused(name, src, made, want)
    if made.status ~= 0 then return end
    t.test("live: " .. name .. " is sent whole", function()
        local opts = {}
        for k, v in pairs(base) do opts[k] = v end
        opts.mark_in, opts.mark_out = 3.3, 5.2
        local _, _, report = ffmpeg.build_args(opts, src, dir .. "/refused.mkv")
        local got, why     = "unset", nil
        extract.run(src, report, dir .. "/refused_extract", function(path, reason) got, why = path, reason end)
        t.eq(got, nil)
        t.eq(why, want)
        t.eq(io.open(dir .. "/refused_extract.mov", "rb"), nil, "the extract is removed")
    end)
end

if vfr_made.status == 0 then
    local vfr_modes = { accurate = {}, fast = { accurate_cut = false } }
    for mode, changes in pairs(vfr_modes) do
        for _, ext in ipairs({ "mkv", "mp4" }) do
            local opts = { mark_in = 3.3, mark_out = 5.2 }
            for k, v in pairs(changes) do opts[k] = v end
            cut_case("vfr_" .. mode .. "_" .. ext, vfr_src, ext, opts)
        end
    end
end

local function times(path, from, to, base)
    local out = {}
    for pts in lines({ "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "packet=pts_time", "-of", "csv=p=0", path }):gmatch("[%d%.%-]+") do
        local at = tonumber(pts) - (base or 0)
        if at >= from - 0.0005 and at < to - 0.0005 then out[#out + 1] = at - from end
    end
    table.sort(out)
    return out
end

local function apart(a, b)
    local most = #a == #b and 0 or math.huge
    for i = 1, math.min(#a, #b) do most = math.max(most, math.abs(a[i] - b[i])) end
    return most
end

local function encode(src, changes, check)
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    opts.video_encoder, opts.quality, opts.preset = "h264", 30, "ultrafast"
    for k, v in pairs(changes) do opts[k] = v end
    local output            = dir .. "/check." .. (changes.ext or "mkv")
    local args, err, report = ffmpeg.build_args(opts, src, output)
    t.ok(args, "builds: " .. tostring(err))
    local res = exec(args)
    t.eq(res.status, 0, res.stderr)
    check(output, report)
    os.remove(output)
end

local vfr_mkv = dir .. "/vfr.mkv"
exec({ "ffmpeg", "-y", "-v", "error", "-i", vfr_src, "-map", "0:v", "-map", "0:a", "-c", "copy", vfr_mkv })
for _, src in ipairs({ vfr_src, vfr_mkv }) do
    for _, ext in ipairs({ "mkv", "mp4" }) do
        t.test("live: VFR frames keep their times, " .. src:match("%w+$") .. " to " .. ext, function()
            encode(src, { mark_in = 3, mark_out = 5, ext = ext }, function(output, report)
                local want = times(src, 3, 5)
                local off  = apart(times(output, 0, 9), want)
                t.ok(off < 0.002, "off by " .. off)
                t.eq(report.frames, #want, "progress counts the real frames")
            end)
        end)
    end
end

t.test("live: MP4 subtitles go into MKV as SRT", function()
    encode(lang_src, { mark_in = 4.2, mark_out = 7.5 }, function(output)
        local info = probe_out(output)
        t.eq(kinds(info).subtitle, 1)
        for _, s in ipairs(info.streams) do
            if s.codec_type == "subtitle" then t.eq(s.codec_name, "subrip") end
        end
        t.ok(lines({ "ffmpeg", "-v", "error", "-i", output, "-map", "0:s", "-f", "srt", "-" }):find("inside", 1, true), "text kept")
    end)
end)

local function pictures(path)
    local out = {}
    for line in lines({ "ffmpeg", "-v", "error", "-i", path, "-map", "0:v", "-fps_mode", "passthrough", "-f", "framemd5", "-" }):gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then out[#out + 1] = line:match("(%x+)$") end
    end
    return table.concat(out, "\n")
end

for _, ext in ipairs({ "ts", "mkv", "mp4" }) do
    local late = dir .. "/late." .. ext
    exec({ "ffmpeg", "-y", "-v", "error", "-i", mkv_src, "-map", "0:v", "-map", "0:a:0", "-c", "copy", "-output_ts_offset", "5", late })
    local info  = probe_out(late)
    local start = info and tonumber(info.format.start_time) or 0
    local shown = info and tonumber(info.streams[1].start_time) or 0
    local shift = shown - (ext == "mp4" and 0 or start)
    for _, mode in ipairs({ "accurate", "fast", "lossless" }) do
        local function marked(by)
            local opts = { mark_in = 5.32 + by, mark_out = 7.32 + by }
            for k, v in pairs(modes[mode]) do opts[k] = v end
            return opts
        end
        local cuts = {}
        t.test("live: a source that starts at 5 s is cut where it's marked, " .. mode .. " " .. ext, function()
            t.ok(start > 4.9, "starts late")
            for i, cut in ipairs({ { mkv_src, 0 }, { late, shift } }) do
                encode(cut[1], marked(cut[2]), function(output) cuts[i] = pictures(output) end)
            end
            same_text(cuts[2], cuts[1], "same frames")
        end)
    end
end

refused("a timecode track with a language mov can't store", srp_src, srp_made, "extract_tags")

package.loaded["src.ffmpeg"] = builder
stub.subprocess              = nil
os.execute("rm -rf " .. quote(dir))
