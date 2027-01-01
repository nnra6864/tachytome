local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local paths    = require 'src.paths'
local probe    = require 'src.probe'
local process  = require 'src.process'
local fmt      = require 'src.fmt'
local ffmpeg   = require 'src.ffmpeg'
local effects  = require 'src.effects'
local join     = require 'src.join'
local state    = require 'src.state'
local lang     = require 'src.lang'

local M = {}

local temp_seq  = 0
local temp_seed = string.format("%d-%d-%d-%d", os.time(), math.floor(mp.get_time() * 1000), utils.getpid(), process.instance)

M.temp_prefix = ".tachytome_tmp_"

M.setting_keys = {
    "input_file", "input_title", "input_headers", "output_file", "final_name", "mark_in", "mark_out", "input_duration", "input_size",
    "video_encoder", "quality", "preset", "fps_override", "keyframe_interval", "effects", "resolution",
    "lossless_cut", "accurate_cut", "audio_encoder", "audio_bitrate", "tracks", "trash_source", "trash_path",
    "space_replacement", "show_stats_screen", "show_stats_terminal", "stats_osd_time", "download", "device", "joined", "cut_outs"
}

local option_keys = {
    "video_encoder", "quality", "preset", "lossless_cut", "accurate_cut", "audio_encoder", "audio_bitrate", "tracks",
    "space_replacement", "show_stats_screen", "show_stats_terminal", "stats_osd_time"
}

function M.copy_settings(settings)
    local out = {}
    for _, key in ipairs(M.setting_keys) do out[key] = settings[key] end
    return out
end

function M.fps(source_fps)
    local num = tonumber(state.opts.fps)
    if not num or (source_fps and math.abs(num - source_fps) < 0.01) then return nil end
    return num
end

function M.source_keyframes(path, source_fps, peek)
    if not path or not source_fps or source_fps <= 0 then return nil end

    local interval, ready = nil, true
    if peek then
        interval, ready = probe.peek_keyframe_interval(path)
    else
        interval = probe.get_keyframe_interval(path)
    end
    if not ready then return nil, nil, true end
    if not interval then return nil end

    local frames = math.floor(interval * source_fps + 0.5)
    if frames < 2 or frames < source_fps then return nil end
    return frames / source_fps, source_fps
end

function M.keyframe_interval(path, source_fps)
    if state.opts.keyframe_interval ~= "" then return state.opts.keyframe_interval end
    local secs = M.source_keyframes(path, source_fps)
    return secs and fmt.format_fps(secs) .. "s" or ""
end

function M.settings(file, path, source_fps)
    local out = {}
    for key, val in pairs(file) do out[key] = val end
    for _, key in ipairs(option_keys) do out[key] = state.opts[key] end
    out.fps_override      = M.fps(source_fps)
    out.keyframe_interval = M.keyframe_interval(path, source_fps)
    out.effects           = state.opts.effects_enabled and effects.snapshot() or nil
    out.trash_source      = state.opts.trash_source and not paths.is_url(path) and not file.download
    return out
end

local function next_temp_id()
    temp_seq = temp_seq + 1
    return temp_seed .. "-" .. tostring(temp_seq)
end

function M.temp_path_for(output_file, temp_id)
    local dir, _ = utils.split_path(output_file)
    local ext    = output_file:match("(%.[a-zA-Z0-9]+)$") or ".mkv"
    return utils.join_path(dir, M.temp_prefix .. temp_id .. ext)
end

function M.job(settings)
    settings               = M.copy_settings(settings)
    join.adopt(settings)
    settings.video_encoder = settings.video_encoder or state.opts.video_encoder

    local creation_time         = probe.get_creation_time(paths.origin(settings.input_file))
    local args, out_fps, losses = ffmpeg.build_args(settings, settings.input_file, settings.output_file, creation_time)
    if not args then return nil, out_fps end

    local in_info       = utils.file_info(settings.input_file)
    local temp_id       = next_temp_id()
    local duration      = losses and losses.duration or (tonumber(settings.mark_out) or 0) - (tonumber(settings.mark_in) or 0)
    settings.input_size = (in_info and in_info.size) or settings.input_size or 0
    settings.final_name = settings.final_name or select(2, utils.split_path(settings.output_file))

    return {
        settings = settings,
        runtime  = {
            args             = args,
            output_arg_index = #args,
            temp_id          = temp_id,
            temp_file        = M.temp_path_for(settings.output_file, temp_id),
            duration         = duration,
            total_frames     = losses and losses.frames or (out_fps and out_fps > 0 and duration > 0) and math.ceil(duration * out_fps) or nil,
            losses           = losses or { losses = {}, supported = {} }
        }
    }
end

function M.job_async(settings, on_done)
    probe.async(function() return M.job(settings) end, on_done)
end

function M.checked_job(settings)
    local seek_in = probe.resolve_mark_in(settings.mark_in, settings.lossless_cut, settings.input_file)
    if settings.mark_out <= seek_in then
        return nil, lang.t("render_invalid_marks", { mark_in = fmt.format_time(seek_in), mark_out = fmt.format_time(settings.mark_out) }), "warn"
    end
    platform.ensure_dir((utils.split_path(settings.output_file)))
    return M.job(settings)
end

return M
