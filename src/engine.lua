local conf = require 'src.conf'
conf.hold  = true

local mp           = require 'mp'
local utils        = require 'mp.utils'
local platform     = require 'src.platform'
local paths        = require 'src.paths'
local source       = require 'src.source'
local probe        = require 'src.probe'
local state        = require 'src.state'
local lang         = require 'src.lang'
local encoders     = require 'src.encoders'
local options      = require 'src.options'
local config_apply = require 'src.config_apply'
local effects      = require 'src.effects'
local resolution   = require 'src.resolution'
local tracks       = require 'src.tracks'
local cut_out      = require 'src.cut_out'
local build        = require 'src.build'
local losses       = require 'src.losses'
local capable      = require 'src.capable'
local daemon_entry = require 'src.daemon_entry'
local daemon_jobs  = require 'src.daemon_jobs'

local M = {}

local kinds = { video = "video", audio = "audio", subtitle = "sub" }

local file_query = {
    "-show_entries",
    "format=format_name,start_time,duration,size:stream=index,codec_type,codec_name,width,height,sample_aspect_ratio,avg_frame_rate,r_frame_rate,bit_rate,channels,sample_rate"
        .. ":stream_tags=title,language:stream_disposition=default,attached_pic:stream_side_data=rotation",
    "-of", "json"
}

local function refuse(code, text, lines)
    return { ok = false, code = code, text = text, lines = lines }
end

local function ratio(text, separator)
    local a, b = (text or ""):match("^(%d+)" .. separator .. "(%d+)$")
    a, b       = tonumber(a), tonumber(b)
    return a and b and a > 0 and b > 0 and a / b or nil
end

local function rotation(stream)
    for _, data in ipairs(stream.side_data_list or {}) do
        if tonumber(data.rotation) then return data.rotation % 360 end
    end
    return 0
end

local function track_list(streams)
    local list, ids = {}, {}
    for _, s in ipairs(streams) do
        local kind = kinds[s.codec_type]
        if kind then
            ids[kind]       = (ids[kind] or 0) + 1
            local tags      = s.tags or {}
            local flags     = s.disposition or {}
            list[#list + 1] = {
                id                      = ids[kind],
                type                    = kind,
                codec                   = s.codec_name,
                title                   = tags.title,
                lang                    = tags.language,
                default                 = flags.default == 1,
                albumart                = flags.attached_pic == 1,
                image                   = flags.attached_pic == 1,
                external                = false,
                ["ff-index"]            = s.index,
                ["demux-bitrate"]       = tonumber(s.bit_rate),
                ["demux-channel-count"] = s.channels,
                ["demux-samplerate"]    = tonumber(s.sample_rate)
            }
        end
    end
    return list
end

local function first_video(streams)
    for _, s in ipairs(streams) do
        if s.codec_type == "video" and not (s.disposition and s.disposition.attached_pic == 1) then return s end
    end
end

local function open(request)
    local path = paths.absolute(request.file)
    mp.set_property_native("path", path)
    mp.set_property_native("http-header-fields", request.headers or {})
    mp.set_property_native(paths.is_url(path) and "media-title" or "force-media-title", request.title or "")
    source.remember(path)

    local data    = probe.ffprobe_get_json(path, file_query)
    local streams = data and data.streams or {}
    if #streams == 0 then return refuse("file", lang.t("edit_open_failed", { name = path })) end

    local format = data.format or {}
    local video  = first_video(streams)
    mp.set_property_native("duration", tonumber(format.duration))
    mp.set_property_native("file-size", tonumber(format.size))
    mp.set_property_native("demuxer-start-time", probe.base_of(format))
    mp.set_property_native("track-list", track_list(streams))
    if video then
        mp.set_property_native("container-fps", ratio(video.avg_frame_rate, "/") or ratio(video.r_frame_rate, "/"))
        mp.set_property_native("video-params", { w = video.width, h = video.height, par = ratio(video.sample_aspect_ratio, ":") or 1, rotate = rotation(video) })
    end
end

local function check_option(key, val)
    if conf.default(key) == nil then return nil, refuse("option", lang.t("engine_unknown_option", { key = key })) end
    local text       = conf.format(val)
    local value      = conf.parse_value(key, text)
    local ok, reason = value ~= nil, nil
    if ok then ok, reason = options.valid(key, text, state.opts.video_encoder) end
    if ok then return value end
    local vars = { label = options.name(key), value = text, reason = reason }
    return nil, refuse("option", lang.t(reason and "value_invalid_reason" or "value_invalid", vars))
end

local function check_effects()
    for name in state.opts.effects_presets:gmatch("[^,]+") do
        name = name:match("^%s*(.-)%s*$")
        if name ~= "" and not effects.preset(name) then return refuse("option", lang.t("effects_unknown", { name = name })) end
    end
end

local function use_encoder(name, wanted)
    local enc = encoders.find(name)
    if not enc then return end
    state.set("video_encoder", enc.name)
    if wanted.quality == nil then state.set("quality", enc.quality) end
    if wanted.preset == nil then state.set("preset", enc.preset) end
