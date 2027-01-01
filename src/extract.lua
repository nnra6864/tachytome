local mp     = require 'mp'
local paths  = require 'src.paths'
local probe  = require 'src.probe'
local source = require 'src.source'

local M = {}

local after = 1

local mov_flags = { "-movflags", "use_metadata_tags", "-write_tmcd", "0", "-write_btrt", "0" }

local formats = {
    matroska = { muxer = "matroska", ext = "mkv", time_base = "1/1000" },
    mp4      = { muxer = "mp4",      ext = "mp4", whole = true, flags = mov_flags },
    mov      = { muxer = "mov",      ext = "mov", whole = true, flags = mov_flags }
}

local muxer_tags = { vendor_id = true, duration = true, major_brand = true, minor_version = true, compatible_brands = true, encoder = true }

local copy = {
    "-c",                 "copy",
    "-copyts",
    "-copypriorss",       "1",
    "-avoid_negative_ts", "disabled",
    "-map_metadata",      "0",
    "-map_chapters",      "0",
    "-disposition:0",     "+0"
}

local fields = { "format", "start", "reads_from", "reads_to", "streams", "vfr" }

local function append(args, list)
    for _, v in ipairs(list) do args[#args + 1] = v end
    return args
end

local function has(streams, kind)
    for _, s in ipairs(streams) do
        if s.type == kind then return true end
    end
    return false
end

local function pick(report, streams)
    if report.format == "matroska,webm" then return formats.matroska end
    if report.format == "mov,mp4,m4a,3gp,3g2,mj2" then return has(streams, "data") and formats.mov or formats.mp4 end
    return nil
end

local function exact(fmt, streams)
    if not fmt.time_base then return true end
    for _, s in ipairs(streams) do
        if s.type ~= "attachment" and s.time_base ~= fmt.time_base then return false end
    end
    return true
end

local function maps(fmt, streams, seeks)
    if not (fmt.whole and seeks) then return { "-map", "0" } end
    local out = {}
    for i, s in ipairs(streams) do
        append(out, { "-map", string.format("%d:%d", s.type == "video" and 0 or 1, i - 1) })
    end
    return out
end

function M.args(input_file, report, base)
    if paths.is_url(source.file(input_file)) then return nil, "extract_url" end
    if not report.start or not report.reads_from or not report.reads_to then return nil, "extract_start" end
    local streams = report.streams or {}
    if #streams == 0 then return nil, "extract_streams" end
    local fmt = pick(report, streams)
    if not fmt then return nil, "extract_container" end
    if not exact(fmt, streams) then return nil, "extract_time_base" end

    local output = base .. "." .. fmt.ext
    local args   = { "ffmpeg", "-y", "-hide_banner", "-v", "error" }
    local seeks  = report.reads_from > report.start
    if seeks then append(args, { "-seek_timestamp", "1", "-ss", tostring(report.reads_from) }) end
    source.input(args, input_file, "-i")
    if fmt.whole and seeks then source.input(args, input_file, "-i") end
    append(args, maps(fmt, streams, seeks))
    append(args, { "-to", tostring(report.reads_to + after) })
    append(args, copy)
    append(args, fmt.flags or {})
    append(args, { "-f", fmt.muxer, output })
    return args, output
end

local function tags(list)
    local out = {}
    for k, v in pairs(list or {}) do
        local key = k:lower()
        if not muxer_tags[key] and not (key == "language" and v == "und") then out[#out + 1] = key .. "=" .. v end
    end
    table.sort(out)
    return table.concat(out, "\n")
end

local function flags(list)
    local out = {}
    for k, v in pairs(list or {}) do
        if v ~= 0 then out[#out + 1] = k end
    end
    table.sort(out)
    return table.concat(out, " ")
end

local function probe_streams(file)
    local data = probe.ffprobe_get_json(file, {
        "-show_data_hash", "md5",
        "-show_entries", "stream=codec_type,codec_name,codec_tag_string,extradata_hash,r_frame_rate,avg_frame_rate,initial_padding:stream_tags:stream_disposition:format_tags",
        "-of", "json"
    })
    local out = {}
    for i, s in ipairs(data and data.streams or {}) do
        out[i] = {
            kind    = string.format("%s:%s:%s:%s", s.codec_type or "", s.codec_name or "", s.codec_tag_string or "", s.extradata_hash or ""),
            rate    = s.codec_type == "video" and string.format("%s %s", s.r_frame_rate or "", s.avg_frame_rate or "") or "",
            padding = tostring(s.initial_padding or 0),
            tags    = tags(s.tags) .. "|" .. flags(s.disposition)
        }
    end
    out.tags = data and tags(data.format and data.format.tags) or ""
    return out
end

local checks = {
    { field = "kind",    reason = "extract_streams" },
    { field = "rate",    reason = "extract_frame_rate" },
    { field = "padding", reason = "extract_audio_delay" },
    { field = "tags",    reason = "extract_tags" }
}

local function compare(input_file, output, vfr)
    local want = probe_streams(input_file)
    local got  = probe_streams(output)
    if #want == 0 or #got ~= #want then return "extract_streams" end
    for _, check in ipairs(checks) do
        for i, s in ipairs(want) do
            if not (vfr and check.field == "rate") and got[i][check.field] ~= s[check.field] then return check.reason end
        end
    end
    if got.tags ~= want.tags then return "extract_tags" end
    return nil
end

function M.ext(report)
    local fmt = pick(report, report.streams or {})
    return fmt and "." .. fmt.ext
end

function M.smaller(input_file, report, duration)
    if not M.args(input_file, report, "") then return false end
    if not duration or duration <= 0 then return true end
    return report.reads_from > report.start or report.reads_to < report.start + duration
end

function M.report(input_file, report, duration)
    if not report or not M.smaller(input_file, report, duration) then return nil end
    local out = {}
    for _, key in ipairs(fields) do out[key] = report[key] end
    return out
end

function M.run(input_file, report, base, done)
    local args, output = M.args(input_file, report, base)
    local cancelled    = false
    if not args then
        done(nil, output)
        return function() end
    end
    local request = mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stderr = true
    }, function(_, res)
        if cancelled then return os.remove(output) end
        if not res or res.status ~= 0 then
            os.remove(output)
            return done(nil, "extract_failed", res and res.stderr)
        end
        probe.async(function() return compare(input_file, output, report.vfr) end, function(reason)
            if cancelled then return os.remove(output) end
            if not reason then return done(output) end
            os.remove(output)
            done(nil, reason)
        end)
    end)
    return function()
        cancelled = true
        if request then mp.abort_async_command(request) end
    end
end

return M
