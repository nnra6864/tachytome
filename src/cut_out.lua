local probe  = require 'src.probe'
local base64 = require 'src.base64'

local M = {}

local edge      = 0.0005
local around    = 1
local far       = 10
local max_gap   = 0.2
local part_size = 32

function M.normalize(list, mark_in, mark_out)
    local sorted = {}
    for _, c in ipairs(list or {}) do
        local from = math.max(mark_in, tonumber(c.from) or 0)
        local to   = math.min(mark_out, tonumber(c.to) or 0)
        if not c.off and to - from > edge then sorted[#sorted + 1] = { from = from, to = to } end
    end
    table.sort(sorted, function(a, b) return a.from < b.from end)

    local out = {}
    for _, c in ipairs(sorted) do
        local last = out[#out]
        if last and c.from <= last.to + edge then
            last.to = math.max(last.to, c.to)
        else
            out[#out + 1] = c
        end
    end
    if out[1] and out[1].from <= mark_in + edge then mark_in = table.remove(out, 1).to end
    if out[1] and out[#out].to >= mark_out - edge then mark_out = table.remove(out).from end
    return out, mark_in, mark_out
end

function M.add(list, from, to)
    local kept = {}
    for _, c in ipairs(list) do
        if c.off then
            if c.from < from - edge or c.to > to + edge then kept[#kept + 1] = c end
        elseif c.from <= to + edge and c.to >= from - edge then
            from = math.min(from, c.from)
            to   = math.max(to, c.to)
        else
            kept[#kept + 1] = c
        end
    end
    kept[#kept + 1] = { from = from, to = to }
    table.sort(kept, function(a, b)
        if a.from ~= b.from then return a.from < b.from end
        return a.to < b.to
    end)
    return kept
end

function M.nearest(list, t)
    local best, distance = nil, nil
    for i, c in ipairs(list) do
        local away = math.max(c.from - t, t - c.to, 0)
        if not best or away < distance then best, distance = i, away end
    end
    return best
end

function M.copy(list)
    return M.moved_by(list, 0)
end

function M.moved_by(list, offset)
    if not list then return nil end
    local out = {}
    for i, c in ipairs(list) do out[i] = { from = c.from + offset, to = c.to + offset, off = c.off } end
    return out
end

local function first_frame(packets, t)
    local found = nil
    for _, p in ipairs(packets) do
        if p.pts >= t - edge and (not found or p.pts < found) then found = p.pts end
    end
    return found or t
end

local function clean_end(packets, t)
    local lowest = {}
    for i = #packets, 1, -1 do lowest[i] = math.min(packets[i].pts, lowest[i + 1] or math.huge) end
    local highest = -math.huge
    for i, p in ipairs(packets) do
        if lowest[i] >= t - edge and lowest[i] > highest then return lowest[i] end
        highest = math.max(highest, p.pts)
    end
    return t
end

local function near(packets, from, to)
    local out = {}
    for _, p in ipairs(packets or {}) do
        if p.pts >= from and p.pts <= to then out[#out + 1] = p end
    end
    return out
end

local function by_time(packets)
    table.sort(packets, function(a, b) return a.pts < b.pts end)
    return packets
end

function M.video_range(packets, cut, keyframe)
    local head = near(packets, cut.from - around, cut.from + around)
    if keyframe == nil then return { from = first_frame(head, cut.from), to = first_frame(near(packets, cut.to - around, cut.to + around), cut.to) } end
    local from = clean_end(head, cut.from)
    if not keyframe or keyframe <= from + edge then return nil end
    return { from = from, to = keyframe }
end

function M.audio_range(packets, range, prev)
    local total  = range.shift
    local before = prev and prev.shift or 0
    local head   = by_time(near(packets, range.from - around, range.from + around))
    local tail   = by_time(near(packets, range.to - around, range.to + around))
    local last   = nil
    for i, p in ipairs(head) do
        p.length = p.duration or head[i + 1] and head[i + 1].pts - p.pts or 0
        if p.pts + p.length / 2 <= range.from then last = p end
    end
    if not last or range.from - last.pts - last.length > max_gap then return { from = range.from, to = range.to, shift = total } end

    local stop = last.pts + last.length
    local from = last.pts + math.max(last.length / 2, edge)
    if prev and prev.start and last.pts < prev.start - edge then stop, from = prev.start, prev.to end

    local best, skipped = nil, nil
    for i, p in ipairs(tail) do
        local shift = p.pts - stop + before
        if p.pts >= stop - edge and (not best or math.abs(shift - total) < math.abs(best.shift - total)) then
            best    = { pts = p.pts, shift = shift }
            skipped = tail[i - 1]
        end
    end
    if not best or math.abs(best.shift - total) > max_gap then return { from = from, to = range.to, shift = total } end
    local to = skipped and (skipped.pts + best.pts) / 2 or best.pts - edge
    return { from = from, to = math.max(from, to), shift = best.shift, start = best.pts }
end

local function early(ranges)
    local out = {}
    for i, r in ipairs(ranges) do out[i] = { from = r.from - edge, to = r.to - edge, shift = r.shift } end
    return out
end

local function windows(cuts, ahead)
    local out = {}
    for _, c in ipairs(cuts) do
        out[#out + 1] = { c.from - around, c.from + around }
        out[#out + 1] = { c.to - around, c.to + ahead }
    end
    return out
end

local function next_keyframe(packets, t)
    local found = nil
    for _, p in ipairs(packets or {}) do
        if p.key and p.pts >= t - edge and (not found or p.pts < found) then found = p.pts end
    end
    return found or t
end

function M.plan(file, cuts, video, audio, lossless)
    if #cuts == 0 then return { ranges = {}, total = 0, video = {}, audio = {}, skipped = {} } end
    local wanted    = {}
    local keyframes = {}
    for i, c in ipairs(cuts) do
        if lossless and video[1] then
            keyframes[i] = probe.nearest_keyframe_at_or_before(file, c.to) or false
            wanted[i]    = { from = c.from, to = keyframes[i] or c.to }
        else
            wanted[i] = c
        end
    end

    local packets = probe.packets(file, windows(wanted, lossless and #video > 1 and far or around))
    local main    = packets[video[1]]
    local plan    = { ranges = {}, video = {}, audio = {}, skipped = {}, total = 0 }
    for i, c in ipairs(wanted) do
        local range = c
        if video[1] then
            local key = nil
            if lossless then key = keyframes[i] end
            range = M.video_range(main or {}, { from = cuts[i].from, to = c.to }, key)
        end
        if range then
            plan.total                    = plan.total + range.to - range.from
            plan.ranges[#plan.ranges + 1] = { from = range.from, to = range.to, shift = plan.total }
        else
            plan.skipped[#plan.skipped + 1] = cuts[i]
        end
    end

    for k, index in ipairs(video) do
        local list = {}
        for i, r in ipairs(plan.ranges) do
            list[i] = { from = r.from, to = lossless and k > 1 and next_keyframe(packets[index], r.to) or r.to, shift = r.shift }
        end
        plan.video[index] = early(list)
    end
    for _, index in ipairs(audio) do
        local list = {}
        for i, r in ipairs(plan.ranges) do list[i] = M.audio_range(packets[index], r, list[i - 1]) end
        plan.audio[index] = list
    end
    plan.other = early(plan.ranges)
    return plan
end

function M.real(file, cut, index)
    if not probe.nearest_keyframe_at_or_before(file, cut.to) then return nil end
    return M.plan(file, { cut }, { index }, {}, true).ranges[1] or {}
end

local function num(n)
    return (string.format("%.6f", n):gsub("0+$", ""):gsub("%.$", ""))
end

local function dropped(ranges, clock, t)
    local parts = {}
    for i, r in ipairs(ranges) do parts[i] = string.format("gte(%s,%s)*lt(%s,%s)", t, num(r.from - clock), t, num(r.to - clock)) end
    return table.concat(parts, "+")
end

local function shifted(ranges, clock, t, tb)
    local parts = {}
    local last  = 0
    for i, r in ipairs(ranges) do
        parts[i] = string.format("gte(%s,%s)*round((%s)/%s)", t, num(r.to - clock), num(r.shift - last), tb)
        last     = r.shift
    end
    return table.concat(parts, "+")
end

local function removed(ranges, clock, t)
    local parts = {}
    for i, r in ipairs(ranges) do parts[i] = string.format("min(max(%s-%s,0),%s)", t, num(r.from - clock), num(r.to - r.from)) end
    return table.concat(parts, "+")
end

local function escape(text)
    return (text:gsub(",", "\\,"))
end

function M.video_filter(ranges, clock, stop)
    return string.format("trim=end=%s,select='not(%s)',setpts='PTS-(%s)'", num(stop - clock), dropped(ranges, clock, "t"), shifted(ranges, clock, "T", "TB"))
end

function M.audio_filter(ranges, clock, stop)
    return string.format("atrim=end=%s,asetnsamples=n=%d:p=0,aselect='not(%s)',asetpts='PTS-(%s)',asetnsamples=n=1024:p=0",
        num(stop - clock), part_size, dropped(ranges, clock, "t"), shifted(ranges, clock, "T", "TB"))
end

function M.packet_filter(ranges, clock)
    local by = shifted(ranges, clock, "PTS*TB", "TB")
    return escape("noise=amount=0:drop=" .. dropped(ranges, clock, "pts*tb")) .. "," .. escape(string.format("setts=pts=PTS-(%s):dts=DTS-(%s)", by, by))
end

function M.subtitle_filter(ranges, clock, stop)
    local hidden = {}
    for i, r in ipairs(ranges) do
        hidden[i] = string.format("gt(duration,0)*gte(pts*tb,%s)*lte((pts+duration)*tb,%s)", num(r.from - clock), num(r.to - clock))
    end
    local ends  = string.format("min((PTS+DURATION)*TB,%s)", num(stop - clock))
    local start = removed(ranges, clock, "PTS*TB")
    return escape(string.format("noise=amount=0:drop=%s", table.concat(hidden, "+"))) .. ","
        .. escape(string.format("setts=ts=TS-(%s)/TB:duration=max(0,(%s-PTS*TB-(%s)+(%s))/TB)", removed(ranges, clock, "TS*TB"), ends, removed(ranges, clock, ends), start))
end

function M.moved(ranges, t)
    local out = t
    for _, r in ipairs(ranges) do out = out - math.min(math.max(t - r.from, 0), r.to - r.from) end
    return out
end

local function escape_meta(text)
    return (tostring(text):gsub("[=;#\\\n\191]", "\\%0"))
end

function M.chapters(list, ranges, clock, stop)
    local lines = { ";FFMETADATA1" }
    for _, c in ipairs(list) do
        local from = math.max(0, M.moved(ranges, c.from) - clock)
        local to   = M.moved(ranges, math.min(c.to, stop)) - clock
        if to - from > edge then
            lines[#lines + 1] = string.format("[CHAPTER]\nTIMEBASE=1/1000000\nSTART=%.0f\nEND=%.0f", from * 1e6, to * 1e6)
            local keys        = {}
            for k in pairs(c.tags or {}) do keys[#keys + 1] = k end
            table.sort(keys)
            for _, k in ipairs(keys) do lines[#lines + 1] = escape_meta(k) .. "=" .. escape_meta(c.tags[k]) end
        end
    end
    return "data:text/plain;base64," .. base64.encode(table.concat(lines, "\n") .. "\n")
end

return M
