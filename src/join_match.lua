local utils = require 'mp.utils'
local paths = require 'src.paths'
local probe = require 'src.probe'

local M = {}

local near         = 60
local around       = 3
local lead         = 1
local margin       = 5
local track_slack  = 0.1
local same_time    = 0.0005
local info_cache   = {}
local pair_cache   = {}
local info_query   = {"-show_data_hash", "crc32", "-show_entries", "format=duration,start_time:stream=index,codec_type,codec_name,time_base,width,height,pix_fmt,sample_rate,channels,extradata_hash:stream_disposition", "-of", "json"}
local packet_query = {"-show_data_hash", "crc32", "-show_entries", "packet=stream_index,pts_time,dts_time,size,data_hash", "-of", "csv=p=0"}
local video_fields = { "codec_name", "time_base", "width", "height", "pix_fmt", "extradata_hash" }
local other_fields = { "codec_name", "time_base", "sample_rate", "channels" }

local function main_video(streams)
    for _, s in ipairs(streams) do
        if s.codec_type == "video" and not (s.disposition and s.disposition.attached_pic == 1) then return s.index end
    end
    return nil
end

local function stat(file)
    local info = not paths.is_url(file) and utils.file_info(file)
    return info and info.is_file and info or nil
end

function M.info(file)
    local now = stat(file)
    if not now then return nil end
    local cached = info_cache[file]
    if cached and cached.mtime == now.mtime and cached.size == now.size then return cached end

    local data     = probe.ffprobe_get_json(file, info_query)
    local format   = data and data.format or {}
    local duration = tonumber(format.duration)
    if not duration or not data.streams then return nil end
    info_cache[file] = {
        file     = file,
        mtime    = now.mtime,
        size     = now.size,
        duration = duration,
        base     = tonumber(format.start_time) or 0,
        starts   = now.mtime - duration,
        ends     = now.mtime,
        streams  = data.streams,
        video    = main_video(data.streams)
    }
    return info_cache[file]
end

function M.same_format(a, b)
    if not a.video or a.video ~= b.video or #a.streams ~= #b.streams then return false end
    for i, s in ipairs(a.streams) do
        local other = b.streams[i]
        if s.codec_type ~= other.codec_type then return false end
        for _, field in ipairs(s.codec_type == "video" and video_fields or other_fields) do
            if s[field] ~= other[field] then return false end
        end
    end
    return true
end

