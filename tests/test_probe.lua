local t     = ...
local stub  = t.stub
local probe = require 'src.probe'

local dir = stub.tmp .. "/probe"
os.execute("mkdir -p '" .. dir .. "'")

local function touch(name, text)
    local path = dir .. "/" .. name
    local f    = assert(io.open(path, "w"))
    f:write(text or "x")
    f:close()
    return path
end

local function ffprobe(reply, start)
    local calls     = {}
    stub.subprocess = function(args)
        if args[1] ~= "ffprobe" then return end
        if table.concat(args, " "):find("format=format_name,start_time", 1, true) then return { status = 0, stdout = start or "{}", stderr = "" } end
        calls[#calls + 1] = args
        local out = type(reply) == "function" and reply(args, #calls) or reply
        if not out then return { status = 1, stdout = "", stderr = "" } end
        return { status = 0, stdout = out, stderr = "" }
    end
    return calls
end

local function arg_after(args, flag)
    for i, v in ipairs(args) do
        if v == flag then return args[i + 1] end
    end
end

local packets = "0.000000,K__\n1.001000,___\n2.002000,K__\n4.004000,K__\n5.005000,___\n"

t.test("the nearest keyframe is the last one at or before the mark", function()
    local file  = touch("near.mkv")
    local calls = ffprobe(packets)
    t.eq(probe.nearest_keyframe_at_or_before(file, 3), 2.002)
    t.eq(probe.nearest_keyframe_at_or_before(file, 4.0042), 4.004)
    t.eq(probe.nearest_keyframe_at_or_before(file, 2.0), 0)
    t.eq(calls[1][#calls[1]], file)
    t.eq(arg_after(calls[1], "-read_intervals"), "0.000%3.100")
    t.eq(arg_after(calls[1], "-select_streams"), "v:0")
    stub.subprocess = nil
end)

t.test("keyframe times count from where mpv starts the file", function()
    local late  = '{"format":{"format_name":"mpegts","start_time":"1.400000"}}'
    local calls = ffprobe("1.400000,K__\n3.402000,K__\n5.404000,K__\n", late)
    t.ok(math.abs(probe.nearest_keyframe_at_or_before(touch("late.ts"), 3) - 2.002) < 1e-9, "relative")
    t.eq(arg_after(calls[1], "-read_intervals"), "1.400%4.500")
    ffprobe("3.402000,3.300000,K__\n", late)
    t.ok(math.abs(probe.keyframe_dts(dir .. "/late.ts", 2.002) - 1.9) < 1e-9, "dts")
    ffprobe(packets, '{"format":{"format_name":"mov,mp4,m4a,3gp,3g2,mj2","start_time":"1.400000"}}')
    t.eq(probe.nearest_keyframe_at_or_before(touch("late.mp4"), 3), 2.002, "mpv keeps an mp4's own times")
    ffprobe(packets, late)
    local playing = touch("playing.ts")
    stub.props    = { path = playing, ["demuxer-start-time"] = 1.001 }
    t.ok(math.abs(probe.nearest_keyframe_at_or_before(playing, 2) - 1.001) < 1e-9, "mpv's own start wins")
    stub.props      = {}
    stub.subprocess = nil
end)

t.test("frames are counted from Mark In up to Mark Out", function()
    local file = touch("frames.mkv")
    ffprobe("0.9\n1.0\n1.033\n1.05\n1.1\n2.0\n")
    local count, gap = probe.frames(file, 1, 2)
    t.eq(count, 4)
    t.ok(math.abs(gap - 0.017) < 1e-9, "shortest gap")
    stub.subprocess = nil
end)

t.test("keyframes are cached per file until the file changes", function()
    local file  = touch("cache.mkv")
    local calls = ffprobe(packets)
    probe.nearest_keyframe_at_or_before(file, 3)
    probe.nearest_keyframe_at_or_before(file, 3)
    t.eq(#calls, 1)
    touch("cache.mkv", "longer now")
    t.eq(probe.nearest_keyframe_at_or_before(file, 3), 2.002)
    t.eq(#calls, 2)
    stub.subprocess = nil
end)

t.test("the search widens back to the start when there's no keyframe near", function()
    local file  = touch("wide.mkv")
    local calls = ffprobe(function(_, n) return n == 3 and "12.000000,K__\n" or "250.000000,___\n" end)
    t.eq(probe.nearest_keyframe_at_or_before(file, 300), 12)
    t.eq(arg_after(calls[1], "-read_intervals"), "240.000%300.100")
    t.eq(arg_after(calls[2], "-read_intervals"), "60.000%300.100")
    t.eq(arg_after(calls[3], "-read_intervals"), "0.000%300.100")
    stub.subprocess = nil
end)

t.test("a missing file or a failing ffprobe gives no keyframe", function()
    ffprobe(nil)
    t.eq(probe.nearest_keyframe_at_or_before(dir .. "/missing.mkv", 3), nil)
    t.eq(probe.nearest_keyframe_at_or_before(touch("fail.mkv"), 3), nil)
    t.eq(probe.resolve_mark_in(3, true, dir .. "/fail.mkv"), 3)
    stub.subprocess = nil
end)

t.test("only lossless cuts move the mark to a keyframe", function()
    local file = touch("mark.mkv")
    ffprobe(packets)
    t.eq(probe.resolve_mark_in(3, false, file), 3)
    t.eq(probe.resolve_mark_in(3, true, nil), 3)
    t.eq(probe.resolve_mark_in(3, true, file), 2.002)
    stub.subprocess = nil
end)

t.test("the keyframe interval is the widest gap between keyframes", function()
    local file  = touch("interval.mkv")
    local calls = ffprobe(packets)
    t.eq(probe.peek_keyframe_interval(file), nil)
    t.ok(math.abs(probe.get_keyframe_interval(file) - 2.002) < 1e-9, "widest gap")
    local interval, known = probe.peek_keyframe_interval(file)
    t.ok(math.abs(interval - 2.002) < 1e-9 and known, "cached")
    probe.get_keyframe_interval(file)
    t.eq(#calls, 1)
    stub.subprocess = nil
end)

t.test("keyframe_dts reads the dts of the keyframe at that time", function()
    local file = touch("dts.mkv")
    ffprobe("1.999000,1.950000,___\n2.002000,1.968000,K__\n")
    t.eq(probe.keyframe_dts(file, 2.002), 1.968)
    t.eq(probe.keyframe_dts(file, 1.999), nil)
    stub.subprocess = nil
end)

t.test("a URL is probed with the headers mpv sent and never stat'ed as a file", function()
    local url   = "https://example.com/v.mp4"
    local calls = ffprobe(packets)
    stub.props  = { path = url, ["http-header-fields"] = { "Cookie: a=1" }, ["user-agent"] = "UA" }
    t.eq(probe.nearest_keyframe_at_or_before(url, 3), 2.002)
    t.eq(calls[1][#calls[1]], url)
    t.eq(arg_after(calls[1], "-headers"), "Cookie: a=1\r\n")
    t.eq(arg_after(calls[1], "-user_agent"), "UA")
    stub.props      = {}
    stub.subprocess = nil
end)

t.test("async runs probes in the background and hands back the result", function()
    local file  = touch("async.mkv")
    local calls = ffprobe(packets)
    local got   = nil
    stub.defer  = true
    probe.async(function() return probe.nearest_keyframe_at_or_before(file, 3), "more" end, function(a, b) got = { a, b } end)
    t.eq(got, nil)
    stub.flush()
    stub.defer = false
    t.eq(got, { 2.002, "more" })
    t.eq(#calls, 1)
    stub.subprocess = nil
end)

t.test("async reports an error instead of hanging", function()
    local got, err = "unset", nil
    probe.async(function() error("boom") end, function(a, b) got, err = a, b end)
    t.eq(got, nil)
    t.ok(err:find("boom", 1, true), "error passed on")
end)

t.test("background keyframe probes cache what they find and tell listeners", function()
    local file  = touch("bg.mkv")
    local calls = ffprobe(packets)
    local heard = 0
    probe.listen_keyframes("test", function() heard = heard + 1 end)
    stub.defer = true
    t.eq({ probe.peek_mark_in(3, true, file) }, { 3, true })
    t.eq({ probe.peek_mark_in(3, true, file) }, { 3, true })
    stub.flush()
    stub.defer = false
    t.eq(#calls, 1)
    t.eq(heard, 1)
    t.eq({ probe.peek_mark_in(3, true, file) }, { 2.002, false })
    t.eq({ probe.peek_mark_in(3, false, file) }, { 3, false })
    probe.listen_keyframes("test", nil)
    stub.subprocess = nil
end)

t.test("the creation time comes from the file's tags", function()
    local file  = touch("created.mkv")
    local calls = ffprobe("2024-05-01T10:00:00.000000Z\n")
    t.eq(probe.get_creation_time(file), "2024-05-01T10:00:00.000000Z")
    t.eq(arg_after(calls[1], "-show_entries"), "format_tags=creation_time")
    stub.subprocess = nil
end)
