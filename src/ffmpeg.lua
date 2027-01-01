local utils      = require 'mp.utils'
local probe      = require 'src.probe'
local encoders   = require 'src.encoders'
local effects    = require 'src.effects'
local resolution = require 'src.resolution'
local tracks     = require 'src.tracks'
local source     = require 'src.source'
local paths      = require 'src.paths'
local lang       = require 'src.lang'
local cut_out    = require 'src.cut_out'

local M = {}

local color_names = nil
local sub_clamp   = nil
local drops       = nil
local encoder_set = nil
local major       = nil

local function named_colors()
    if color_names then return color_names end
    color_names = {}
    local res = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-colors" }, cancellable = false })
    for name, hex in (res.stdout or ""):gmatch("(%a+)%s+#(%x+)") do color_names[name:lower()] = hex end
    return color_names
end

local function can_clamp_subs()
    if sub_clamp == nil then
        local res = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-h", "bsf=setts" }, cancellable = false })
        sub_clamp = (res.stdout or ""):match("%-duration%s") ~= nil
    end
    return sub_clamp
end

local function can_drop_packets()
    if drops == nil then
        local res = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-h", "bsf=noise" }, cancellable = false })
        drops     = (res.stdout or ""):match("%-drop%s") ~= nil
    end
    return drops and can_clamp_subs()
end

local function has_encoder(name)
    if not encoder_set then
        local res   = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-encoders" }, cancellable = false })
        encoder_set = {}
        for enc in (res.stdout or ""):gmatch("\n %S+ (%S+)") do encoder_set[enc] = true end
    end
    return next(encoder_set) == nil or encoder_set[name] == true
end

local function ffmpeg_major()
    if major == nil then
        local res = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-version" }, cancellable = false })
        major     = tonumber((res.stdout or ""):match("^ffmpeg version n?(%d+)%.")) or false
    end
    return major
end

