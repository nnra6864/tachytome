local t          = ...
local stub       = t.stub
local utils      = require 'mp.utils'
local join_match = require 'src.join_match'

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
end
