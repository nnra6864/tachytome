local mp     = require 'mp'
local utils  = require 'mp.utils'
local paths  = require 'src.paths'
local source = require 'src.source'

local M = {}

local keyframe_cache     = {}
local keyframe_pending   = {}
local keyframe_listeners = {}
local keyframe_window    = 60
local reorder            = 1
local interval_cache     = {}
local interval_pending   = {}
local interval_query     = {"-select_streams", "v:0", "-read_intervals", "%+60", "-show_entries", "packet=pts_time,flags", "-of", "csv=p=0"}
local resumers           = {}
local unpack_all         = table.unpack or unpack
local url_stamp          = { mtime = 0, size = 0 }

local function stamp(file)
    if paths.is_url(file) then return url_stamp end
    return utils.file_info(file)
end

local function pack(...)
    return { n = select("#", ...), ... }
end

local function run(cmd)
    local co   = coroutine.running()
    local step = co and resumers[co]
    if not step then return utils.subprocess({args = cmd, cancellable = false}) end

    local result   = nil
    local finished = false
    local waiting  = false
    mp.command_native_async({
        name           = "subprocess",
        args           = cmd,
        playback_only  = false,
        capture_stdout = true
    }, function(_, res)
        res = res or { status = -1 }
        if waiting then return step(res) end
        result   = res
        finished = true
    end)
    if finished then return result end
    waiting = true
    return coroutine.yield()
end

function M.async(fn, done)
    local co = coroutine.create(fn)
    local function step(...)
        local out = pack(coroutine.resume(co, ...))
        if not out[1] then
            resumers[co] = nil
            mp.msg.error(debug.traceback(co, tostring(out[2])))
            return done(nil, tostring(out[2]))
        end
        if coroutine.status(co) == "dead" then
            resumers[co] = nil
            done(unpack_all(out, 2, out.n))
        end
    end
    resumers[co] = step
    step()
end

function M.ffprobe_get(file, args)
    local cmd = {"ffprobe", "-v", "error"}
    for _, v in ipairs(args) do table.insert(cmd, v) end
    local res = run(source.input(cmd, file))
    if res.status == 0 and res.stdout then
        local clean = res.stdout:gsub("[\r\n]+$", "")
        if clean ~= "" then return clean end
    end
    return nil
end

function M.ffprobe_get_json(file, args)
    local raw = M.ffprobe_get(file, args)
    if not raw then return nil end
    return utils.parse_json(raw)
end

function M.get_creation_time(file)
    local creation_time = M.ffprobe_get(file, {"-show_entries", "format_tags=creation_time", "-of", "csv=p=0"})
    if not creation_time then
        local info = utils.file_info(file)
        if info and info.mtime then creation_time = os.date("%Y-%m-%dT%H:%M:%S", info.mtime) end
    end
    return creation_time
end

local function keyframe_query(t, window, base)
    local from = string.format("%.3f%%%.3f", math.max(0, t - window) + base, t + 0.1 + base)
    return {"-select_streams", "v:0", "-read_intervals", from, "-show_entries", "packet=pts_time,flags", "-of", "csv=p=0"}
end

local function last_keyframe(raw, t, base)
    local best = nil
    for line in (raw or ""):gmatch("[^\r\n]+") do
        local pts, flags = line:match("^(.-),(.*)$")
        local k          = tonumber(pts)
        if k then k = k - base end
        if k and flags:find("K", 1, true) and k <= t + 0.0005 and (not best or k > best) then best = k end
    end
    return best
end

local function keyframe_marks(file)
    local info = stamp(file)
    if not info then return nil end
    local cached = keyframe_cache[file]
    if not cached or cached.mtime ~= info.mtime or cached.size ~= info.size then
        cached               = { mtime = info.mtime, size = info.size, marks = {} }
        keyframe_cache[file] = cached
    end
    return cached.marks
end

