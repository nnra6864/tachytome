local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local paths      = require 'src.paths'
local process    = require 'src.process'
local probe      = require 'src.probe'
local file_lines = require 'src.file_lines'
local state      = require 'src.state'
local lang       = require 'src.lang'

local M = {}

local same_time   = 0.0005
local seq         = 0
local can_drop    = nil
local joins       = {}
local count_query = {"-count_packets", "-show_entries", "stream=index,nb_read_packets", "-of", "csv=p=0"}

function M.dir()
    return utils.join_path(platform.get_state_dir(), "joins")
end

local function drops()
    if can_drop == nil then
        local res = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-h", "bsf=noise" }, cancellable = false })
        can_drop  = (res.stdout or ""):match("%-drop%s") ~= nil
    end
    return can_drop
end

local function follows(link, a, b)
    return link and link.first.file == a.file and link.second.file == b.file
end

function M.seams(clips, links)
    local seams = {}
    local at    = 0
    for i = 1, #clips - 1 do
        at       = at + (follows(links[i], clips[i], clips[i + 1]) and links[i].shift or clips[i].duration)
        seams[i] = at
    end
    return seams
end

function M.list(clips, links)
    local lines = { "ffconcat version 1.0" }
    for i, clip in ipairs(clips) do
        lines[#lines + 1] = "file '" .. paths.absolute(clip.file):gsub("'", "'\\''") .. "'"
        if follows(links[i], clip, clips[i + 1]) then lines[#lines + 1] = string.format("duration %.6f", links[i].shift) end
    end
    return table.concat(lines, "\n") .. "\n"
end

local function meta_escape(text)
    return (text:gsub("[=;#\\\n]", "\\%0"))
end

function M.chapters(clips, seams)
    local lines = { ";FFMETADATA1" }
    for i, clip in ipairs(clips) do
        local from        = seams[i - 1] or 0
        local to          = seams[i] or from + clip.duration
        local _, name     = utils.split_path(clip.file)
        lines[#lines + 1] = string.format("[CHAPTER]\nTIMEBASE=1/1000\nSTART=%.0f\nEND=%.0f\ntitle=%s", from * 1000, to * 1000, meta_escape(name:match("^(.+)%.[^%.]+$") or name))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function track_filter(index, clips, links, counts)
    local drop, move = {}, {}
    local read, kept = 0, 0
    local off        = 0
    for i, clip in ipairs(clips) do
        local total = counts[i][index] or 0
        local link  = follows(links[i], clip, clips[i + 1]) and links[i] or nil
        local track = link and link.tracks[index]
        local again = track and track.count or 0
        if again > 0 then drop[#drop + 1] = string.format("between(n\\,%d\\,%d)", read + total - again, read + total - 1) end
        if math.abs(off) > same_time and total > again then
            move[#move + 1] = string.format("between(N\\,%d\\,%d)*round(%.6f/TB)", kept, kept + total - again - 1, off)
        end
        read = read + total
        kept = kept + total - again
        off  = link and off + (track and track.shift - link.shift or 0) or 0
    end
    local filters = {}
    if #drop > 0 then filters[1] = "noise=amount=0:drop=" .. table.concat(drop, "+") end
    if #move > 0 then
        local by              = table.concat(move, "+")
        filters[#filters + 1] = string.format("setts=pts=PTS+%s:dts=DTS+%s", by, by)
    end
    return #filters > 0 and table.concat(filters, ",") or nil
end

local function flags(stream)
    local out = {}
    for name, on in pairs(stream.disposition or {}) do
        if on == 1 then out[#out + 1] = name end
    end
    table.sort(out)
    return #out > 0 and table.concat(out, "+") or "0"
end

function M.args(clips, links, counts, list, chapters, output)
    local args = {
        "ffmpeg", "-nostdin", "-y", "-hide_banner", "-v", "error",
        "-f", "concat", "-safe", "0", "-i", list,
        "-i", clips[1].file,
        "-f", "ffmetadata", "-i", chapters,
        "-map", "0", "-c", "copy", "-map_metadata", "1", "-map_chapters", "2"
    }
    for i, stream in ipairs(clips[1].streams) do
        args[#args + 1] = "-disposition:" .. (i - 1)
        args[#args + 1] = flags(stream)
        local filter    = counts and track_filter(stream.index, clips, links, counts)
        if filter then
            args[#args + 1] = "-bsf:" .. (i - 1)
            args[#args + 1] = filter
        end
    end
    args[#args + 1] = output
    return args
end

function M.error_text(stderr)
    if (stderr or ""):find("No space left", 1, true) then return lang.t("join_no_space") end
    local last = nil
    for line in (stderr or ""):gmatch("[^\r\n]+") do
        if line:match("%S") and not line:find("DTS", 1, true) and not line:find("Last message repeated", 1, true) then last = line end
    end
    return lang.t("join_failed", { error = last or lang.t("render_no_error") })
end

local function count(clip)
    local raw = probe.ffprobe_get(clip.file, count_query)
    if not raw then return nil end
    local out = {}
    for index, packets in raw:gmatch("(%d+),(%d+)") do out[tonumber(index)] = tonumber(packets) end
    return out
end

local function count_all(clips)
    local out = {}
    for i, clip in ipairs(clips) do
        out[i] = count(clip)
        if not out[i] then return nil, clip.file end
    end
    return out
end

local function overlaps(clips, links)
    for i = 1, #clips - 1 do
        if follows(links[i], clips[i], clips[i + 1]) then return true end
    end
    return false
end

local function own_base()
    seq = seq + 1
    return string.format("%d-%d-%d", utils.getpid(), process.instance, seq)
end

function M.start(clips, links, done, name)
    local function nothing() end
    local repeats = overlaps(clips, links)
    if repeats and not drops() then
        done(nil, lang.t("join_old_ffmpeg"))
        return nothing
    end

    platform.ensure_dir(M.dir())
    local base      = utils.join_path(M.dir(), name or own_base())
    local list      = base .. ".txt"
    local chapters  = base .. ".chapters"
    local seams     = M.seams(clips, links)
    local output    = base .. (clips[1].file:match("(%.[^%./\\]+)$") or ".mkv")
    local cancelled = false
    local request   = nil

    local function clean()
        os.remove(list)
        os.remove(chapters)
    end

    local function write(counts)
        if not file_lines.write_text(list, M.list(clips, links)) or not file_lines.write_text(chapters, M.chapters(clips, seams)) then
            clean()
            return done(nil, lang.t("write_failed", { file = list }))
        end
        request = mp.command_native_async({
            name           = "subprocess",
            args           = M.args(clips, links, counts, list, chapters, output),
            playback_only  = false,
            capture_stderr = true
        }, function(_, res)
            clean()
            if cancelled then return os.remove(output) end
            if res and res.status == 0 then
                local joined = {}
                for i, clip in ipairs(clips) do joined[i] = { path = paths.absolute(clip.file), size = clip.size, mtime = clip.mtime, duration = clip.duration } end
                M.adopt({ input_file = output, joined = joined })
                return done(output, seams)
            end
            os.remove(output)
            local stderr = res and res.stderr or ""
            if stderr ~= "" then mp.msg.error(stderr) end
            done(nil, M.error_text(stderr))
        end)
    end

    if repeats then
        probe.async(function() return count_all(clips) end, function(counts, err)
            if cancelled then return end
            if not counts then return done(nil, lang.t("join_failed", { error = err or lang.t("render_no_error") })) end
            write(counts)
        end)
    else
        write(nil)
    end
    return function()
        cancelled = true
        if request then mp.abort_async_command(request) end
    end
end

function M.adopt(settings)
    local joined = settings.joined
    if type(joined) ~= "table" or not joined[1] or M.of(settings.input_file) then return end
    joins[paths.key(settings.input_file)] = { path = settings.input_file, clips = paths.sources(settings), joined = joined }
    paths.set_origin(settings.input_file, joined[1].path)
end

function M.of(path)
    return path and joins[paths.key(path)]
end

function M.all()
    local out = {}
    for _, entry in pairs(joins) do out[#out + 1] = entry end
    return out
end

function M.forget(path)
    joins[paths.key(path)] = nil
    paths.set_origin(path, nil)
end

function M.spot(path)
    local pos  = mp.get_property_number("playlist-pos", -1)
    local last = nil
    local more = false
    for i = 0, state.opts.join_next == "after" and mp.get_property_number("playlist-count", 0) - 1 or -1 do
        local file = paths.absolute(mp.get_property("playlist/" .. i .. "/filename"))
        if paths.reads({ joined = M.of(path).joined }, file) then
            last, more = i, false
        elseif last and file and not M.of(file) then
            more = true
        end
    end
    return (more and last or pos) + 1
end

function M.open(path)
    local _, name = utils.split_path(paths.origin(path))
    local spot    = M.spot(path)
    mp.command_native({ name = "loadfile", url = path, flags = "append", options = { ["force-media-title"] = name } })
    local at = mp.get_property_number("playlist-count", 1) - 1
    if spot > 0 and at ~= spot then
        mp.commandv("playlist-move", tostring(at), tostring(spot))
        at = spot
    end
    mp.set_property("playlist-pos", tostring(at))
end

return M