function M.nearby(current, files)
    local clip = M.info(current)
    if not clip then return {} end
    local found       = { clip }
    local first, last = clip.starts, clip.ends
    local left        = {}
    for _, file in ipairs(files) do
        local info = not paths.same_path(file, current) and stat(file)
        if info then left[#left + 1] = { file = file, mtime = info.mtime } end
    end

    local grew = true
    while grew do
        grew = false
        for i = #left, 1, -1 do
            if left[i].mtime >= first - near then
                local info = M.info(left[i].file)
                if not info then
                    table.remove(left, i)
                elseif info.starts <= last + near then
                    table.remove(left, i)
                    found[#found + 1] = info
                    first             = math.min(first, info.starts)
                    last              = math.max(last, info.ends)
                    grew              = true
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.starts ~= b.starts then return a.starts < b.starts end
        return a.file < b.file
    end)
    return found
end

function M.parse_packets(raw, base)
    local tracks = {}
    for line in (raw or ""):gmatch("[^\r\n]+") do
        local index, pts, dts, size, hash = line:match("^(%d+),([^,]*),([^,]*),(%d+),CRC32:(%x+)")
        if index then
            index = tonumber(index)
            local list    = tracks[index] or {}
            tracks[index] = list
            list[#list + 1] = { t = (tonumber(pts) or tonumber(dts) or 0) - (base or 0), id = size .. ":" .. hash }
        end
    end
    return tracks
end

local function read(clip, interval, stream)
    local args = {}
    if stream then args = { "-select_streams", tostring(stream) } end
    if interval then
        args[#args + 1] = "-read_intervals"
        args[#args + 1] = interval
    end
    for _, v in ipairs(packet_query) do args[#args + 1] = v end
    return M.parse_packets(probe.ffprobe_get(clip.file, args), clip.base)
end

local function between(clip, from, to)
    local start = from > 0 and string.format("%.3f", from + clip.base) or ""
    return start .. "%" .. (to and string.format("%.3f", to + clip.base) or "")
end

local function repeated(tail, at, head, whole)
    local count = #tail - at + 1
    if count > #head then
        if not whole then return nil end
        count = #head
    end
    for i = 1, count do
        if tail[at + i - 1].id ~= head[i].id then return nil end
    end
    return count
end

local function match_track(tail, head, shift, whole)
    local best, best_off = nil, nil
    for at, packet in ipairs(head[1] and tail or {}) do
        local moved = packet.t - head[1].t
        local off   = math.abs(moved - shift)
        if off <= track_slack + same_time and (not best or off < best_off) then
            local count = repeated(tail, at, head, whole)
            if count then best, best_off = { shift = moved, count = count }, off end
        end
    end
    if best then return best end
    local last = tail[#tail]
    if not last or last.t < shift + track_slack then return { shift = shift, count = 0 } end
    return nil
end

local function match_spot(tail, head, spot, opts)
    local video = opts.video
    local count = repeated(tail[video], spot.at, head[video], opts.whole)
    if not count then return nil end

    local tracks  = { [video] = { shift = spot.shift, count = count } }
    local indexes = {}
    for index in pairs(tail) do indexes[index] = true end
    for index in pairs(head) do indexes[index] = true end
    indexes[video] = nil
    for index in pairs(indexes) do
        tracks[index] = match_track(tail[index] or {}, head[index] or {}, spot.shift, opts.whole)
        if not tracks[index] then return nil end
    end

    local inside = nil
    if opts.whole and count == #head[video] then
        inside = "second"
    elseif opts.from_start and spot.at == 1 then
        inside = "first"
    end
    return { shift = spot.shift, tracks = tracks, inside = inside }
end

function M.match(tail, head, opts)
    local first = head[opts.video] and head[opts.video][1]
    if not first then return nil end
    local spots = {}
    for at, packet in ipairs(tail[opts.video] or {}) do
        if packet.id == first.id then
            local shift       = packet.t - first.t
            spots[#spots + 1] = { at = at, shift = shift, off = math.abs(shift - opts.expected) }
        end
    end
    table.sort(spots, function(a, b)
        if a.off ~= b.off then return a.off < b.off end
        return a.at < b.at
    end)
    for _, spot in ipairs(spots) do
        local found = match_spot(tail, head, spot, opts)
        if found then return found end
    end
    return nil
end

local function first_spot(clip, id, interval)
    for _, packet in ipairs(read(clip, interval, clip.video)[clip.video] or {}) do
        if packet.id == id then return packet.t end
    end
    return nil
end

local function find(a, b)
    local first = (read(b, "%+#1", b.video)[b.video] or {})[1]
    if not first then return nil end
    local expected = b.starts - a.starts

    local function look(interval)
        local spot = first_spot(a, first.id, interval)
        if not spot then return nil end
        local from  = spot - lead
        local upto  = a.duration - spot + margin
        local whole = upto >= b.duration
        local tail  = read(a, between(a, from))
        local head  = read(b, not whole and between(b, 0, upto) or nil)
        return M.match(tail, head, { video = a.video, expected = expected, whole = whole, from_start = from <= 0 })
    end

    local found = nil
    if expected > -around and expected < a.duration + around then
        found = look(between(a, expected - around, math.max(0, expected) + around))
    end
    found = found or look()
    if found then found.first, found.second = a, b end
    return found
end

local function pair_key(a, b)
    if b.file < a.file then a, b = b, a end
    return string.format("%s\n%.0f %.0f\n%s\n%.0f %.0f", a.file, a.mtime, a.size, b.file, b.mtime, b.size)
end

function M.peek(a, b)
    if not M.same_format(a, b) then return nil, true end
    local cached = pair_cache[pair_key(a, b)]
    return cached or nil, cached ~= nil
end

function M.overlap(a, b)
    local found, known = M.peek(a, b)
    if known then return found end
    if b.starts < a.starts then a, b = b, a end
    found                     = find(a, b) or find(b, a)
    pair_cache[pair_key(a, b)] = found or false
    return found
end

function M.connect(clips, lookup)
    lookup       = lookup or M.overlap
    local kept   = {}
    local links  = {}
    local inside = {}
    local i      = 1
    for k, clip in ipairs(clips) do kept[k] = clip end
    while i < #kept do
        local found = lookup(kept[i], kept[i + 1])
        local inner = found and found.inside and found[found.inside].file
        if inner then
            inside[inner] = true
            table.remove(kept, kept[i].file == inner and i or i + 1)
            i = math.max(1, i - 1)
        else
            links[i] = found and found.first.file == kept[i].file and found or nil
            i        = i + 1
        end
    end
    links[#kept] = nil
    return kept, links, inside
end

local function attach(chain, clip)
    local later = clip.starts >= chain[#chain].starts
    for _, at in ipairs(later and { #chain, 1 } or { 1, #chain }) do
        local found = M.overlap(chain[at], clip)
        if found and found.inside and found[found.inside].file == clip.file then return nil, true end
        if found and found.first.file == clip.file and at == 1 then return 1 end
        if found and found.second.file == clip.file and at == #chain then return #chain + 1 end
    end
    return nil
end

function M.chain(current, clips)
    local chain = { current }
    local left  = {}
    for _, clip in ipairs(clips) do
        if clip.file ~= current.file then left[#left + 1] = clip end
    end
    table.sort(left, function(a, b)
        local near_a, near_b = math.abs(a.starts - current.starts), math.abs(b.starts - current.starts)
        if near_a ~= near_b then return near_a < near_b end
        return a.file < b.file
    end)
    local i = 1
    while i <= #left do
        local at, inside = attach(chain, left[i])
        if at then table.insert(chain, at, left[i]) end
        if at or inside then table.remove(left, i) end
        i = at and 1 or inside and i or i + 1
    end
    return chain
end

return M
