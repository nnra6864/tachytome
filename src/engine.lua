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
local docs         = require 'src.docs'
local config_apply = require 'src.config_apply'
local effects      = require 'src.effects'
local resolution   = require 'src.resolution'
local tracks       = require 'src.tracks'
local cut_out      = require 'src.cut_out'
local build        = require 'src.build'
local losses       = require 'src.losses'
local capable      = require 'src.capable'
local file_lines   = require 'src.file_lines'
local download     = require 'src.download'
local join         = require 'src.join'
local join_match   = require 'src.join_match'
local extract      = require 'src.extract'
local daemon_entry = require 'src.daemon_entry'
local daemon_jobs  = require 'src.daemon_jobs'

local M = {}

function join.dir()
    return utils.join_path(platform.get_state_dir(), "daemon/joins")
end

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

local function read(file)
    local data    = probe.ffprobe_get_json(file, file_query)
    local streams = data and data.streams or {}
    if #streams == 0 then return false end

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
    return true
end

local function adopt_join(path)
    local folder = utils.split_path(path)
    if folder ~= utils.split_path(utils.join_path(join.dir(), "x")) then return end
    join.adopt({ input_file = path, joined = file_lines.read_json(path .. ".json") })
end

local function open(request)
    local path = paths.absolute(request.file)
    mp.set_property_native("path", path)
    mp.set_property_native("http-header-fields", request.headers or {})
    mp.set_property_native(paths.is_url(path) and "media-title" or "force-media-title", request.title or "")
    source.remember(path)
    adopt_join(path)
    if read(path) then return {} end
    if paths.is_url(path) then return { page = path } end
    return nil, refuse("file", lang.t("edit_open_failed", { name = path }))
end

local function downloads_dir()
    return utils.join_path(platform.get_state_dir(), "daemon/downloads")
end

local function had(d)
    for _, name in ipairs(utils.readdir(downloads_dir(), "files") or {}) do
        local got = name:match("%.json$") and file_lines.read_json(utils.join_path(downloads_dir(), name))
        if got and got.url == d.url and got.from == d.from and got.to == d.to and utils.file_info(got.file) then return got end
    end
end

local function fetch(request, url, done)
    local from, to = download.section(tonumber(request.mark_in) or 0, tonumber(request.mark_out))
    local base     = utils.join_path(downloads_dir(), request.id)
    local d        = { exe = download.exe(), url = url, from = from, to = to, base = base, progress_file = base .. ".progress" }
    local old      = had(d)
    if old then return done(old) end
    if not d.exe then return done(nil, refuse("ytdlp", lang.t("dep_no_manager", { name = "yt-dlp" }))) end

    platform.ensure_dir(downloads_dir())
    mp.set_property_native("user-data/tachytome/download", { file = d.progress_file, duration = to and to - from })
    download.start(d, function(got, err)
        if not got then return done(nil, refuse("download", lang.t("download_failed", { name = request.title or url, error = err }))) end
        got.url, got.from, got.to = url, from, to
        file_lines.write_json(got.file .. ".json", got)
        done(got)
    end)
end

local function open_download(request, got)
    mp.set_property_native("media-title", request.title or got.title or "")
    if read(got.file) then return {} end
    return nil, refuse("file", lang.t("edit_open_failed", { name = got.file }))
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

local function settings_of(request, got)
    local _, trash_path = platform.check_trash(platform.name)
    local path          = mp.get_property("path")
    local duration      = mp.get_property_number("duration", 0)
    local fps           = mp.get_property_number("container-fps")
    local last          = duration > 0 and duration + (got and got.start or 0) or 0
    state.trash_path    = trash_path
    state.mark_in       = math.max(0, number(request.mark_in, 0))
    state.mark_out      = number(request.mark_out, last)
    state.cut_outs      = request.cut_outs or {}
    if last > 0 then state.mark_out = math.min(last, state.mark_out) end

    local res, res_err     = resolution.snapshot()
    local kept, tracks_err = tracks.current()
    if res_err or not kept then return nil, refuse("option", res_err or tracks_err) end

    local settings = build.settings({
        input_file     = path,
        input_title    = paths.title(path),
        input_headers  = not got and source.has_headers(path) or nil,
        input_size     = mp.get_property_number("file-size"),
        input_duration = duration,
        output_file    = paths.resolve_absolute_path(request.output or "", state.opts, tracks.container()),
        mark_in        = state.mark_in,
        mark_out       = state.mark_out,
        cut_outs       = #state.cut_outs > 0 and cut_out.copy(state.cut_outs) or nil,
        resolution     = res,
        trash_path     = trash_path,
        joined         = join.of(path) and join.of(path).joined,
        device         = request.device
    }, path, fps)
    return got and download.settings(settings, got) or settings
end

local function exists(settings)
    local own = paths.same_path(paths.origin(settings.input_file), settings.output_file)
    return refuse("exists", lang.t(own and "render_exists_source" or "render_exists"), state.trash_path and { lang.t("render_overwrite_trash") } or {})
end

local function result_of(request, settings, off, start)
    if daemon_jobs.overwriter(settings.input_file) then
        return refuse("overwritten", lang.t("render_source_overwritten", { name = select(2, utils.split_path(settings.input_file)) }))
    end
    local job, err, level = build.checked_job(settings)
    if not job then return refuse(level == "warn" and "marks" or "render", err) end

    local entry   = daemon_entry.of(job)
    entry.needs   = daemon_jobs.needs(entry.args)
    local missing = capable.missing(entry.needs, job.settings.device)
    if missing then return refuse("device", missing) end

    local about  = { output = job.settings.output_file, name = job.settings.final_name, mark_in = job.settings.mark_in + start, mark_out = job.settings.mark_out + start, length = job.runtime.duration, turned_off = off }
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
    if request.check then out.job, out.taken = nil, nil end
    return out