end

local function apply(request)
    local unknown = config_apply.use(request.presets or {})
    if unknown then return refuse("preset", lang.t("engine_unknown_preset", { name = unknown })) end

    local wanted, known, off = request.options or {}, {}, {}
    for _, key in ipairs(conf.keys()) do known[key] = true end
    for key in pairs(wanted) do
        if not known[key] then return refuse("option", lang.t("engine_unknown_option", { key = key })) end
    end
    if wanted.video_encoder ~= nil then
        local _, err = check_option("video_encoder", wanted.video_encoder)
        if err then return err end
        use_encoder(wanted.video_encoder, wanted)
    end
    for _, key in ipairs(conf.keys()) do
        if wanted[key] ~= nil and key ~= "video_encoder" then
            local value, err = check_option(key, wanted[key])
            if err then return err end
            for _, other in ipairs(state.set(key, value)) do off[#off + 1] = other end
        end
    end
    if wanted.effects_presets ~= nil then
        effects.seed()
        local err = check_effects()
        if err then return err end
    end
    return nil, off
end

local function number(val, default)
    return tonumber(val) or default
end

local function settings_of(request)
    local err, off = apply(request)
    err            = err or open(request)
    if err then return nil, err end

    local _, trash_path = platform.check_trash(platform.name)
    local path          = mp.get_property("path")
    local duration      = mp.get_property_number("duration", 0)
    local fps           = mp.get_property_number("container-fps")
    state.trash_path    = trash_path
    state.mark_in       = math.max(0, number(request.mark_in, 0))
    state.mark_out      = duration > 0 and math.min(duration, number(request.mark_out, duration)) or number(request.mark_out, 0)
    state.cut_outs      = request.cut_outs or {}

    local res, res_err     = resolution.snapshot()
    local kept, tracks_err = tracks.current()
    if res_err or not kept then return nil, refuse("option", res_err or tracks_err) end

    return build.settings({
        input_file     = path,
        input_title    = paths.title(path),
        input_headers  = source.has_headers(path) or nil,
        input_size     = mp.get_property_number("file-size"),
        input_duration = duration,
        output_file    = paths.resolve_absolute_path(request.output or "", state.opts, tracks.container()),
        mark_in        = state.mark_in,
        mark_out       = state.mark_out,
        cut_outs       = #state.cut_outs > 0 and cut_out.copy(state.cut_outs) or nil,
        resolution     = res,
        trash_path     = trash_path,
        device         = request.device
    }, path, fps), nil, off
end

local function exists(settings)
    local own = paths.same_path(paths.origin(settings.input_file), settings.output_file)
    return refuse("exists", lang.t(own and "render_exists_source" or "render_exists"), state.trash_path and { lang.t("render_overwrite_trash") } or {})
end

local function result_of(request, settings, off)
    if daemon_jobs.overwriter(settings.input_file) then
        return refuse("overwritten", lang.t("render_source_overwritten", { name = select(2, utils.split_path(settings.input_file)) }))
    end
    local job, err, level = build.checked_job(settings)
    if not job then return refuse(level == "warn" and "marks" or "render", err) end

    local entry   = daemon_entry.of(job)
    entry.needs   = daemon_jobs.needs(entry.args)
    local missing = capable.missing(entry.needs, job.settings.device)
    if missing then return refuse("device", missing) end

    local about  = { output = job.settings.output_file, name = job.settings.final_name, mark_in = job.settings.mark_in, mark_out = job.settings.mark_out, length = job.runtime.duration, turned_off = off }
    local report = job.runtime.losses
    local taken  = exists(job.settings)
    local out    = nil
    if losses.any(report) and not request.accept_losses then
        out = refuse("losses", lang.t("render_losses_title"), losses.lines(report))
    elseif not request.overwrite and (utils.file_info(about.output) or daemon_jobs.overwriter(about.output)) then
        out = taken
    else
        entry.id    = request.id
        entry.owner = request.client
        out         = { ok = true, job = entry, taken = not request.overwrite and taken or nil }
    end
    for key, val in pairs(about) do out[key] = val end
    return out
end

local function crashed(err)
    return refuse("error", tostring(err))
end

local function make(request, done)
    probe.async(function()
        local settings, err, off = settings_of(request)
        return settings and { settings = settings, off = off }, err
    end, function(made, err)
        if not made then return done(type(err) == "table" and err or crashed(err)) end
        local settings = made.settings
        resolution.prepare(settings.resolution, function(res)
            settings.resolution = res
            probe.async(function() return result_of(request, settings, made.off) end, function(out, why)
                done(out or crashed(why))
            end)
        end)
    end)
end

local requests = {
    make = make
}

function M.run(request, done)
    local language = request.options and request.options.language
    if type(language) == "string" and options.valid("language", language) then state.set("language", language) end
    lang.load(function()
        local run = requests[request.type]
        if not run then return done(crashed("no request " .. tostring(request.type))) end
        run(request, done)
    end)
end

return M
