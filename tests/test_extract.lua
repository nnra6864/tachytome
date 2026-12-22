local t       = ...
local stub    = t.stub
local extract = require 'src.extract'
local json    = require 'tests.json'

local mkv = {
    format     = "matroska,webm",
    start      = 0,
    reads_from = 10,
    reads_to   = 21,
    streams    = {
        { type = "video",      time_base = "1/1000" },
        { type = "audio",      time_base = "1/1000" },
        { type = "subtitle",   time_base = "1/1000" },
        { type = "attachment", time_base = "1/90000" }
    }
}

local mp4 = {
    format     = "mov,mp4,m4a,3gp,3g2,mj2",
    start      = 0,
    reads_from = 3,
    reads_to   = 5.2,
    streams    = {
        { type = "video", time_base = "1/15360" },
        { type = "audio", time_base = "1/48000" },
        { type = "cover", time_base = "1/90000" }
    }
}

local function with(report, changes)
    local out = {}
    for k, v in pairs(report) do out[k] = v end
    for k, v in pairs(changes) do out[k] = v end
    return out
end

local copy = { "-c", "copy", "-copyts", "-copypriorss", "1", "-avoid_negative_ts", "disabled", "-map_metadata", "0", "-map_chapters", "0", "-disposition:0", "+0" }
local mov  = { "-movflags", "use_metadata_tags", "-write_tmcd", "0", "-write_btrt", "0" }

local function join(...)
    local out = {}
    for _, list in ipairs({ ... }) do
        for _, v in ipairs(list) do out[#out + 1] = v end
    end
    return out
end

t.test("an MKV extract seeks where the render does and keeps every stream and timestamp", function()
    local args, output = extract.args("/v/in.mkv", mkv, "/tmp/cut")
    t.eq(output, "/tmp/cut.mkv")
    t.eq(args, join(
        { "ffmpeg", "-y", "-hide_banner", "-v", "error", "-seek_timestamp", "1", "-ss", "10", "-i", "/v/in.mkv", "-map", "0", "-to", "22" },
        copy,
        { "-f", "matroska", "/tmp/cut.mkv" }
    ))
end)

t.test("a render from the start extracts from the start", function()
    local args = extract.args("/v/in.mkv", with(mkv, { start = 1.4, reads_from = 1.4, reads_to = 6.4 }), "/tmp/cut")
    t.eq(args, join(
        { "ffmpeg", "-y", "-hide_banner", "-v", "error", "-i", "/v/in.mkv", "-map", "0", "-to", "7.4" },
        copy,
        { "-f", "matroska", "/tmp/cut.mkv" }
    ))
end)

t.test("an MP4 extract takes video from the seek and the rest whole", function()
    local args, output = extract.args("/v/in.mp4", mp4, "/tmp/cut")
    t.eq(output, "/tmp/cut.mp4")
    t.eq(args, join(
        { "ffmpeg", "-y", "-hide_banner", "-v", "error", "-seek_timestamp", "1", "-ss", "3", "-i", "/v/in.mp4", "-i", "/v/in.mp4" },
        { "-map", "0:0", "-map", "1:1", "-map", "1:2", "-to", "6.2" },
        copy, mov,
        { "-f", "mp4", "/tmp/cut.mp4" }
    ))
end)

t.test("a timecode or other data track makes the extract a MOV", function()
    local streams = { mp4.streams[1], mp4.streams[2], { type = "data", time_base = "1/30" } }
    local args, output = extract.args("/v/in.mp4", with(mp4, { streams = streams }), "/tmp/cut")
    t.eq(output, "/tmp/cut.mov")
    t.eq(args[#args - 1], "mov")
end)

t.test("a growing download extracts from its file", function()
    local args = extract.args("appending:///v/in.mkv", mkv, "/tmp/cut")
    t.eq(args[11], "/v/in.mkv")
end)

t.test("sources an extract can't keep exactly are refused with a reason", function()
    t.eq({ extract.args("https://host/v.mkv", mkv, "/tmp/cut") }, { nil, "extract_url" })
    t.eq({ extract.args("/v/in.mkv", with(mkv, { start = false }), "/tmp/cut") }, { nil, "extract_start" })
    t.eq({ extract.args("/v/in.ts", with(mkv, { format = "mpegts" }), "/tmp/cut") }, { nil, "extract_container" })
    t.eq({ extract.args("/v/in.mkv", with(mkv, { streams = {} }), "/tmp/cut") }, { nil, "extract_streams" })
    local fine = { { type = "video", time_base = "1/1000000" } }
    t.eq({ extract.args("/v/in.mkv", with(mkv, { streams = fine }), "/tmp/cut") }, { nil, "extract_time_base" })
end)

local function probed(streams, tags)
    return { status = 0, stdout = json.encode({ streams = streams, format = { tags = tags or {} } }) }
end

local source_streams = {
    { codec_type = "video", codec_name = "h264", extradata_hash = "a", r_frame_rate = "25/1", avg_frame_rate = "25/1", tags = { language = "und" }, disposition = { default = 1 } },
    { codec_type = "audio", codec_name = "aac", extradata_hash = "b", initial_padding = 1024, tags = { language = "srp", DURATION = "1" } }
}

local function run(extract_streams, ffmpeg_status)
    local calls     = {}
    stub.subprocess = function(args)
        calls[#calls + 1] = args[1]
        if args[1] == "ffmpeg" then return { status = ffmpeg_status or 0, stdout = "", stderr = "boom" } end
        if args[#args] == "/v/in.mkv" then return probed(source_streams, { title = "Cut", encoder = "a" }) end
        return probed(extract_streams, { title = "Cut", encoder = "b" })
    end
    local got = nil
    extract.run("/v/in.mkv", mkv, stub.tmp .. "/cut", function(...) got = { ... } end)
    stub.subprocess = nil
    return got, calls
end

local function changed(index, field, value)
    local out = json.decode(json.encode(source_streams))
    out[index][field] = value
    return out
end

t.test("the runner hands over the extract when ffprobe sees the same streams", function()
    local same       = changed(1, "tags", { DURATION = "9" })
    same[2].tags     = { language = "srp", DURATION = "2" }
    local got, calls = run(same)
    t.eq(got, { stub.tmp .. "/cut.mkv" })
    t.eq(calls, { "ffmpeg", "ffprobe", "ffprobe" })
end)

t.test("the runner refuses an extract that changed what the render uses", function()
    t.eq(run(changed(1, "r_frame_rate", "50/1")), { nil, "extract_frame_rate" })
    t.eq(run(changed(2, "initial_padding", 0)), { nil, "extract_audio_delay" })
    t.eq(run(changed(2, "tags", { language = "eng" })), { nil, "extract_tags" })
    t.eq(run(changed(2, "extradata_hash", "c")), { nil, "extract_streams" })
    t.eq(run({ source_streams[1] }), { nil, "extract_streams" })
    t.eq(run(source_streams, 1), { nil, "extract_failed", "boom" })
end)