end

local function crashed(err)
    return refuse("error", tostring(err))
end

local function or_refuse(done, err)
    done(type(err) == "table" and err or crashed(err))
end

local function build_job(request, off, got, done)
    probe.async(function()
        if got then
            local opened, err = open_download(request, got)
            if not opened then return nil, err end
        end
        return settings_of(request, got)
    end, function(settings, err)
        if not settings then return or_refuse(done, err) end
        local file = got and { path = settings.input_file, a = settings.mark_in, b = settings.mark_out }
        resolution.prepare(settings.resolution, function(res)
            settings.resolution = res
            probe.async(function() return result_of(request, settings, off, got and got.start or 0) end, function(out, why)
                done(out or crashed(why))
            end)
        end, file)
    end)
end

local function make(request, done)
    build.temp_seed = build.temp_seed .. "-" .. request.id
    probe.async(function()
        local err, off = apply(request)
        if err then return nil, err end
        local opened, why = open(request)
        if not opened then return nil, why end
        opened.off = off
        return opened
    end, function(opened, err)
        if not opened then return or_refuse(done, err) end
        if not opened.page then return build_job(request, opened.off, nil, done) end
        if request.check then return done({ ok = true, page = true }) end
        fetch(request, opened.page, function(got, why)
            if not got then return done(why) end
            build_job(request, opened.off, got, done)
        end)
    end)
end

local function name_of(file)
    return select(2, utils.split_path(file))
end

local function clip_of(file)
    local clip = join_match.info(file)
    if not clip then return nil, refuse("file", lang.t("join_unreadable", { name = name_of(file) })) end
    return clip
end

local function picked(files)
    local clips = {}
    for i, file in ipairs(files) do
        local clip, err = clip_of(file)
        if not clip then return nil, err end
        if not join_match.same_format(clip, clips[1] or clip) then return nil, refuse("join", lang.t("join_format", { name = name_of(file) })) end
        clips[i] = clip
    end
    if #clips < 2 then return nil, refuse("join", lang.t("join_need_more")) end
    return clips
end

local function found_around(files)
    local clip, err = clip_of(files[1])
    if not clip then return nil, err end
    local chain = join_match.chain(clip, join_match.nearby(files[1], files))
    if #chain < 2 then return nil, refuse("join", lang.t("join_nothing")) end
    return chain
end

local function join_files(request, done)
    local files = {}
    for i, file in ipairs(request.files) do files[i] = paths.absolute(file) end
    probe.async(function()
        local clips, err = (request.auto and found_around or picked)(files)
        if not clips then return nil, err end
        local kept, links = join_match.connect(clips)
        if #kept < 2 then return nil, refuse("join", lang.t("join_all_inside", { name = name_of(kept[1].file) })) end
        return { clips = kept, links = links }
    end, function(found, err)
        if not found then return or_refuse(done, err) end
        join.start(found.clips, found.links, function(output, result)
            if not output then return done(refuse("join", result)) end
            local joined = join.of(output).joined
            file_lines.write_json(output .. ".json", joined)
            done({ ok = true, file = output, seams = result, files = paths.sources({ joined = joined }) })
        end, request.id)
    end)
end

local function cut(request, done)
    local settings = request.settings
    extract.run(settings.input_file, settings.extract, request.base, function(path, reason, stderr)
        done(path and { ok = true, path = path } or refuse(reason, stderr))
    end)
end

local sections = { output = true, video = true, audio = true, resolution = true, tracks = true, effects = true }

local function values_of(key, enc)
    if key == "video_encoder" then return options.encoder_names() end
    if key == "audio_encoder" then return options.audio_encoders end
    if key == "preset" then return enc.presets end
    return options.choices(key)
end

local function choices_of(key, enc)
    local out = {}
    if type(conf.default(key)) == "boolean" then
        return { { value = true, name = options.value_name(key, "yes") }, { value = false, name = options.value_name(key, "no") } }
    end
    if key == "effects_presets" then
        for i, preset in ipairs(effects.all()) do out[i] = { value = preset.name, name = effects.title(preset) } end
        return out
    end
    local values = values_of(key, enc)
    if not values then return nil end
    for i, value in ipairs(values) do
        out[i] = { value = value, name = options.value_name(key, value) }
        if key == "video_encoder" then
            out[i].about = options.encoder_detail(options.encoder(value))
            out[i].note  = capable.note(value)
        end
    end
    return out
end

local function option_of(key)
    local enc   = options.encoder(state.opts.video_encoder)
    local range = key == "quality" and enc or options.ranges[key] or {}
    return {
        key          = key,
        name         = options.name(key),
        about        = docs.option(key),
        section      = conf.section(key),
        section_name = options.section(key),
        type         = type(conf.default(key)),
        value        = state.opts[key],
        default      = conf.default(key),
        choices      = choices_of(key, enc),
        min          = range.min,
        max          = range.max
    }
end

local function describe(request, done)
    local err = apply(request)
    if err then return done(err) end
    local list, presets = {}, {}
    for _, key in ipairs(conf.keys()) do
        if sections[conf.section(key)] then list[#list + 1] = option_of(key) end
    end
    for i, name in ipairs(config_apply.names()) do
        local set = {}
        for k, item in ipairs(config_apply.values(name)) do set[k] = { key = item.key, name = options.name(item.key), value = item.val, shown = options.shown(item.key, item.val) } end
        presets[i] = { name = name, options = set }
    end
    done({ ok = true, options = list, presets = presets })
end

local requests = {
    make     = make,
    join     = join_files,
    cut      = cut,
    describe = describe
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