function M.color_hex(text)
    local base, alpha = tostring(text):match("^([^@]*)@?(.*)$")
    local hex         = base:lower():match("^0x(%x+)$") or base:match("^#(%x+)$") or base:match("^(%x+)$") or named_colors()[base:lower()]
    if not hex or (#hex ~= 6 and #hex ~= 8) then return nil end
    if alpha == "" then return hex end
    local a = alpha:lower():match("^0x(%x%x?)$")
    a       = a and tonumber(a, 16) or (tonumber(alpha) and math.floor(tonumber(alpha) * 255 + 0.5))
    if not a or a < 0 or a > 255 then return nil end
    return string.format("%s%02X", hex:sub(1, 6), a)
end

local function display_size(s)
    local w = tonumber(s.width)
    local h = tonumber(s.height)
    if not w or not h or w <= 0 or h <= 0 then return nil end
    local sar_n, sar_d = tostring(s.sample_aspect_ratio or ""):match("^(%d+):(%d+)$")
    local sar          = 1
    if sar_n and tonumber(sar_n) > 0 and tonumber(sar_d) > 0 then sar = tonumber(sar_n) / tonumber(sar_d) end
    local rotation = 0
    for _, side in ipairs(s.side_data_list or {}) do
        if side.rotation then rotation = tonumber(side.rotation) or 0 end
    end
    if rotation == 0 and s.tags and s.tags.rotate then rotation = tonumber(s.tags.rotate) or 0 end
    if math.abs(rotation) % 180 == 90 then return { w = h, h = w, sar = 1 / sar } end
    return { w = w, h = h, sar = sar }
end

local function has_hdr10plus(input_file, index)
    local data = probe.ffprobe_get_json(input_file, {
        "-select_streams", "v:" .. index, "-read_intervals", "%+#1", "-show_frames", "-show_entries", "frame=side_data_list", "-print_format", "json"
    })
    for _, frame in ipairs(data and data.frames or {}) do
        for _, side in ipairs(frame.side_data_list or {}) do
            if (side.side_data_type or ""):find("HDR10+", 1, true) then return true end
        end
    end
    return false
end

local function get_media_info(input_file)
    local probe_data = probe.ffprobe_get_json(input_file, {
        "-show_streams", "-show_entries", "format=format_name,start_time,duration", "-print_format", "json"
    })

    local info = { audio = {}, video = {}, subs = {}, data = {}, attachments = 0, timecode = false, streams = {} }
    if not probe_data or not probe_data.streams then return info end
    local format     = probe_data.format or {}
    info.start       = tonumber(format.start_time)
    info.duration    = tonumber(format.duration)
    info.format_name = format.format_name

    for i, s in ipairs(probe_data.streams) do
        local index = tonumber(s.index) or i - 1
        local cover = s.disposition and s.disposition.attached_pic == 1
        info.streams[#info.streams + 1] = { type = cover and "cover" or s.codec_type, time_base = s.time_base }
        if s.tags and (s.tags.timecode or s.tags.TIMECODE) then info.timecode = true end
        if s.codec_type == "audio" then
            local title = s.tags and (s.tags.title or s.tags.TITLE)
            info.audio[#info.audio + 1] = { index = index, codec = s.codec_name, sample_rate = s.sample_rate, bit_rate = s.bit_rate, channels = tonumber(s.channels), title = title }
        elseif s.codec_type == "video" then
            local fps = nil
            if s.avg_frame_rate and s.avg_frame_rate ~= "0/0" and s.avg_frame_rate ~= "N/A" then fps = s.avg_frame_rate end
            local plus = not cover and s.color_transfer == "smpte2084" and has_hdr10plus(input_file, #info.video)
            info.video[#info.video + 1] = { index = index, codec = s.codec_name, cover = cover, fps = fps, rate = s.r_frame_rate, time_base = s.time_base, full_range = s.color_range == "pc", size = display_size(s), hdr10plus = plus }
        elseif s.codec_type == "subtitle" then
            info.subs[#info.subs + 1] = s.codec_name or ""
        elseif s.codec_type == "data" then
            if s.codec_tag_string == "tmcd" then info.timecode = true end
            info.data[#info.data + 1] = s.codec_tag_string or ""
        elseif s.codec_type == "attachment" then
            info.attachments = info.attachments + 1
        end
    end
    return info
end

local function codec_set(list)
    local set = {}
    for _, codec in ipairs(list) do set[codec] = true end
    return set
end

local pcm_codecs = { "pcm_s16le", "pcm_s24le", "pcm_s32le", "pcm_f32le", "pcm_u8" }

local function with_pcm(list)
    for _, codec in ipairs(pcm_codecs) do list[#list + 1] = codec end
    return codec_set(list)
end

local bitmap_subs = codec_set({ "hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle", "dvb_teletext", "xsub" })
local styled_subs = codec_set({ "ass", "ssa" })

local video_formats = {
    mkv  = { attachments = true, timecode = true, subs = "copy", convert = { mov_text = "subrip" } },
    mp4  = { timecode = true, data = codec_set({ "gpmd" }), subs = "mov_text" },
    webm = { video = codec_set({ "av1", "vp9", "vp8" }), timecode = true, encoder = "opus", codecs = codec_set({ "opus", "vorbis" }), subs = "webvtt" },
    mov  = { video = codec_set({ "h264", "hevc" }), timecode = true, data = codec_set({ "gpmd" }), encoder = "aac", codecs = with_pcm({ "aac", "mp3", "ac3", "eac3", "vorbis" }), subs = "mov_text" },
    m4v  = { video = codec_set({ "h264" }), encoder = "aac", codecs = codec_set({ "aac", "ac3", "eac3" }), subs = "mov_text" },
    avi  = { encoder = "aac", codecs = with_pcm({ "aac", "mp3", "flac", "ac3", "vorbis" }) },
    ts   = { subs = "dvb_subtitle" },
    flv  = { encoder = "aac", codecs = with_pcm({ "aac", "opus", "mp3", "flac", "ac3" }) },
    wmv  = { video = codec_set({ "h264", "av1", "vp9" }), encoder = "aac", codecs = with_pcm({ "aac", "mp3", "flac", "ac3", "vorbis" }) }
}

local old_flv = { encoder = "aac", codecs = with_pcm({ "aac", "mp3" }) }

local function sub_codec(fmt, codec)
    if not fmt or not fmt.subs then return nil end
    if fmt.subs == "copy" then return fmt.convert[codec] or "copy" end
    if bitmap_subs[codec] then return codec == fmt.subs and "copy" or nil end
    if fmt.subs == "dvb_subtitle" then return nil end
    return codec == fmt.subs and "copy" or fmt.subs
end

local audio_encoders = {
    opus   = "libopus",
    aac    = "aac",
    mp3    = "libmp3lame",
    flac   = "flac",
    vorbis = "libvorbis",
    pcm    = "pcm_s16le"
}

local channel_bitrates = { libopus = 256000, aac = 256000 }

local seek_margin = 10
local scan_max    = 512 * 1024 * 1024

local function seek_point(keyframe, mark)
    if not keyframe then return math.max(0, math.floor(mark - seek_margin)) end
    local point = math.ceil(keyframe * 1000) / 1000
    if point > mark then point = math.floor(keyframe * 1000) / 1000 end
    return point
end

local ogg_codecs ={ opus = true, vorbis = true, flac = true }
local wav_codecs = { pcm_s16le = true, pcm_s24le = true, pcm_s32le = true, pcm_f32le = true, pcm_u8 = true }

local audio_formats = {
    mka  = {},
    opus = { encoder = "opus",   codecs = { opus = true }, single = true },
    ogg  = { encoder = "opus",   codecs = ogg_codecs },
    oga  = { encoder = "opus",   codecs = ogg_codecs },
    m4a  = { encoder = "aac",    codecs = { aac = true, alac = true, ac3 = true, eac3 = true } },
    mp3  = { encoder = "mp3",    codecs = { mp3 = true },  single = true },
    aac  = { encoder = "aac",    codecs = { aac = true },  single = true },
    flac = { encoder = "flac",   codecs = { flac = true }, single = true },
    wav  = { encoder = "pcm",    codecs = wav_codecs,      single = true }
}

local video_order = { "mkv", "mp4", "mov", "webm", "m4v", "ts", "avi", "flv", "wmv" }
local audio_order = { "mka", "m4a", "ogg", "oga", "opus", "flac", "mp3", "aac", "wav" }

local function first_mix(out)
    for _, e in ipairs(out) do
        if e.kind == "mix" then return e end
    end
    return out[1]
end

local function needs_graph(out)
    local last = 0
    for _, e in ipairs(out) do
        if e.kind == "mix" or e.n <= last then return true end
        last = e.n
    end
    return false
end

local function add_loss(media_info, key, detail)
    local loss = media_info.loss_keys[key]
    if not loss then
        loss                                      = { key = key, details = {} }
        media_info.loss_keys[key]                 = loss
        media_info.losses[#media_info.losses + 1] = loss
    end
    if detail and detail ~= "" then
        for _, d in ipairs(loss.details) do
            if d == detail then return end
        end
        loss.details[#loss.details + 1] = detail
    end
end

local function kept_hdr10plus(media_info)
    for _, i in ipairs(media_info.video_pick) do
        if media_info.video[i + 1].hdr10plus then return true end
    end
    return false
end

local function deep_copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = deep_copy(v) end
    return out
end

local function select_streams(info, opts, output_file)
    local result, err = tracks.build(opts.tracks or "", #info.audio, #info.video)
    if not result then return nil, err end
    local ext       = (output_file:match("%.([a-zA-Z0-9]+)$") or ""):lower()
    info.ext        = ext
    info.losses     = {}
    info.loss_keys  = {}
    info.format     = audio_formats[ext] or video_formats[ext]
    if ext == "flv" and (ffmpeg_major() or 99) < 8 then info.format = old_flv end
    info.audio_only = audio_formats[ext] ~= nil
    info.single     = info.audio_only and info.format.single == true
    info.audio_out  = result.audio
    if info.single and #info.audio_out > 1 then
        add_loss(info, "loss_audio_tracks")
        info.audio_out = { first_mix(info.audio_out) }
    end
    info.a_titles   = {}
    for k, e in ipairs(info.audio_out) do info.audio_out[k], info.a_titles[k] = tracks.flatten(e) end
    info.has_mix    = needs_graph(info.audio_out)
    info.video_pick = {}
    if not info.audio_only then
        for i = 1, #info.video do
            if tracks.kept(result.video, i) then info.video_pick[#info.video_pick + 1] = i - 1 end
        end
    end
    info.a_meta     = info.audio_out[1] and info.audio[tracks.leaf(info.audio_out[1])] or nil
    info.a_choice   = audio_encoders[opts.audio_encoder] and opts.audio_encoder or nil
    info.a_bitrate  = (opts.audio_bitrate or "") ~= "" and opts.audio_bitrate or nil
    info.full_range = false
    info.v_fps      = nil
    info.v_size     = nil
    for k, i in ipairs(info.video_pick) do
        local v = info.video[i + 1]
        if k == 1 then
            info.full_range = v.full_range
            info.v_size     = v.size
        end
        if not info.v_fps then info.v_fps = v.fps end
    end
    return info
end

local function parse_fps(value)
    if type(value) == "number" then
        if value > 0 then return value end
        return nil
    end
    if type(value) ~= "string" then return nil end
    local num, den = value:match("^(%d+)/(%d+)$")
    if num then
        num = tonumber(num)
        den = tonumber(den)
        if num > 0 and den > 0 then return num / den end
        return nil
    end
    num = tonumber(value)
    if num and num > 0 then return num end
    return nil
end

local function count_frames(media_info, opts, input_file)
    if source.file(input_file) ~= input_file or paths.is_url(input_file) then return nil end
    local info   = utils.file_info(input_file)
    local length = media_info.duration
    if not info or not info.size or not length or length <= 0 then return nil end
    if info.size * (opts.mark_out - opts.mark_in) / length > scan_max then return nil end
    local total, gap = 0, nil
    local from       = opts.mark_in
    local ranges     = media_info.plan and media_info.plan.ranges or {}
    for i = 1, #ranges + 1 do
        local to                = ranges[i] and ranges[i].from or opts.mark_out
        local count, shortest = probe.frames(input_file, from, to)
        if not count then return nil end
        total = total + count
        if shortest then gap = math.min(gap or shortest, shortest) end
        from = ranges[i] and ranges[i].to
    end
    return total, gap
end

local function frame_timing(media_info, opts, input_file)
    local first = media_info.video[(media_info.video_pick[1] or -1) + 1]
    local rate  = first and parse_fps(first.rate)
    local fps   = first and parse_fps(first.fps)
    if not rate or not fps then return {} end
    local vfr      = math.abs(rate - fps) > fps * 0.005
    local matroska = media_info.format_name == "matroska,webm"
    if opts.fps_override or not (vfr or matroska) then return { vfr = vfr } end
    local count, gap = count_frames(media_info, opts, input_file)
    if gap and gap < 1 / rate - 0.0015 then vfr = true end
    return { vfr = vfr, frames = count, time_base = vfr and first.time_base or nil }
end

local function keyframe_frames(value, fps)
    if type(value) ~= "string" or value == "" then return nil end
    local secs = value:match("^([%d%.]+)s$")
    if secs then
        secs = tonumber(secs)
        if not secs or not fps or fps <= 0 then return nil end
        return math.max(1, math.floor(secs * fps + 0.5))
    end
    local frames = tonumber(value:match("^%d+$"))
    if frames and frames > 0 then return frames end
    return nil
end

local function deselect(args, kind, count, keep)
    local kept = {}
    for _, i in ipairs(keep) do kept[i] = true end
    for i = 0, count - 1 do
        if not kept[i] then
            table.insert(args, "-map") table.insert(args, string.format("-0:%s:%d", kind, i))
        end
    end
end

local function map_subs(args, media_info)
    local kept = 0
    for i, codec in ipairs(media_info.subs) do
        local out = sub_codec(media_info.format, codec)
        if out then
            if out ~= "copy" then
                table.insert(args, "-c:s:" .. kept) table.insert(args, out)
                if styled_subs[codec] then add_loss(media_info, "loss_sub_styles", codec) end
            end
            kept = kept + 1
        else
            table.insert(args, "-map") table.insert(args, string.format("-0:s:%d", i - 1))
            add_loss(media_info, "loss_subs", codec)
        end
    end
    media_info.subs_kept = kept
end

local function map_data(args, media_info)
    local fmt = media_info.format or {}
    for i, tag in ipairs(media_info.data) do
        if not (fmt.data and fmt.data[tag]) then
            table.insert(args, "-map") table.insert(args, string.format("-0:d:%d", i - 1))
            if tag ~= "tmcd" then add_loss(media_info, "loss_data", tag) end
        else
            media_info.data_kept = true
        end
    end
    if media_info.timecode and not fmt.timecode then add_loss(media_info, "loss_timecode") end
end

local function map_source(args, media_info, audio)
    table.insert(args, "-map") table.insert(args, media_info.audio_only and "0:a?" or "0")
    deselect(args, "a", #media_info.audio, audio)
    if media_info.audio_only then return end
    deselect(args, "v", #media_info.video, media_info.video_pick)
    map_data(args, media_info)
    if not (media_info.format and media_info.format.attachments) then
        table.insert(args, "-map") table.insert(args, "-0:t")
        if media_info.attachments > 0 then add_loss(media_info, "loss_attachments") end
    end
    map_subs(args, media_info)
end

local function check_video(media_info, codec_of)
    local fmt = media_info.format
    if not fmt or not fmt.video then return true end
    local pick   = {}
    local covers = 0
    for _, i in ipairs(media_info.video_pick) do
        local v     = media_info.video[i + 1]
        local codec = codec_of(v)
        if fmt.video[codec] then
            pick[#pick + 1] = i
        elseif v.cover then
            covers = covers + 1
        else
            return nil, lang.t("render_bad_video", { codec = codec, container = media_info.ext })
        end
    end
    media_info.video_pick = pick
    if covers > 0 then add_loss(media_info, "loss_covers") end
    return true
end

local function kept_audio(media_info)
    local out = {}
    for _, e in ipairs(media_info.audio_out) do out[#out + 1] = e.n - 1 end
    return out
end

local function audio_encoder(a_meta)
    local encoder = a_meta.codec
    if a_meta.codec     == "opus" then encoder   = "libopus"
    elseif a_meta.codec == "mp3" then encoder    = "libmp3lame"
    elseif a_meta.codec == "vorbis" then encoder = "libvorbis" end
    return encoder
end

local function fits(fmt, codec)
    return not fmt or not fmt.codecs or fmt.codecs[codec] == true
end

local function track_encoder(media_info, meta)
    local fmt    = media_info.format
    local choice = media_info.a_choice
    if choice and fits(fmt, choice == "pcm" and "pcm_s16le" or choice) then return audio_encoders[choice] end
    if fits(fmt, meta.codec) then return nil end
    return audio_encoders[fmt.encoder]
end

local function audio_codec_args(args, media_info, index, meta, force)
    local encoder  = track_encoder(media_info, meta)
    if encoder and not force and not media_info.a_choice then
        add_loss(media_info, "loss_audio", meta.codec)
    end
    local lossless = meta.codec == "flac" or meta.codec == "alac" or meta.codec:match("^pcm_")
    if not encoder and not force and (not media_info.a_bitrate or lossless) then return false end

    local suffix  = string.format(":%d", index)
    local same    = not encoder or encoder == audio_encoder(meta)
    local bitrate = media_info.a_bitrate
    encoder       = encoder or audio_encoder(meta)
    table.insert(args, "-c:a" .. suffix) table.insert(args, encoder)
    if same and meta.sample_rate and meta.sample_rate ~= "N/A" then
        table.insert(args, "-ar" .. suffix) table.insert(args, meta.sample_rate)
    end
    if encoder == "flac" or encoder:match("^pcm_") then return true end

    if not bitrate and same and meta.bit_rate and meta.bit_rate ~= "N/A" then bitrate = meta.bit_rate end
    if not bitrate and encoder == "libvorbis" then
        table.insert(args, "-q:a" .. suffix) table.insert(args, "10")
        return true
    end
    if not bitrate and encoder == "libmp3lame" then bitrate = "320k" end
    if not bitrate and channel_bitrates[encoder] then bitrate = tostring(channel_bitrates[encoder] * (meta.channels or 2)) end
    if bitrate then
        table.insert(args, "-b:a" .. suffix) table.insert(args, bitrate)
    end
    return true
end

local function cut_audio(args, media_info, index, meta, encoded)
    local plan = media_info.plan
    if not plan then return end
    if encoded then
        table.insert(args, "-filter:a:" .. index) table.insert(args, plan.audio_chain)
    else
        table.insert(args, "-bsf:a:" .. index) table.insert(args, cut_out.packet_filter(plan.audio[meta.index], plan.clock))
    end
end

local function renamed_chain(chain, suffix)
    return (chain:gsub("@(%w+)", "@%1" .. suffix))
end

local function track_title(media_info, k)
    local e = media_info.audio_out[k]
    return media_info.a_titles[k] or (e.kind == "mix" and e.name) or media_info.audio[tracks.leaf(e)].title
end

local function targets_track(targets, media_info, k)
    local title = (track_title(media_info, k) or ""):lower()
    for _, target in ipairs(targets) do
        if target.n == k or (target.name and target.name:lower() == title) then return true end
    end
    return false
end

local function track_chains(media_info, af_effects, af_tracks, trim)
    local chains = {}
    local same   = true
    local cut    = media_info.plan and media_info.plan.audio_chain
    for k = 1, #media_info.audio_out do
        local list = {}
        for i, f in ipairs(af_effects) do
            if not af_tracks[i] or targets_track(af_tracks[i], media_info, k) then
                list[#list + 1] = f
            else
                same = false
            end
        end
        if #list > 0 and trim then table.insert(list, 1, trim) end
        if cut and (#list > 0 or media_info.audio_out[k].kind == "mix") then table.insert(list, 1, cut) end
        chains[k] = #list > 0 and table.concat(list, ",") or nil
    end
    return chains, same
end

local function append_mixes(args, media_info, chains)
    local out   = media_info.audio_out
    local uses  = {}
    local pads  = {}
    local parts = {}
    local ids   = 0

    local function sources_of(e)
        local list = {}
        for k, input in ipairs(e.inputs) do list[k] = tracks.flatten(input) end
        return list
    end

    local function need(e)
        uses[e] = (uses[e] or 0) + 1
        if uses[e] == 1 and e.kind == "mix" then
            for _, input in ipairs(sources_of(e)) do need(input) end
        end
    end

    local function label()
        ids = ids + 1
        return "t" .. ids
    end

    local function split(src, e)
        if uses[e] == 1 then
            pads[e] = { src }
            return
        end
        local outs  = {}
        local names = ""
        for _ = 1, uses[e] do
            local l         = label()
            outs[#outs + 1] = l
            names           = names .. "[" .. l .. "]"
        end
        parts[#parts + 1] = string.format("[%s]asplit=%d%s", src, uses[e], names)
        pads[e]           = outs
    end

    local function emit(e)
        if pads[e] then return end
        if e.kind == "source" then return split("0:a:" .. (e.n - 1), e) end
        local list = sources_of(e)
        for _, input in ipairs(list) do emit(input) end
        local inputs = ""
        for _, input in ipairs(list) do inputs = inputs .. "[" .. table.remove(pads[input], 1) .. "]" end
        local l           = label()
        parts[#parts + 1] = string.format("%samix=inputs=%d:normalize=0[%s]", inputs, #e.inputs, l)
        split(l, e)
    end

    for k, e in ipairs(out) do
        if e.kind == "mix" or chains[k] then need(e) end
    end

    local maps = {}
    for k, e in ipairs(out) do
        local chain = chains[k]
        if e.kind == "source" and not chain then
            maps[k] = string.format("0:a:%d", e.n - 1)
        else
            emit(e)
            local pad = table.remove(pads[e], 1)
            if chain then
                parts[#parts + 1] = string.format("[%s]%s[aout%d]", pad, renamed_chain(chain, "t" .. (k - 1)), k)
                pad               = "aout" .. k
            end
            maps[k] = "[" .. pad .. "]"
        end
    end

    if #parts > 0 then
        table.insert(args, "-filter_complex") table.insert(args, table.concat(parts, ";"))
    end
    map_source(args, media_info, {})
    for k = 1, #out do
        table.insert(args, "-map") table.insert(args, maps[k])
    end

    local default = nil
    local cut     = media_info.plan and media_info.plan.audio_chain
    for k, e in ipairs(out) do
        local meta    = media_info.audio[tracks.leaf(e)]
        local title   = media_info.a_titles[k] or (e.kind == "mix" and e.name) or (chains[k] and chains[k] ~= cut and meta.title)
        local encoded = audio_codec_args(args, media_info, k - 1, meta, e.kind == "mix" or chains[k] ~= nil)
        if not chains[k] then cut_audio(args, media_info, k - 1, meta, encoded) end
        if e.kind == "mix" then default = default or k end
        if title then
            table.insert(args, "-metadata:s:a:" .. (k - 1)) table.insert(args, string.format("TITLE=%s", title))
        end
    end
    for k = 1, #out do
        table.insert(args, "-disposition:a:" .. (k - 1)) table.insert(args, k == default and "default" or "0")
    end
end

local function append_audio_effects(args, media_info, af_effects)
    map_source(args, media_info, kept_audio(media_info))
    if not media_info.a_meta then return end
    if #af_effects > 0 then
        table.insert(args, "-af") table.insert(args, table.concat(af_effects, ","))
    end
    for k, i in ipairs(kept_audio(media_info)) do
        local meta    = media_info.audio[i + 1]
        local encoded = audio_codec_args(args, media_info, k - 1, meta, #af_effects > 0)
        if #af_effects == 0 then cut_audio(args, media_info, k - 1, meta, encoded) end
        local title = media_info.a_titles[k]
        if title then
            table.insert(args, "-metadata:s:a:" .. (k - 1)) table.insert(args, string.format("TITLE=%s", title))
        end
    end
end

local function without_cuts(opts)
    local cuts, mark_in, mark_out = cut_out.normalize(opts.cut_outs, opts.mark_in, opts.mark_out)
    if mark_out <= mark_in then return nil end
    local out = {}
    for k, v in pairs(opts) do out[k] = v end
    out.mark_in  = mark_in
    out.mark_out = mark_out
    return out, cuts
end

local function plan_cuts(input_file, media_info, cuts, lossless)
    local video = {}
    local audio = {}
    for _, i in ipairs(media_info.video_pick) do
        local v = media_info.video[i + 1]
        if not v.cover then video[#video + 1] = v.index end
    end
    for _, a in ipairs(media_info.audio) do audio[#audio + 1] = a.index end
    return cut_out.plan(input_file, cuts, video, audio, lossless)
end

function M.build_args(opts, input_file, output_file, creation_time)
    local cuts = {}
    if opts.cut_outs and #opts.cut_outs > 0 then
        opts, cuts = without_cuts(opts)
        if not opts then return nil, lang.t("cut_out_all") end
    end
    local probed                 = opts.probed or get_media_info(input_file)
    local media_info, tracks_err = select_streams(deep_copy(probed), opts, output_file)
    if not media_info then return nil, tracks_err end
    local args     = { "ffmpeg", "-y", "-hide_banner" }
    local duration = opts.mark_out - opts.mark_in
    local out_fps  = nil
    local accurate = opts.accurate_cut or opts.lossless_cut or probed.format_name == "mpegts"
    local keyframe = accurate and probe.nearest_keyframe_at_or_before(input_file, opts.mark_in) or nil
    local coarse   = accurate and seek_point(keyframe, opts.mark_in) or 0

    local vf_effects = {}
    local af_effects = {}
    local af_tracks  = {}
    local function build_effects()
        if not opts.effects then return end
        local offset = accurate and opts.mark_in or 0
        vf_effects, af_effects, af_tracks = effects.build_filters(opts.effects, duration, offset, {
            full_range = media_info.full_range,
            fps        = parse_fps(opts.fps_override or media_info.v_fps)
        })
    end
    build_effects()
    local vf_resolution = {}
    if opts.resolution and media_info.v_size then
        local size         = media_info.v_size
        local step         = resolution.step(opts.video_encoder)
        local filters, err = resolution.filters(opts.resolution, size.w, size.h, size.sar, step)
        if not filters then return nil, err end
        vf_resolution = filters
    end
    local lossless = opts.lossless_cut and #vf_effects == 0 and #af_effects == 0 and #vf_resolution == 0
    local enc      = encoders.get(opts.video_encoder)
    local enc_name = enc.args("0", enc.preset)[2]
    if not lossless and #media_info.video_pick > 0 and not has_encoder(enc_name) then
        return nil, lang.t("render_no_encoder", { encoder = enc_name })
    end

    local fits_video, video_err = check_video(media_info, function(v)
        return lossless and v.codec or enc.codec
    end)
    if not fits_video then return nil, video_err end

    local filter_clock = accurate and 0 or opts.mark_in
    local skipped      = nil
    if #cuts > 0 then
        if not can_drop_packets() then return nil, lang.t("cut_out_old_ffmpeg") end
        local plan = plan_cuts(input_file, media_info, cuts, lossless)
        skipped    = plan.skipped
        duration   = duration - plan.total
        if #plan.ranges > 0 then
            media_info.plan  = plan
            plan.audio_chain = cut_out.audio_filter(plan.ranges, filter_clock, opts.mark_out)
            build_effects()
        end
    end
    local plan = media_info.plan

    local trimmed      = accurate and opts.mark_in > 0
    local chains, same = track_chains(media_info, af_effects, af_tracks, trimmed and "atrim=start=" .. tostring(opts.mark_in) or nil)
    if trimmed then
        if #vf_effects > 0 then table.insert(vf_effects, 1, "trim=start=" .. tostring(opts.mark_in)) end
        if #af_effects > 0 then table.insert(af_effects, 1, "atrim=start=" .. tostring(opts.mark_in)) end
    end
    if plan and #af_effects > 0 then table.insert(af_effects, 1, plan.audio_chain) end
    local at = (trimmed and #vf_effects > 0) and 2 or 1
    for i, f in ipairs(vf_resolution) do table.insert(vf_effects, at + i - 1, f) end

    local timing = lossless and {} or frame_timing(media_info, opts, input_file)

    table.insert(args, "-fflags") table.insert(args, "+genpts")

    local start      = media_info.start
    local base       = start and probe.base(input_file) or 0
    local reads_from = start
    local function seek_input(at)
        if start then
            at         = at + base
            reads_from = at
            table.insert(args, "-seek_timestamp") table.insert(args, "1")
        end
        table.insert(args, "-ss") table.insert(args, tostring(at))
    end

    local seek_in = opts.mark_in
    local cut_at  = seek_in
    if lossless then
        seek_in    = keyframe or opts.mark_in
        local prev = keyframe and seek_in > 0 and probe.nearest_keyframe_at_or_before(input_file, seek_in - 0.001) or nil
        coarse     = seek_point(prev, seek_in)
        cut_at     = nil
        if prev then cut_at = math.min(seek_in, math.floor((probe.keyframe_dts(input_file, seek_in) or seek_in) * 1000) / 1000) end
        if not keyframe then cut_at = seek_in end
    end

    local function read_input()
        source.input(args, input_file, "-i")
        local chapters = plan and probe.chapters(input_file) or {}
        if #chapters == 0 then return end
        table.insert(args, "-f") table.insert(args, "ffmetadata")
        table.insert(args, "-i") table.insert(args, cut_out.chapters(chapters, plan.ranges, filter_clock, opts.mark_out))
        table.insert(args, "-map_chapters") table.insert(args, "1")
    end

    if plan then plan.clock = accurate and (cut_at or 0) or opts.mark_in end
    if accurate then
        if coarse > 0 then
            table.insert(args, "-itsoffset") table.insert(args, tostring(coarse))
            seek_input(coarse)
        elseif start and math.abs(start - base) > 0.0005 then
            table.insert(args, "-itsoffset") table.insert(args, tostring(start - base))
        end
        read_input()
        if cut_at then
            table.insert(args, "-ss") table.insert(args, tostring(cut_at))
        end
        table.insert(args, "-to") table.insert(args, tostring(opts.mark_out))
    else
        seek_input(opts.mark_in)
        read_input()
        table.insert(args, "-ss") table.insert(args, "0")
        table.insert(args, "-t")  table.insert(args, tostring(opts.mark_out - opts.mark_in))
    end

    table.insert(args, "-avoid_negative_ts") table.insert(args, "make_zero")

    if creation_time then
        table.insert(args, "-metadata")
        table.insert(args, "creation_time=" .. creation_time)
    end

    if lossless then
        out_fps = parse_fps(media_info.v_fps)
        local codec_args = {
            "-c",            "copy",
            "-map_metadata", "0",
            "-metadata",     "ENCODED_BY=tachytome",
            "-metadata",     "TACHYTOME_MODE=Lossless"
        }
        for _, v in ipairs(codec_args) do table.insert(args, v) end
        local first = media_info.video[(media_info.video_pick[1] or -1) + 1]
        if media_info.ext == "avi" and first and first.codec == "h264" then
            table.insert(args, "-bsf:v") table.insert(args, "h264_mp4toannexb")
        end
        for k, i in ipairs(plan and media_info.video_pick or {}) do
            local v = media_info.video[i + 1]
            if not v.cover then
                local annexb = media_info.ext == "avi" and v.codec == "h264" and ",h264_mp4toannexb" or ""
                table.insert(args, "-bsf:v:" .. (k - 1)) table.insert(args, cut_out.packet_filter(plan.video[v.index], plan.clock) .. annexb)
            end
        end
        if media_info.has_mix or not same then
            append_mixes(args, media_info, chains)
        else
            append_audio_effects(args, media_info, af_effects)
        end
    else
        local video_args, quality_str = encoders.args(enc, opts.quality, opts.preset)
        local has_video               = #media_info.video_pick > 0
        local fps_value               = has_video and (opts.fps_override or media_info.v_fps) or nil

        local v_filters = {}
        if plan and has_video then v_filters[1] = cut_out.video_filter(plan.other, filter_clock, opts.mark_out) end
        if fps_value then out_fps = parse_fps(fps_value) end
        if has_video and opts.fps_override then v_filters[#v_filters + 1] = "fps=" .. opts.fps_override end
        if has_video and not opts.fps_override then
            table.insert(args, "-fps_mode") table.insert(args, "passthrough")
            if timing.time_base then
                table.insert(args, "-enc_time_base:v") table.insert(args, timing.time_base)
            end
        end
        for _, fx in ipairs(vf_effects) do v_filters[#v_filters + 1] = fx end
        if has_video and #v_filters > 0 then
            table.insert(args, "-vf")
            table.insert(args, table.concat(v_filters, ","))
        end

        table.insert(args, "-c") table.insert(args, "copy")
        table.insert(args, "-map_metadata") table.insert(args, "0")
        table.insert(args, "-metadata") table.insert(args, "ENCODED_BY=tachytome")
        table.insert(args, "-metadata") table.insert(args, "TACHYTOME_QUALITY=" .. quality_str)

        for _, v in ipairs(video_args) do table.insert(args, v) end

        local gop = keyframe_frames(opts.keyframe_interval, out_fps)
        if gop then
            table.insert(args, "-g") table.insert(args, tostring(gop))
        end

        if media_info.has_mix or not same then
            append_mixes(args, media_info, chains)
        else
            append_audio_effects(args, media_info, af_effects)
        end
    end

    local dropped = {}
    if not lossless and not enc.hdr10plus and kept_hdr10plus(media_info) then dropped[1] = { key = "loss_hdr10plus", details = {} } end

    if #media_info.losses > 0 and not opts.probed then
        media_info.supported = {}
        local alt_opts       = {}
        for k, v in pairs(opts) do alt_opts[k] = v end
        alt_opts.probed = probed
        for _, ext in ipairs(media_info.audio_only and audio_order or video_order) do
            if ext ~= media_info.ext then
                local alt_out                = output_file:gsub("%.[^%./\\]+$", "") .. "." .. ext
                local alt_args, _, alt_lossy = M.build_args(alt_opts, input_file, alt_out, creation_time)
                if alt_args and #alt_lossy.losses == 0 then media_info.supported[#media_info.supported + 1] = ext end
            end
        end
    end

    if plan and media_info.data_kept then
        table.insert(args, "-bsf:d") table.insert(args, cut_out.packet_filter(plan.other, plan.clock))
    end
    if plan and (media_info.subs_kept or 0) > 0 then
        table.insert(args, "-bsf:s") table.insert(args, cut_out.subtitle_filter(plan.ranges, plan.clock, opts.mark_out))
    elseif (media_info.subs_kept or 0) > 0 and can_clamp_subs() then
        local stop = opts.mark_out - (cut_at or 0)
        table.insert(args, "-bsf:s") table.insert(args, string.format("setts=duration=min(DURATION\\,%s/TB-PTS)", tostring(stop)))
    end

    table.insert(args, output_file)
    return args, out_fps, {
        losses     = media_info.losses,
        supported  = media_info.supported or {},
        container  = media_info.ext,
        dropped    = dropped,
        encoder    = enc.name,
        format     = media_info.format_name,
        start      = start,
        streams    = media_info.streams,
        reads_from = reads_from,
        reads_to   = start and opts.mark_out + base or nil,
        vfr        = timing.vfr,
        frames     = timing.frames,
        duration   = duration,
        cut_outs   = plan and plan.ranges or nil,
        skipped    = skipped
    }
end

return M