function M.base_of(format)
    if not format or (format.format_name or ""):find("mov,mp4", 1, true) then return 0 end
    return tonumber(format.start_time) or 0
end

function M.base(file)
    local marks = keyframe_marks(file)
    if marks and marks.base then return marks.base end
    local base = paths.same_path(file, mp.get_property("path")) and mp.get_property_number("demuxer-start-time") or nil
    if not base then
        local data = M.ffprobe_get_json(file, { "-show_entries", "format=format_name,start_time", "-of", "json" })
        base       = M.base_of(data and data.format)
    end
    if marks then marks.base = base end
    return base
end

local function parse_interval(raw)
    local last, interval
    for line in (raw or ""):gmatch("[^\r\n]+") do
        local pts, flags = line:match("^(.-),(.*)$")
        local t = tonumber(pts)
        if t and flags:find("K", 1, true) then
            if last and t > last then interval = math.max(interval or 0, t - last) end
            if not last or t > last then last = t end
        end
    end
    return interval
end

local function cached_interval(file, info)
    local cached = interval_cache[file]
    if cached and cached.mtime == info.mtime and cached.size == info.size then return cached end
    return nil
end

function M.get_keyframe_interval(file)
    local info = stamp(file)
    if not info then return nil end

    local cached = cached_interval(file, info)
    if cached then return cached.interval end

    local interval = parse_interval(M.ffprobe_get(file, interval_query))
    interval_cache[file] = { interval = interval, mtime = info.mtime, size = info.size }
    return interval
end

function M.peek_keyframe_interval(file)
    local info   = stamp(file)
    local cached = info and cached_interval(file, info)
    if not cached then return nil, false end
    return cached.interval, true
end

function M.probe_keyframe_interval(file, on_done)
    local info = stamp(file)
    if not info or cached_interval(file, info) or interval_pending[file] then return end
    interval_pending[file] = true

    local cmd = {"ffprobe", "-v", "error"}
    for _, v in ipairs(interval_query) do table.insert(cmd, v) end
    source.input(cmd, file)
    mp.command_native_async({
        name           = "subprocess",
        args           = cmd,
        playback_only  = false,
        capture_stdout = true
    }, function(_, result)
        interval_pending[file] = nil
        local raw = result and result.status == 0 and result.stdout or nil
        interval_cache[file] = { interval = parse_interval(raw), mtime = info.mtime, size = info.size }
        if on_done then on_done() end
    end)
end

function M.nearest_keyframe_at_or_before(file, t)
    local marks = keyframe_marks(file)
    if not marks then return nil end
    local key = string.format("%.3f", t)
    if marks[key] ~= nil then return marks[key] or nil end

    local base   = M.base(file)
    local window = keyframe_window
    local found  = last_keyframe(M.ffprobe_get(file, keyframe_query(t, window, base)), t, base)
    while not found and t - window > 0 do
        window = window * 4
        found  = last_keyframe(M.ffprobe_get(file, keyframe_query(t, window, base)), t, base)
    end
    marks[key] = found or false
    return found
end

function M.keyframe_dts(file, t)
    local marks = keyframe_marks(file)
    local key   = string.format("dts%.3f", t)
    if marks and marks[key] ~= nil then return marks[key] or nil end
    local base  = M.base(file)
    local from  = string.format("%.3f%%%.3f", math.max(0, t - reorder) + base, t + 0.1 + base)
    local raw   = M.ffprobe_get(file, {"-select_streams", "v:0", "-read_intervals", from, "-show_entries", "packet=pts_time,dts_time,flags", "-of", "csv=p=0"})
    local found = nil
    for line in (raw or ""):gmatch("[^\r\n]+") do
        local pts, dts, flags = line:match("^(.-),(.-),(.*)$")
        if not found and flags and flags:find("K", 1, true) and tonumber(pts) and math.abs(tonumber(pts) - base - t) < 0.0005 then
            found = tonumber(dts) and tonumber(dts) - base
        end
    end
    if marks then marks[key] = found or false end
    return found
