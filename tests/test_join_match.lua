local t          = ...
local stub       = t.stub
local utils      = require 'mp.utils'
local json       = require 'tests.json'
local join_match = require 'src.join_match'

local function track(from, count, step, start, still)
    local out = {}
    for i = 0, count - 1 do
        out[#out + 1] = { t = (start or 0) + i * step, id = still and "3:same" or tostring(from + i) }
    end
    return out
end

local function near(got, want, label)
    t.ok(got and math.abs(got - want) < 1e-6, string.format("%s: %s, want %s", label or "shift", tostring(got), want))
end

local function opts(changes)
    local out = { video = 0, expected = 6, whole = false, from_start = false }
    for k, v in pairs(changes or {}) do out[k] = v end
    return out
end

local function with_files(files, fn)
    local file_info = utils.file_info
    local probed    = {}
    utils.file_info = function(path)
        local f = files[path]
        return f and { is_file = true, is_dir = false, size = f.size or 1, mtime = f.mtime } or nil
    end
    stub.subprocess = function(args)
        if args[1] ~= "ffprobe" then return end
        local path          = args[#args]
        probed[#probed + 1] = path
        if files[path].broken then return { status = 1, stdout = "", stderr = "" } end
        local info = { format = { duration = tostring(files[path].duration), start_time = "0.000000" }, streams = { { index = 0, codec_type = "video", codec_name = "hevc" } } }
        return { status = 0, stdout = json.encode(info), stderr = "" }
    end
    local ok, err   = pcall(fn, probed)
    utils.file_info = file_info
    stub.subprocess = nil
    if not ok then error(err, 0) end
end

local function names(clips)
    local out = {}
    for i, c in ipairs(clips) do out[i] = c.file end
    return out
end

t.test("the end of a clip that starts the next one is their overlap", function()
    local found = join_match.match({ [0] = track(50, 50, 0.1, 5) }, { [0] = track(60, 90, 0.1) }, opts())
    near(found.shift, 6)
    t.eq(found.tracks[0].count, 40)
    t.eq(found.inside, nil)
end)

t.test("one equal packet isn't an overlap, all of them have to match", function()
    local tail = track(50, 50, 0.1, 5)
    tail[45].id = "other"
    t.eq(join_match.match({ [0] = tail }, { [0] = track(60, 90, 0.1) }, opts()), nil)
    t.eq(join_match.match({ [0] = track(50, 50, 0.1, 5) }, { [0] = track(200, 90, 0.1) }, opts()), nil)
    t.eq(join_match.match({}, {}, opts()), nil)
end)

t.test("a still picture overlaps where the file times say", function()
    local found = join_match.match({ [0] = track(0, 100, 0.1, 0, true) }, { [0] = track(0, 100, 0.1, 0, true) }, opts())
    near(found.shift, 6)
    t.eq(found.tracks[0].count, 40)
end)

t.test("audio has its own shift when it's a packet off", function()
    local tail  = { [0] = track(50, 50, 0.1, 5), [1] = track(250, 250, 0.02, 4.98), [2] = track(0, 250, 0.02, 4.99, true) }
    local head  = { [0] = track(60, 90, 0.1), [1] = track(300, 450, 0.02), [2] = track(0, 450, 0.02, 0, true) }
    local found = join_match.match(tail, head, opts())
    near(found.tracks[0].shift, 6)
    near(found.tracks[1].shift, 5.98)
    t.eq(found.tracks[1].count, 200)
    t.ok(math.abs(found.tracks[2].shift - 6) < 0.011, "silence takes the closest")
end)

t.test("video that matches with other audio isn't an overlap", function()
    local tail = { [0] = track(50, 50, 0.1, 5), [1] = track(250, 250, 0.02, 5) }
    t.eq(join_match.match(tail, { [0] = track(60, 90, 0.1), [1] = track(900, 450, 0.02) }, opts()), nil)
    t.eq(join_match.match(tail, { [0] = track(60, 90, 0.1) }, opts()), nil)
end)

t.test("a track with nothing in the overlap moves with the video", function()
    local tail  = { [0] = track(50, 50, 0.1, 5), [1] = track(1, 1, 1, 5) }
    local found = join_match.match(tail, { [0] = track(60, 90, 0.1), [1] = track(7, 1, 1, 4.5) }, opts())
    t.eq(found.tracks[1].count, 0)
    near(found.tracks[1].shift, 6)
end)

t.test("a clip that's all in the other one is inside it", function()
    local tail = { [0] = track(50, 50, 0.1, 5) }
    t.eq(join_match.match(tail, { [0] = track(60, 20, 0.1) }, opts({ whole = true })).inside, "second")
    t.eq(join_match.match(tail, { [0] = track(60, 40, 0.1) }, opts({ whole = true })).inside, "second")
    t.eq(join_match.match(tail, { [0] = track(60, 20, 0.1) }, opts()), nil, "only part of the clip was read")
    local same = { [0] = track(0, 50, 0.1) }
    t.eq(join_match.match(same, { [0] = track(0, 90, 0.1) }, opts({ expected = 0, from_start = true })).inside, "first")
end)

t.test("packets are read per track with times from the clip's start", function()
    local raw = "0,1.400000,1.400000,302129,CRC32:f682c8af\n1,1.420000,1.420000,3,CRC32:8abe71cf,\n0,N/A,1.500000,20,CRC32:f86ec32f\n"
    local got = join_match.parse_packets(raw, 1.4)
    t.eq(#got[0], 2)
    t.eq(got[0][1].id, "302129:f682c8af")
    near(got[0][1].t, 0)
    near(got[0][2].t, 0.1)
    near(got[1][1].t, 0.02)
    t.eq(join_match.parse_packets(nil), {})
end)

t.test("clips join when every track has the same format", function()
    local function clip(video, audio)
        local v = { index = 0, codec_type = "video", codec_name = "hevc", width = 2560, height = 1440, pix_fmt = "yuv420p10le", extradata_hash = "CRC32:1" }
        local a = { index = 1, codec_type = "audio", codec_name = "opus", sample_rate = "48000", channels = 2, extradata_hash = "CRC32:2" }
        for k, val in pairs(video or {}) do v[k] = val end
        for k, val in pairs(audio or {}) do a[k] = val end
        return { video = 0, streams = { v, a } }
    end
    t.ok(join_match.same_format(clip(), clip()), "the same")
    t.ok(not join_match.same_format(clip(), clip({ height = 1080 })), "size")
    t.ok(not join_match.same_format(clip(), clip({ extradata_hash = "CRC32:3" })), "header")
    t.ok(not join_match.same_format(clip(), clip(nil, { channels = 1 })), "channels")
    t.ok(not join_match.same_format(clip({ time_base = "1/1000" }), clip({ time_base = "1/16000" })), "time base")
    local less      = clip()
    less.streams[2] = nil
    t.ok(not join_match.same_format(clip(), less), "track count")
    local sound = { streams = { clip().streams[2] } }
    t.ok(not join_match.same_format(sound, sound), "no video")
end)

t.test("nearby clips are found through the ones between them", function()
    local files = {
        ["/c/now.mkv"]   = { mtime = 1000, duration = 100 },
        ["/c/next.mkv"]  = { mtime = 1150, duration = 100 },
        ["/c/chain.mkv"] = { mtime = 1300, duration = 100 },
        ["/c/long.mkv"]  = { mtime = 5000, duration = 3900 },
        ["/c/later.mkv"] = { mtime = 9000, duration = 100 },
        ["/c/old.mkv"]   = { mtime = 839, duration = 100 },
        ["/c/prev.mkv"]  = { mtime = 840, duration = 1 },
        ["/c/bad.mkv"]   = { mtime = 1001, broken = true }
    }
    with_files(files, function(probed)
        local list = { "/c/later.mkv", "/c/bad.mkv", "/c/chain.mkv", "/c/old.mkv", "/c/next.mkv", "/c/now.mkv", "/c/long.mkv", "/c/prev.mkv", "https://a.b/c.mkv", "/c/gone.mkv" }
        t.eq(names(join_match.nearby("/c/now.mkv", list)), { "/c/old.mkv", "/c/prev.mkv", "/c/now.mkv", "/c/next.mkv", "/c/long.mkv", "/c/chain.mkv" })
        t.eq(#probed, 8, "each file is asked once")
    end)
end)

t.test("files that ended too early aren't even asked for their duration", function()
    with_files({ ["/d/now.mkv"] = { mtime = 1000, duration = 100 }, ["/d/old.mkv"] = { mtime = 839, duration = 100 } }, function(probed)
        t.eq(names(join_match.nearby("/d/now.mkv", { "/d/old.mkv", "/d/now.mkv" })), { "/d/now.mkv" })
        t.eq(probed, { "/d/now.mkv" })
        t.eq(join_match.nearby("/d/gone.mkv", { "/d/now.mkv" }), {})
    end)
end)
