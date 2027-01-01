local t          = ...
local stub       = t.stub
local utils      = require 'mp.utils'
local join_match = require 'src.join_match'

local loaded               = package.loaded["src.join"]
package.loaded["src.join"] = nil
local join                 = require 'src.join'
package.loaded["src.join"] = loaded

if os.getenv("FFMPEG") ~= "1" then return end
local has = os.execute("command -v ffmpeg >/dev/null 2>&1 && command -v ffprobe >/dev/null 2>&1")
if has ~= 0 and has ~= true then return end

local dir = stub.tmp .. "/join"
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
    local code = os.execute(table.concat(parts, " ") .. " </dev/null >" .. quote(dir .. "/stdout") .. " 2>" .. quote(dir .. "/stderr"))
    return { status = (code == 0 or code == true) and 0 or 1, stdout = read(dir .. "/stdout"), stderr = read(dir .. "/stderr") }
end

local mtimes = {}

local function cut(source, name, from, to, mtime)
    local path = dir .. "/" .. name
    local res  = exec({ "ffmpeg", "-y", "-v", "error", "-ss", tostring(from), "-i", source, "-t", tostring(to - from), "-map", "0", "-c", "copy", path })
    t.eq(res.status, 0, res.stderr)
    mtimes[path] = mtime
    return path
end

local function live(name, fn)
    t.test("live: " .. name, function()
        local file_info = utils.file_info
        utils.file_info = function(path)
            local info = file_info(path)
            if info and mtimes[path] then info.mtime = mtimes[path] end
            return info
        end
        stub.subprocess = exec
        local ok, err   = pcall(fn)
        utils.file_info = file_info
        stub.subprocess = nil
        if not ok then error(err, 0) end
    end)
end

