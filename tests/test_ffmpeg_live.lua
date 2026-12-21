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

package.loaded["src.ffmpeg"] = builder
stub.subprocess              = nil
os.execute("rm -rf " .. quote(dir))