end

function M.frames(file, from, to)
    local marks = keyframe_marks(file)
    if not marks then return nil end
    local key = string.format("frames%.3f-%.3f", from, to)
    if marks[key] then return marks[key].count, marks[key].gap end
    local base  = M.base(file)
    local range = string.format("%.3f%%%.3f", from + base, to + base + reorder)
    local raw   = M.ffprobe_get(file, {"-select_streams", "v:0", "-read_intervals", range, "-show_entries", "packet=pts_time", "-of", "csv=p=0"})
    local times = {}
    for pts in (raw or ""):gmatch("[%d%.%-]+") do
        local at = (tonumber(pts) or -1) - base
        if at >= from - 0.0005 and at < to - 0.0005 then times[#times + 1] = at end
    end
    if #times == 0 then return nil end
    table.sort(times)
    local gap = nil
    for i = 2, #times do gap = math.min(gap or math.huge, times[i] - times[i - 1]) end
    marks[key] = { count = #times, gap = gap }
    return #times, gap
end

function M.packets(file, windows)
    local marks = keyframe_marks(file)
    if not marks then return {} end
    local base  = M.base(file)
    local parts = {}
    for i, w in ipairs(windows) do parts[i] = string.format("%.3f%%%.3f", math.max(0, w[1]) + base, w[2] + base) end
    local ranges = table.concat(parts, ",")
    local key    = "packets" .. ranges
    if marks[key] then return marks[key] end

    local raw  = M.ffprobe_get(file, { "-read_intervals", ranges, "-show_entries", "packet=stream_index,pts_time,duration_time,flags", "-of", "csv=p=0" })
    local out  = {}
    local seen = {}
    for line in (raw or ""):gmatch("[^\r\n]+") do
        local index, pts, duration, flags = line:match("^(%d+),([^,]*),([^,]*),([^,]*)")
        local id                          = index and index .. ":" .. pts
        if index and tonumber(pts) and not seen[id] then
            seen[id]       = true
            index          = tonumber(index)
            out[index]     = out[index] or {}
            local list     = out[index]
            list[#list + 1] = { pts = tonumber(pts) - base, duration = tonumber(duration), key = flags:find("K", 1, true) ~= nil }
        end
    end
    if raw then marks[key] = out end
    return out
end

function M.chapters(file)
    local marks = keyframe_marks(file)
    if marks and marks.chapters then return marks.chapters end
    local data = M.ffprobe_get_json(file, { "-show_chapters", "-print_format", "json" })
    local base = M.base(file)
    local out  = {}
    for _, c in ipairs(data and data.chapters or {}) do
        local from, to = tonumber(c.start_time), tonumber(c.end_time)
        if from and to then out[#out + 1] = { from = from - base, to = to - base, tags = c.tags } end
    end
    if marks and data then marks.chapters = out end
    return out
end

function M.listen_keyframes(name, fn)
    keyframe_listeners[name] = fn
end

function M.probe_keyframe_before(file, t)
    local marks = keyframe_marks(file)
    if not marks then return nil, false end
    local key = string.format("%.3f", t)
    if marks[key] ~= nil then return marks[key] or nil, false end

    local pending = file .. "|" .. key
    if keyframe_pending[pending] then return nil, true end
    keyframe_pending[pending] = true

    M.async(function() return M.nearest_keyframe_at_or_before(file, t) end, function()
        keyframe_pending[pending] = nil
        for _, fn in pairs(keyframe_listeners) do fn() end
    end)
    return nil, true
end

function M.resolve_mark_in(mark, lossless, file)
    if not lossless then return mark end
    if not file then return mark end
    return M.nearest_keyframe_at_or_before(file, mark) or mark
end

function M.peek_mark_in(mark, lossless, file)
    if not lossless or not file then return mark, false end
    local found, pending = M.probe_keyframe_before(file, mark)
    return found or mark, pending
end

return M