local function joined(files)
    local clips, links = {}, {}
    for i, file in ipairs(files) do clips[i] = join_match.info(file) end
    for i = 1, #clips - 1 do links[i] = join_match.overlap(clips[i], clips[i + 1]) end
    for _, name in ipairs(utils.readdir(join.dir(), "files") or {}) do os.remove(utils.join_path(join.dir(), name)) end
    local got = nil
    join.start(clips, links, function(...) got = { ... } end)
    t.ok(got[1], tostring(got[2]))
    t.eq(#(utils.readdir(join.dir(), "files") or {}), 1, "only the joined file is left")
    return got[1], got[2], links
end

local function frames(path, stream)
    local res = exec({ "ffmpeg", "-v", "error", "-i", path, "-map", "0:" .. stream, "-f", "framemd5", "-" })
    t.eq(res.status, 0, res.stderr)
    t.eq(res.stderr, "", "decodes without errors")
    local out = {}
    for line in res.stdout:gmatch("[^\r\n]+") do
        if not line:match("^#") then out[#out + 1] = line:match("([^,%s]+)$") end
    end
    return out
end

local function times(path, stream)
    local res = exec({ "ffprobe", "-v", "error", "-select_streams", tostring(stream), "-show_entries", "packet=pts_time", "-of", "csv=p=0", path })
    local out = {}
    for pts in res.stdout:gmatch("[%d%.%-]+") do out[#out + 1] = tonumber(pts) end
    return out
end

local function same_times(got, want, label)
    t.eq(#got, #want, label .. " packets")
    for i = 1, #got do
        if math.abs((got[i] - got[1]) - (want[i] - want[1])) > 0.0021 then error(string.format("%s packet %d at %.3f, want %.3f", label, i, got[i], want[i])) end
    end
end

for _, ext in ipairs({ "mkv", "mp4" }) do
    local source = dir .. "/source." .. ext
    local made   = exec({
        "ffmpeg", "-y", "-v", "error",
        "-f", "lavfi", "-i", "testsrc=size=320x240:rate=25:duration=12",
        "-f", "lavfi", "-i", "sine=frequency=440:beep_factor=4:sample_rate=48000:duration=12",
        "-f", "lavfi", "-i", "anullsrc=sample_rate=48000:channel_layout=stereo:duration=12",
        "-map", "0:v", "-map", "1:a", "-map", "2:a",
        "-c:v", "libx264", "-preset", "ultrafast", "-g", "25", "-pix_fmt", "yuv420p", "-c:a", "aac",
        source
    })
    t.test("live: the " .. ext .. " to join is made", function() t.eq(made.status, 0, made.stderr) end)

    local function pair(first, second)
        return join_match.overlap(join_match.info(first), join_match.info(second))
    end

    live("overlapping " .. ext .. " clips match", function()
        local a     = cut(source, "a." .. ext, 0, 7, 1007)
        local b     = cut(source, "b." .. ext, 4, 12, 1012)
        local found = pair(a, b)
        t.ok(found, "found")
        t.ok(math.abs(found.shift - 4) < 0.03, "shift " .. found.shift)
        t.eq(found.tracks[0].count, 75)
        t.ok(found.tracks[1].count > 130 and found.tracks[2].count > 130, "audio too")
        t.eq({ found.first.file, found.second.file, found.inside }, { a, b })
    end)

    live("overlapping " .. ext .. " clips match without their file times", function()
        local a     = cut(source, "copied_a." .. ext, 0, 7, 1000)
        local b     = cut(source, "copied_b." .. ext, 4, 12, 9000)
        local found = pair(b, a)
        t.ok(found and math.abs(found.shift - 4) < 0.03, "found")
        mtimes[b] = 500
        found     = pair(a, b)
        t.ok(found and math.abs(found.shift - 4) < 0.03, "found with the order wrong")
        t.eq({ found.first.file, found.second.file }, { a, b })
    end)

    live("a " .. ext .. " clip inside another one is told apart", function()
        local a = cut(source, "whole." .. ext, 0, 10, 1010)
        t.eq(pair(a, cut(source, "middle." .. ext, 4, 6, 1006)).inside, "second")
        t.eq(pair(a, cut(source, "longer." .. ext, 0, 12, 1012)).inside, "first")
    end)

    live(ext .. " clips that don't overlap don't match", function()
        t.eq(pair(cut(source, "early." .. ext, 0, 3, 1003), cut(source, "late." .. ext, 6, 9, 1009)), nil)
    end)

    live("joined " .. ext .. " clips are the video they were cut from", function()
        local a               = cut(source, "j1." .. ext, 0, 6, 1006)
        local b               = cut(source, "j2." .. ext, 3, 9, 1009)
        local c               = cut(source, "j3." .. ext, 7, 12, 1012)
        local whole           = cut(source, "j." .. ext, 0, 12, 1012)
        local out, seams, all = joined({ a, b, c })
        t.ok(all[1] and all[2], "both overlap")
        t.ok(math.abs(seams[1] - 3) < 0.03 and math.abs(seams[2] - 7) < 0.03, "seams")
        local res = exec({ "ffprobe", "-v", "error", "-show_entries", "chapter=start_time:chapter_tags=title", "-of", "csv=p=0", out })
        t.eq(res.stdout:gsub("%.%d+", ""), "0,j1\n3,j2\n7,j3\n")
        for stream = 0, 2 do
            t.eq(frames(out, stream), frames(whole, stream), "track " .. stream)
            same_times(times(out, stream), times(whole, stream), "track " .. stream)
        end
        os.remove(out)
    end)

    live(ext .. " clips without an overlap are put end to start", function()
        local a               = cut(source, "e1." .. ext, 0, 3, 1003)
        local b               = cut(source, "e2." .. ext, 6, 9, 1009)
        local out, seams, all = joined({ a, b })
        t.eq(all[1], nil)
        t.ok(math.abs(seams[1] - 3) < 0.05, "seam")
        local want = frames(a, 0)
        for _, hash in ipairs(frames(b, 0)) do want[#want + 1] = hash end
        t.eq(frames(out, 0), want)
        os.remove(out)
    end)
end

live("mkv and mp4 clips don't mix, ffmpeg would break their times", function()
    local a = join_match.info(cut(dir .. "/source.mkv", "mix_a.mkv", 0, 7, 1007))
    local b = join_match.info(cut(dir .. "/source.mkv", "mix_b.mp4", 4, 12, 1012))
    t.ok(a and b, "both are read")
    t.eq(join_match.same_format(a, b), false)
    t.eq(join_match.overlap(a, b), nil)
end)
