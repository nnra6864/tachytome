local t       = ...
local stub    = t.stub
local json    = require 'tests.json'
local cut_out = require 'src.cut_out'

if os.getenv("FFMPEG") ~= "1" then return end
local found = os.execute("command -v ffmpeg >/dev/null 2>&1 && command -v ffprobe >/dev/null 2>&1")
if found ~= 0 and found ~= true then return end

local dir = stub.tmp .. "/cut_out"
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

local function write(path, text)
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

local function exec(args)
    local parts = {}
    for i, a in ipairs(args) do parts[i] = quote(a) end
    local code = os.execute(table.concat(parts, " ") .. " </dev/null >" .. quote(dir .. "/stdout") .. " 2>" .. quote(dir .. "/stderr"))
    return { status = (code == 0 or code == true) and 0 or 1, stdout = read(dir .. "/stdout"), stderr = read(dir .. "/stderr") }
end

local length = 40
local events = {}
for s = 1, length - 1 do events[#events + 1] = string.format("%d\n00:00:%02d,200 --> 00:00:%02d,400\nline %d\n", s, s, s, s) end
local srt      = write(dir .. "/in.srt", table.concat(events, "\n"))
local chapters = write(dir .. "/chapters.txt", ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=10000\ntitle=One = 1; #a\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=10000\nEND=10200\ntitle=Gone\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=10200\nEND=40000\ntitle=Други/Два 👍🏿👍🏿👍🏿\n")

local function make(path, fps, extra)
    local args = {
        "ffmpeg", "-y", "-v", "error",
        "-f", "lavfi", "-i", string.format("testsrc2=size=320x240:rate=%d:duration=%d,drawbox=c=white:t=fill:enable='eq(mod(n,%d),0)'", fps, length, fps),
        "-f", "lavfi", "-i", string.format("aevalsrc='0.5*sin(2*PI*1000*t)*lt(mod(t,1),0.06)':s=48000:d=%d", length),
        "-i", srt, "-i", chapters,
        "-map", "0:v", "-map", "1:a", "-map", "1:a", "-map", "1:a", "-map", "2:s", "-map_metadata", "3", "-map_chapters", "3",
        "-pix_fmt", "yuv420p", "-c:v", "libx264", "-preset", "veryfast", "-g", "600", "-sc_threshold", "0", "-force_key_frames", "expr:gte(t,n_forced*2.4+0.52)",
        "-c:a:0", "aac", "-c:a:1", "libopus", "-c:a:2", "flac", "-metadata:s:a:0", "title=Game"
    }
    for _, a in ipairs(extra or {}) do args[#args + 1] = a end
    args[#args + 1] = path
    return exec(args)
end

local input = dir .. "/in.mkv"
local made  = make(input, 25, { "-bf", "3" })
t.test("live: the clip to cut parts out of is made", function() t.eq(made.status, 0, made.stderr) end)
if made.status ~= 0 then return end

local builder                = package.loaded["src.ffmpeg"]
package.loaded["src.ffmpeg"] = nil
stub.subprocess              = exec
local ffmpeg                 = require 'src.ffmpeg'

local cuts = {
    { from = 3.31, to = 4.77 }, { from = 6.333, to = 6.871 }, { from = 8.4, to = 11.52 }, { from = 13.257, to = 13.803 },
    { from = 15.2, to = 18.64 }, { from = 20.45, to = 20.79 }, { from = 22.111, to = 25.666 }, { from = 27.3, to = 27.85 },
    { from = 29.21, to = 32.43 }, { from = 34.5, to = 34.7 }
}

local base = {
    mark_in = 1.4, mark_out = 38.52, cut_outs = cuts, video_encoder = "h264", quality = 30, preset = "ultrafast",
    accurate_cut = true, lossless_cut = false, audio_encoder = "copy", audio_bitrate = "", tracks = "", keyframe_interval = ""
}

local function video_of(path)
    local res    = exec({ "ffmpeg", "-v", "error", "-copyts", "-i", path, "-map", "0:v:0", "-vf", "signalstats,metadata=mode=print:key=lavfi.signalstats.YMIN:file=-", "-fps_mode", "passthrough", "-f", "null", "-" })
    local times  = {}
    local flash  = {}
    for at, low in res.stdout:gmatch("pts_time:([%d%.%-]+)%s+lavfi%.signalstats%.YMIN=(%d+)") do
        times[#times + 1] = tonumber(at)
        if tonumber(low) > 200 and tonumber(at) - (flash[#flash] or -1) > 0.1 then flash[#flash + 1] = tonumber(at) end
    end
    return { times = times, flash = flash, errors = res.stderr }
end

local function beeps_of(path, track, last)
    local res = exec({ "ffmpeg", "-hide_banner", "-copyts", "-i", path, "-map", "0:a:" .. track, "-af", "silencedetect=noise=-20dB:d=0.15", "-f", "null", "-" })
    local out = {}
    for at in res.stderr:gmatch("silence_end: ([%d%.%-]+)") do
        if tonumber(at) < (last or math.huge) then out[#out + 1] = tonumber(at) end
    end
    return out
end

local source_beeps = { beeps_of(input, 0), beeps_of(input, 1), beeps_of(input, 2) }

local function kept_seconds(ranges, mark_in, mark_out)
    local out = {}
    for s = 1, length - 1 do
        local keep = s > mark_in and s < mark_out
        for _, r in ipairs(ranges) do
            if s >= r.from - 0.001 and s < r.to - 0.001 then keep = false end
        end
        if keep then out[#out + 1] = s end
    end
    return out
end

local function options(changes)
    local opts = {}
    for k, v in pairs(base) do opts[k] = v end
    for k, v in pairs(changes or {}) do opts[k] = v end
    return opts
end

local function probe_out(path)
    local res = exec({ "ffprobe", "-v", "error", "-show_format", "-show_streams", "-show_chapters", "-of", "json", path })
    return res.status == 0 and json.decode(res.stdout) or nil
end

local function check(name, ext, changes, limit, more)
    t.test("live: cut-outs, " .. name, function()
        local opts              = options(changes)
        local output            = dir .. "/" .. name:gsub("%W", "_") .. "." .. ext
        local src               = opts.src or input
        local args, err, report = ffmpeg.build_args(opts, src, output)
        t.ok(args, "builds: " .. tostring(err))
        local res = exec(args)
        t.eq(res.status, 0, res.stderr)
        t.ok(not res.stderr:find("on.monoton"), res.stderr)

        local video = video_of(output)
        local start = opts.lossless_cut and 0.52 or opts.mark_in
        local want  = kept_seconds(report.cut_outs, start, opts.mark_out)
        t.eq(#video.flash, #want, "white frames")
        local first = video.flash[1] - cut_out.moved(report.cut_outs, want[1])
        local worst = 0
        for i, s in ipairs(want) do worst = math.max(worst, math.abs(video.flash[i] - first - cut_out.moved(report.cut_outs, s))) end
        t.ok(worst <= 0.0021, string.format("video off by %.4f", worst))

        local gap = 0
        for i = 2, #video.times do
            if not opts.lossless_cut or video.times[i] < video.times[#video.times] - 0.2 then gap = math.max(gap, video.times[i] - video.times[i - 1]) end
        end

        t.ok(gap <= (opts.gap or 1 / 25) + 0.0021, string.format("longest frame %.4f", gap))
        if opts.lossless_cut then t.eq(video.errors, "", "decodes cleanly") end

        local info   = probe_out(output)
        local tracks = 0
        for _, s in ipairs(info.streams) do
            if s.codec_type == "audio" then tracks = tracks + 1 end
        end
        for k = 1, tracks do
            local beeps = beeps_of(output, k - 1, video.flash[#video.flash] + 0.3)
            t.eq(#beeps, #want, "beeps of track " .. k)
            local off = 0
            for i, s in ipairs(want) do
                local drift = (beeps[i] - source_beeps[opts.beeps and opts.beeps[k] or k][s]) - (video.flash[i] - s)
                off         = math.abs(drift) > math.abs(off) and drift or off
            end
            t.ok(math.abs(off) <= (limit or 0.012), string.format("track %d off by %.4f", k, off))
        end
        if more then more(info, report, output, args) end
        os.remove(output)
    end)
end

local function near(got, want, slack, label)
    t.ok(math.abs(got - want) <= slack, string.format("%s: %.3f, want %.3f", label, got, want))
end

check("accurate, audio copied", "mkv", nil, 0.045, function(info, report, output)
    near(tonumber(info.format.duration), report.duration, 0.1, "duration")
    local frames = tonumber(exec({ "ffprobe", "-v", "error", "-select_streams", "v:0", "-count_packets", "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", output }).stdout:match("%d+"))
    t.eq(report.frames, frames, "the frame count progress goes by")

    t.eq(#info.chapters, 2, "the chapter inside a cut-out is gone")
    t.eq(info.chapters[1].tags.title, "One = 1; #a")
    t.eq(info.chapters[2].tags.title, "Други/Два 👍🏿👍🏿👍🏿")
    near(tonumber(info.chapters[2].start_time), 8.4 - 1.46 - 0.538 - 1.4, 0.05, "chapter start")

    local subs = {}
    for at, text in exec({ "ffprobe", "-v", "error", "-select_streams", "s:0", "-show_entries", "packet=pts_time,duration_time", "-of", "csv=p=0", output }).stdout:gmatch("([%d%.]+),([%d%.]+)") do
        subs[#subs + 1] = { tonumber(at), tonumber(text) }
    end
    local want = {}
    for s = 2, 38 do
        local from, to = cut_out.moved(report.cut_outs, s + 0.2), math.min(cut_out.moved(report.cut_outs, s + 0.4), cut_out.moved(report.cut_outs, 38.52))
        if to - from > 0.001 then want[#want + 1] = { from - 1.4, to - from } end
    end
    t.eq(#subs, #want, "subtitle lines")
    for i, w in ipairs(want) do
        near(subs[i][1], w[1], 0.03, "line " .. i)
        near(subs[i][2], w[2], 0.03, "length of line " .. i)
    end
end)
check("accurate, audio encoded", "mkv", { audio_encoder = "flac" }, 0.002)
check("accurate mp4", "mp4", { tracks = "drop 3" }, 0.012)
check("fast", "mkv", { accurate_cut = false }, 0.045)
check("another frame rate", "mkv", { fps_override = "50", gap = 1 / 50 }, 0.055)
check("mixed tracks", "mkv", { tracks = "mix 1,3 \"Both\" at 1", beeps = { 1, 1, 2, 3 } }, 0.045)
check("lossless", "mkv", { lossless_cut = true }, 0.045, function(info, report)
    t.eq(info.streams[1].codec_name, "h264")
    t.ok(#report.skipped > 0, "some are too short")
    t.ok(#report.cut_outs > 0, "some aren't")
end)
check("lossless mp4", "mp4", { lossless_cut = true, tracks = "drop 3" }, 0.012)


local many = {}
for i = 1, 60 do many[i] = { from = 1.5 + i * 0.6, to = 1.5 + i * 0.6 + 0.07 } end
check("sixty of them", "mkv", { cut_outs = many }, 0.045)

local effect = { { name = "fade", params = {}, lines = { "brightness 0@start 0.1@1 0@end" } } }
check("effects", "mkv", { effects = effect }, 0.045)

local ts      = dir .. "/in.ts"
local ts_made = exec({ "ffmpeg", "-y", "-v", "error", "-i", input, "-map", "0:v", "-map", "0:a:0", "-c", "copy", ts })
t.test("live: the MPEG-TS clip is made", function() t.eq(ts_made.status, 0, ts_made.stderr) end)
check("MPEG-TS", "mkv", { src = ts, audio_encoder = "flac" }, 0.03)

t.test("live: a cut-out too short for a lossless cut changes nothing", function()
    local output          = dir .. "/short.mkv"
    local opts            = options({ lossless_cut = true })
    opts.cut_outs         = { { from = 6.3, to = 7.6 }, { from = 20.4, to = 22 } }
    local args, _, report = ffmpeg.build_args(opts, input, output)
    opts.cut_outs         = nil
    t.eq(args, (ffmpeg.build_args(opts, input, output)))
    t.eq(#report.skipped, 2)
    t.eq(report.cut_outs, nil)
end)

t.test("live: cut-outs at the marks move them, everything cut out is an error", function()
    local output  = dir .. "/marks.mkv"
    local opts    = options()
    opts.cut_outs = { { from = 0, to = 4 }, { from = 4, to = 5 }, { from = 30, to = 39 }, { from = 31, to = 32 } }
    local args    = ffmpeg.build_args(opts, input, output)
    opts.cut_outs, opts.mark_in, opts.mark_out = nil, 5, 30
    t.eq(args, (ffmpeg.build_args(opts, input, output)))
    opts.cut_outs = { { from = 0, to = 20 }, { from = 19, to = 40 } }
    local none, err = ffmpeg.build_args(opts, input, output)
    t.eq(none, nil)
    t.ok(err:find("cut out", 1, true), err)
    opts.cut_outs = { { from = 10, to = 20, off = true } }
    local off     = ffmpeg.build_args(opts, input, output)
    opts.cut_outs = nil
    t.eq(off, (ffmpeg.build_args(opts, input, output)), "one that's off")
end)

t.test("live: a device renders the same from its part of the source", function()
    local extract         = require 'src.extract'
    local output          = dir .. "/from_source.mkv"
    local args, _, report = ffmpeg.build_args(options({ mark_in = 12, mark_out = 30 }), input, output)
    local part            = nil
    extract.run(input, report, dir .. "/part", function(path) part = path end)
    t.ok(part, "extracts")
    local function frames(list, out)
        t.eq(exec(list).status, 0)
        local res = exec({ "ffmpeg", "-v", "error", "-i", out, "-map", "0:v", "-map", "0:a", "-f", "framemd5", "-" })
        return res.stdout
    end
    local want = frames(args, output)
    local other = {}
    for i, a in ipairs(args) do other[i] = a == input and part or a end
    other[#other] = dir .. "/from_part.mkv"
    t.ok(#want > 1000)
    t.ok(frames(other, other[#other]) == want, "same frames and samples")
end)

package.loaded["src.ffmpeg"] = builder
stub.subprocess              = nil
