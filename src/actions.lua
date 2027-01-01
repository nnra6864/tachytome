local mp            = require 'mp'
local utils         = require 'mp.utils'
local paths         = require 'src.paths'
local probe         = require 'src.probe'
local fmt           = require 'src.fmt'
local effects       = require 'src.effects'
local resolution    = require 'src.resolution'
local ui_input      = require 'src.ui_input'
local ui_list       = require 'src.ui_list'
local ui_confirm    = require 'src.ui_confirm'
local queue_manager = require 'src.queue_manager'
local queue_edit    = require 'src.queue_edit'
local capable       = require 'src.capable'
local dev           = require 'src.dev'
local render        = require 'src.render'
local trash         = require 'src.trash'
local stats         = require 'src.stats'
local state         = require 'src.state'
local notify        = require 'src.notify'
local theme         = require 'src.theme'
local ui_goto       = require 'src.ui_goto'
local ui_effects    = require 'src.ui_effects'
local ui_resolution = require 'src.ui_resolution'
local ui_tracks     = require 'src.ui_tracks'
local ui_join       = require 'src.ui_join'
local join          = require 'src.join'
local cut_out       = require 'src.cut_out'
local cut_skip      = require 'src.cut_skip'
local ui_cut_outs   = require 'src.ui_cut_outs'
local tracks        = require 'src.tracks'
local ui_configs    = require 'src.ui_configs'
local ui_settings   = require 'src.ui_settings'
local ui_menus      = require 'src.ui_menus'
local ui_packs      = require 'src.ui_packs'
local ui_devices    = require 'src.ui_devices'
local packs         = require 'src.packs'
local config_apply  = require 'src.config_apply'
local ui_layers     = require 'src.ui_layers'
local options       = require 'src.options'
local updater       = require 'src.updater'
local conf          = require 'src.conf'
local lang          = require 'src.lang'
local source        = require 'src.source'
local queue         = require 'src.queue'
local ytdl          = require 'src.ytdl'
local deps          = require 'src.deps'
local live_devices  = require 'src.daemon_devices'

local M = {}

local any_device = ""

local function on_off(val)
    return lang.t(val and "value_on" or "value_off")
end

local function notify_set(name, value)
    notify.show(lang.t("value_set", { label = lang.t("menu_" .. name), value = value }))
end

local function warn_invalid(name, value)
    notify.show(lang.t("value_invalid", { label = lang.t("menu_" .. name), value = value }), true, "warn")
end

function M.goto_prompt(on_complete)
    ui_goto.show(on_complete, {
        { key = "i", label = lang.t("menu_mark_in"),  get_val = M.get_mark_in_display,  action = function() M.goto_mark(0) end },
        { key = "o", label = lang.t("menu_mark_out"), get_val = M.get_mark_out_display, action = function() M.goto_mark(1) end }
    })
end

function M.mark(place)
    local time = mp.get_property_number("time-pos", 0)
    if place == 0 then
        state.mark_in = time
        notify_set("mark_in", fmt.format_time(time))
    elseif place == 1 then
        state.mark_out = time
        notify_set("mark_out", fmt.format_time(time))
    end
    ui_goto.check_marks()
end

function M.cut_out()
    if not mp.get_property("path") then return notify.show(lang.t("no_video"), true, "error") end
    local time = mp.get_property_number("time-pos", 0)
    if mp.get_property_bool("eof-reached") then time = mp.get_property_number("duration", time) end
    if not state.cut_from then
        state.cut_from = time
        return notify.show(lang.t("cut_out_started", { from = fmt.format_time(time) }), true)
    end
    local from, to = math.min(state.cut_from, time), math.max(state.cut_from, time)
    if to - from < 0.001 then return notify.show(cut_out.open_text(from), true, "warn") end
    table.insert(state.cut_outs, 1, { from = from, to = to })
    state.cut_from = nil
    cut_skip.sync()
    notify.show(lang.t("cut_out_added", { from = fmt.format_time(from), to = fmt.format_time(to) }), true)
end

function M.show_cut_outs(on_complete)
    if state.cut_from or #state.cut_outs > 0 then return ui_cut_outs.show(mp.get_property("path"), on_complete) end
    notify.show(lang.t("cut_out_none"), true)
    if on_complete then on_complete() end
end

function M.get_cut_outs_display()
    local on = 0
    for _, c in ipairs(state.cut_outs) do
        if not c.off then on = on + 1 end
    end
    return on
end

function M.get_cut_out_display()
    return fmt.format_time(state.cut_from) .. " -"
end

function M.goto_mark(place)
    local time = place == 0 and M.get_resolved_mark_in() or state.mark_out
    mp.commandv("osd-bar", "seek", time, "absolute")
    notify_set("goto", fmt.format_time(time))
end

function M.set_mark(place, on_complete)
    ui_goto.show(on_complete, nil, place)
end

function M.set_quality(on_complete, tips)
    local enc = options.encoder(state.opts.video_encoder)

    ui_input.show({
        title     = lang.t("menu_quality"),
        current   = state.opts.quality,
        hint      = lang.t("hint_quality", { label = options.quality_label(enc), min = enc.min, max = enc.max, range = options.range_hint(enc), recommended = enc.quality }),
        tips      = tips,
        on_cancel = on_complete,
        on_submit = function(input)
            local num = tonumber(input)
            if num and num >= enc.min and num <= enc.max then
                state.set("quality", num)
                notify_set("quality", num)
            elseif input ~= "" then
                warn_invalid("quality", input)
            end
            if on_complete then on_complete() end
        end
    })
end

function M.set_preset(on_complete, tips)
    local enc = options.encoder(state.opts.video_encoder)

    ui_list.show(string.format("%s (%s)", lang.t("menu_preset"), enc.name), enc.presets, tostring(state.opts.preset), function(val)
        state.set("preset", val)
        notify_set("preset", val)
        if on_complete then on_complete() end
    end, on_complete, {
        detail = function(i) return enc.presets[i] == enc.preset and lang.t("value_recommended") or "" end,
        tips   = tips
    })
end

local function get_source_fps()
    return mp.get_property_number("container-fps")
end

local function format_fps(val)
    local s = string.format("%.3f", val)
    if s:find(".", 1, true) then s = s:gsub("0+$", ""):gsub("%.$", "") end
    return s
end

function M.get_fps()
    local num = tonumber(state.opts.fps)
    local src = get_source_fps()
    if not num or (src and math.abs(num - src) < 0.01) then return nil end
    return num
end

function M.get_fps_display()
    local num = tonumber(state.opts.fps)
    if num then return format_fps(num) end
    local src = get_source_fps()
    if src and src > 0 then return format_fps(src) end
    return lang.t("value_source")
end

function M.set_fps(on_complete)
    ui_input.show({
        title     = lang.t("menu_fps"),
        current   = M.get_fps_display(),
        hint      = lang.t("hint_fps"),
        on_cancel = on_complete,
        on_submit = function(input)
            local num = tonumber(input)

            if input == "" then
                state.set("fps", "")
                notify_set("fps", M.get_fps_display())
            elseif options.valid("fps", input) then
                state.set("fps", format_fps(num))
                notify_set("fps", M.get_fps_display())
            else
                warn_invalid("fps", input)
            end
            if on_complete then on_complete() end
        end
    })
end

local function valid_keyframe_interval(val)
    local num = tonumber(val:match("^%d+$") or val:match("^([%d%.]+)s$"))
    return num ~= nil and num > 0
end

local function source_keyframes(peek)
    local path = mp.get_property("path")
    local fps  = get_source_fps()
    if not path or not fps or fps <= 0 then return nil end

    local interval, ready = nil, true
    if peek then
        interval, ready = probe.peek_keyframe_interval(path)
    else
        interval = probe.get_keyframe_interval(path)
    end
    if not ready then return nil, nil, true end
    if not interval then return nil end

    local frames = math.floor(interval * fps + 0.5)
    if frames < 2 or frames < fps then return nil end
    return frames / fps, fps
end

local function keyframe_seconds(val, fps)
    local secs = tonumber(val:match("^([%d%.]+)s$") or "")
    if secs then return secs end
    local frames = tonumber(val:match("^%d+$") or "")
    if frames and fps then return frames / fps end
    return nil
end

function M.get_keyframe_interval()
    if state.opts.keyframe_interval ~= "" then return state.opts.keyframe_interval end
    local secs = source_keyframes()
    if secs then return format_fps(secs) .. "s" end
    return ""
end

function M.get_keyframes_display()
    if state.opts.keyframe_interval ~= "" then return state.opts.keyframe_interval end
    local secs, _, pending = source_keyframes(true)
    if pending then return lang.t("value_detecting") end
    if secs then return format_fps(secs) .. "s" end
    return lang.t("value_default")
end

function M.set_keyframes(on_complete, tips)
    local current = M.get_keyframe_interval()
    if current == "" then current = lang.t("value_default") end
    ui_input.show({
        title     = lang.t("menu_keyframes"),
        current   = current,
        hint      = lang.t("hint_keyframes"),
        tips      = tips,
        on_cancel = on_complete,
        on_submit = function(input)
            input = input:lower()
            if input == "" or valid_keyframe_interval(input) then
                local src, fps = source_keyframes()
                local secs     = src and keyframe_seconds(input, fps)
                if secs and math.abs(secs - src) < 0.5 / fps then input = "" end
                state.set("keyframe_interval", input)
                notify_set("keyframes", M.get_keyframes_display())
            else
                warn_invalid("keyframes", input)
            end
            if on_complete then on_complete() end
        end
    })
end

function M.select_encoder(on_complete, tips)
    capable.learn()
    local can, items
    local function load()
        can   = capable.encoders(capable.snapshot(), queue_edit.device)
        items = {}
        for _, name in ipairs(options.encoder_names()) do
            if can[name].shown or dev.enabled or name == state.opts.video_encoder then items[#items + 1] = name end
        end
        return items, state.opts.video_encoder
    end
    load()
    ui_list.show(lang.t("menu_encoder"), items, state.opts.video_encoder, function(new_enc)
        if new_enc ~= state.opts.video_encoder then
            options.use_encoder(new_enc)
        else
            notify_set("encoder", new_enc)
        end
        if on_complete then on_complete() end
    end, on_complete, {
        detail = function(i)
            local name  = items[i]
            local where = capable.where(name, can[name], queue_edit.device)
            if where == "" then return options.encoder_detail(options.encoder(name)) end
            return string.format("%s\\h\\h%s%s", options.encoder_detail(options.encoder(name)), theme.c(can[name].state == "ready" and "value_color" or "warning_color"), theme.escape(where))
        end,
        reload = load,
        tips   = tips
    })
end

function M.select_audio_encoder(on_complete, tips)
    ui_list.show(lang.t("menu_audio_encoder"), options.audio_encoders, state.opts.audio_encoder, function(new_enc)
        state.set("audio_encoder", new_enc)
        notify_set("audio_encoder", new_enc)
        if on_complete then on_complete() end
    end, on_complete, { tips = tips })
end

local function source_bitrate()
    local result = tracks.current()
    local first  = result and result.audio[1]
    local t      = first and tracks.list("audio")[tracks.leaf(first)]
    if not t then return nil end
    local enc  = state.opts.audio_encoder
    local same = enc == "copy" or t.codec == enc or (enc == "pcm" and (t.codec or ""):match("^pcm_"))
    if not same then return nil, true end
    local bps = tonumber(t["demux-bitrate"])
    if bps and bps > 0 then return string.format("%dk", math.floor(bps / 1000 + 0.5)) end
    return nil, enc ~= "copy"
end

function M.get_audio_bitrate_display()
    if state.opts.audio_bitrate ~= "" then return state.opts.audio_bitrate end
    local src, best = source_bitrate()
    if best then return lang.t("value_best") end
    return src or lang.t("value_source")
end

function M.set_audio_bitrate(on_complete, tips)
    ui_input.show({
        title     = lang.t("menu_audio_bitrate"),
        current   = M.get_audio_bitrate_display(),
        hint      = lang.t("hint_audio_bitrate"),
        tips      = tips,
        on_cancel = on_complete,
        on_submit = function(input)
            input = input:lower()
            if input == source_bitrate() or (state.opts.audio_bitrate == "" and input == M.get_audio_bitrate_display():lower()) then input = "" end
            if input == "" or input:match("^%d+k?$") then
                state.set("audio_bitrate", input)
                notify_set("audio_bitrate", M.get_audio_bitrate_display())
            else
                warn_invalid("audio_bitrate", input)
            end
            if on_complete then on_complete() end
        end
    })
end

M.stats_visible = false

local stats_ov        = mp.create_osd_overlay("ass-events")
local stats_auto      = false
local stats_dismissed = false

function M.refresh_stats()
    if not M.stats_visible then return end

    local msg_title = lang.t("stats_title")
    local msg_body, msg_osd_body, msg_width = stats.get_formatted_stats(stats.totals(state.opts.stats_scope))
    local pad_len = math.max(0, msg_width - fmt.text_len(msg_title))
    local pad = string.rep("\\h", pad_len)

    local full_osd = string.format("%s%s%s%s%s%s%s\\N\\N%s",
        theme.c("text_color"), theme.align(3), theme.f(false), theme.b(true),
        theme.escape(msg_title), pad, theme.b(false), msg_osd_body)

    if not stats_auto then notify.show("\n" .. msg_title .. "\n" .. msg_body .. "\n", false) end
    stats_ov.data = full_osd
    stats_ov:update()
end

function M.toggle_stats()
    if stats_auto then stats_dismissed = true end
    stats_auto      = false
    M.stats_visible = not M.stats_visible

    if not M.stats_visible then
        stats_ov:remove()
        return
    end

    M.refresh_stats()
end

function M.menu_stats(open)
    if open then
        if M.stats_visible or stats_dismissed or not state.opts.show_stats_with_menu then return end
        stats_auto      = true
        M.stats_visible = true
        return M.refresh_stats()
    end
    if not stats_auto then return end
    stats_auto      = false
    M.stats_visible = false
    stats_ov:remove()
end

stats.on_update = M.refresh_stats

function M.trash_source(on_complete)
    local current_file = mp.get_property("path")
    if not current_file then
        notify.show(lang.t("no_video"), true, "error")
        if on_complete then on_complete() end
        return
    end
    if paths.is_url(current_file) then
        notify.show(lang.t("trash_url"), true, "warn")
        if on_complete then on_complete() end
        return
    end
    if not state.trash_path then
        notify.show(lang.t("trash_no_tool"), true, "error")
        if on_complete then on_complete() end
        return
    end

    local joined         = join.of(current_file)
    local files          = joined and joined.clips or { current_file }
    local queued, unsure = trash.users(files)
    local title          = queued > 0 and lang.t("trash_confirm_queued", { count = queued }) or lang.t(joined and "trash_confirm_joined" or "trash_confirm")
    ui_confirm.show(title, joined and "" or current_file, function()
        if joined then
            trash.join_now(current_file, state.trash_path, queued > 0 or unsure)
        elseif queued > 0 or unsure then
            trash.request(current_file, state.trash_path, "trash_now")
        else
            trash.now(current_file, state.trash_path, "trash_now")
        end
        if on_complete then on_complete() end
    end, on_complete, joined and files)
end

function M.join_clips(on_complete)
    local path = mp.get_property("path")
    if path and not paths.is_url(path) then return ui_join.show(path, on_complete) end
    notify.show(lang.t(path and "join_url" or "no_video"), true, "error")
    if on_complete then on_complete() end
end

local toggle_labels = { effects_enabled = "effects", resolution_enabled = "resolution" }

local function toggle(key)
    for _, other in ipairs(state.set(key, not state.opts[key])) do notify_set(toggle_labels[other] or other, on_off(false)) end
    notify_set(key, on_off(state.opts[key]))
end

function M.toggle_lossless()
    toggle("lossless_cut")
end

function M.toggle_accurate()
    toggle("accurate_cut")
end

function M.get_effects_display()
    local parts  = {}
    local counts = {}
    for _, inst in ipairs(state.effects) do
        local label = effects.label(inst.name)
        counts[label] = (counts[label] or 0) + 1
    end
    for _, inst in ipairs(state.effects) do
        local label = effects.label(inst.name)
        local p     = effects.preset(inst.name)
        if counts[label] > 1 and p then label = lang.t("effects_duplicate", { label = label, file = p.file }) end
        parts[#parts + 1] = label
    end
    return table.concat(parts, ", ")
end

function M.effects_menu(on_complete, tips)
    ui_effects.show(on_complete, tips)
end

function M.get_resolution_display()
    if state.opts.resolution == "" then return "" end
    local out = resolution.output(state.opts.resolution)
    if not out then return state.opts.resolution end
    return string.format("%s -> %s", state.opts.resolution, out)
end

function M.resolution_menu(on_complete, tips)
    ui_resolution.show(on_complete, tips)
end

function M.get_tracks_display()
    return lang.t("tracks_summary", { audio = tracks.display("audio"), video = tracks.display("video") })
end

function M.tracks_menu(on_complete, tips)
    ui_tracks.show(on_complete, tips)
end

function M.toggle_combine_audio()
    local on, err = tracks.toggle_combine()
    if on == nil then return notify.show(err, true, "error") end
    notify_set("combine_audio", on_off(on))
end

function M.toggle_combined_audio_only()
    local on, err = tracks.toggle_only()
    if on == nil then return notify.show(err, true, "error") end
    notify_set("combined_audio_only", on_off(on))
end

function M.toggle_trash_source()
    state.set("trash_source", not state.opts.trash_source)
    notify_set("trash_source", on_off(state.opts.trash_source))
end

function M.set_space_replacement(on_complete, tips)
    ui_input.show({
        title       = lang.t("menu_space_replacement"),
        current     = M.get_space_replacement_display(),
        hint        = lang.t("hint_space"),
        tips        = tips,
        allow_space = true,
        on_cancel   = on_complete,
        on_submit   = function(input)
            state.set("space_replacement", input)
            notify_set("space_replacement", M.get_space_replacement_display())
            if on_complete then on_complete() end
        end
    })
end

function M.get_space_replacement_display()
    local v = state.opts.space_replacement
    if v == "" then return lang.t("value_none") end
    if v == " " then return lang.t("value_space") end
    return v
end

function M.get_final_path()
    return paths.resolve_absolute_path(state.custom_output_name, state.opts, tracks.container())
end

function M.get_final_path_display()
    return paths.display_path(M.get_final_path(), mp.get_property("path"))
end

function M.get_resolved_mark_in()
    return probe.resolve_mark_in(state.mark_in, state.opts.lossless_cut, mp.get_property("path"))
end

function M.get_mark_in_display()
    local mark, pending = probe.peek_mark_in(state.mark_in, state.opts.lossless_cut, mp.get_property("path"))
    if pending then return lang.t("value_detecting") end
    return fmt.format_time(mark)
end

function M.get_mark_out_display()
    return fmt.format_time(state.mark_out)
end

function M.set_path(on_complete)
    ui_input.show({
        title       = lang.t("menu_path"),
        current     = state.custom_output_name ~= "" and state.custom_output_name or paths.display_path(M.get_final_path(), mp.get_property("path"), true),
        hint        = lang.t("hint_path"),
        history     = state.path_history,
        allow_space = true,
        on_cancel   = on_complete,
        preview     = function(input)
            return paths.resolve_absolute_path(input, state.opts, tracks.container())
        end,
        on_submit   = function(input)
            state.custom_output_name = input
            if input ~= "" then paths.add_to_history(state.path_history, input) end
            notify_set("path", M.get_final_path_display())
            if on_complete then on_complete() end
        end
    })
end

local function download_page(settings, res, on_complete)
    settings.final_name = select(2, utils.split_path(settings.output_file))
    local function begin()
        ytdl.start(settings, function(s)
            resolution.prepare(res, function(ready)
                s.resolution = ready
                render.start(s, { later = true, checked = true, on_complete = function() queue.release(s) end })
            end, { path = s.input_file, a = s.mark_in, b = s.mark_out })
        end)
        if on_complete then on_complete() end
    end
    if not queue.is_path_in_use(settings.output_file) then return begin() end
    render.show_exists(settings.input_file, settings.output_file, function()
        M.set_path(function()
            if mp.get_property("path") ~= settings.input_file then
                if on_complete then on_complete() end
                return
            end
            settings.output_file = M.get_final_path()
            download_page(settings, res, on_complete)
        end)
    end, begin, on_complete)
end

function M.start_render(on_complete)
    local res, err = resolution.snapshot()
    if not err then
        local ok, tracks_err = tracks.current()
        if not ok then err = tracks_err end
    end
    if not err and state.cut_from then err = cut_out.open_text(state.cut_from) end
    local path     = mp.get_property("path")
    local is_url   = paths.is_url(path)
    local page     = is_url and ytdl.page(path)
    local download = path and queue.download_of(path)
    if not err and page and not ytdl.exe() then
        return deps.offer("ytdlp", function()
            if ytdl.exe() then return M.start_render(on_complete) end
            notify.show(lang.t("dep_restart", { name = "yt-dlp" }), true)
            if on_complete then on_complete() end
        end, on_complete)
    end
    if err then
        notify.show(err, true, "error")
        if on_complete then on_complete() end
        return
    end
    local settings = {
        input_file          = paths.absolute(path),
        input_title         = download and download.input_title or (path and paths.title(path)),
        input_headers       = not page and source.has_headers(path) or nil,
        input_size          = mp.get_property_number("file-size"),
        output_file         = M.get_final_path(),
        mark_in             = state.mark_in,
        mark_out            = state.mark_out,
        cut_outs            = #state.cut_outs > 0 and cut_out.copy(state.cut_outs) or nil,
        input_duration      = mp.get_property_number("duration", 0),
        video_encoder       = state.opts.video_encoder,
        accurate_cut        = state.opts.accurate_cut,
        lossless_cut        = state.opts.lossless_cut,
        quality             = state.opts.quality,
        preset              = state.opts.preset,
        fps_override        = M.get_fps(),
        keyframe_interval   = M.get_keyframe_interval(),
        effects             = state.opts.effects_enabled and effects.snapshot() or nil,
        resolution          = res,
        audio_encoder       = state.opts.audio_encoder,
        audio_bitrate       = state.opts.audio_bitrate,
        tracks              = state.opts.tracks,
        trash_source        = state.opts.trash_source and not is_url and not download,
        trash_path          = state.trash_path,
        space_replacement   = state.opts.space_replacement,
        show_stats_screen   = state.opts.show_stats_screen,
        show_stats_terminal = state.opts.show_stats_terminal,
        stats_osd_time      = state.opts.stats_osd_time,
        download            = download and download.download or nil,
        joined              = path and join.of(path) and join.of(path).joined or nil,
        device              = queue_edit.device
    }
    if page then return download_page(settings, res, on_complete) end
    local waiting = resolution.prepare(res, function(ready)
        if mp.get_property("path") ~= path then
            if on_complete then on_complete() end
            return
        end
        settings.resolution = ready
        render.start(settings, { rename = M.set_path, on_complete = on_complete, own = queue_edit.job, place = queue_edit.job and queue_edit.place })
    end)
    if waiting then notify.show(lang.t("resolution_detecting")) end
end

function M.get_device_display()
    return queue_edit.device or lang.t("value_any")
end

function M.can_pick_device()
    local job = queue_edit.job
    return job ~= nil and job.daemon ~= nil and (job.settings.device ~= nil or #live_devices.list() > 1)
end

function M.select_device(on_complete)
    local entries = live_devices.entries()
    local names   = { any_device }
    for _, row in ipairs(live_devices.list()) do names[#names + 1] = row.name end
    ui_list.show(lang.t("menu_device"), names, queue_edit.device or any_device, function(name)
        queue_edit.device = name ~= any_device and name or nil
        notify_set("device", M.get_device_display())
        if on_complete then on_complete() end
    end, on_complete, {
        label  = function(name) return name == any_device and lang.t("value_any") or name end,
        detail = function(i)
            local entry = entries[names[i]]
            return entry and lang.has("devices_" .. entry.state) and lang.t("devices_" .. entry.state) or ""
        end
    })
end

function M.manage_queue(on_complete)
    queue_manager.show(on_complete)
end

function M.toggle_render_pause()
    render.toggle_pause()
end

function M.update(on_complete)
    updater.run(on_complete)
end

local function pick_version(on_pick, on_cancel, tips)
    notify.show(lang.t("update_fetching_versions"), true)
    updater.versions(function(list, err, details)
        if not list then
            notify.show(lang.t("update_versions_failed"), true, "error")
            if err and err ~= "" then mp.msg.error(err) end
            if on_cancel then on_cancel() end
            return
        end
        ui_list.show(lang.t("menu_version"), list, state.opts.version, on_pick, on_cancel, {
            detail = function(i) return details[list[i]] or "" end,
            tips   = tips
        })
    end)
end

function M.select_version(on_complete)
    pick_version(function(name)
        if name == state.opts.version then
            notify_set("version", name)
            if on_complete then on_complete() end
            return
        end
        state.set("version", name)
        conf.write_option("version", name)
        M.update(on_complete)
    end, on_complete)
end

function M.set_version(on_complete, tips)
    pick_version(function(name)
        state.set("version", name)
        if on_complete then on_complete() end
    end, on_complete, tips)
end

function M.select_menu(on_select, on_complete)
    ui_menus.show({
        on_select = function(name)
            if name ~= state.opts.selected_menu then
                state.set("selected_menu", name)
                conf.write_option("selected_menu", name)
                if on_select then on_select() end
            end
            notify_set("menu_preset", name)
            if on_complete then on_complete() end
        end,
        on_cancel = on_complete,
        on_change = on_select
    })
end

function M.reload_packs()
    packs.check()
    effects.reload_presets()
    resolution.reload()
    tracks.reload()
    lang.load()
end

updater.on_packs = M.reload_packs

function M.select_packs(on_reload)
    ui_packs.show(function()
        M.reload_packs()
        if on_reload then on_reload() end
    end)
end

function M.get_configs_display()
    local names = {}
    for _, c in ipairs(conf.configs) do
        if c.enabled and c.exists then names[#names + 1] = c.name end
    end
    if #names == 0 then return lang.t("value_none") end
    return table.concat(names, ", ")
end

function M.select_presets(on_complete)
    ui_layers.show(on_complete)
end

function M.reload_configs(on_reload)
    state.load()
    config_apply.reapply()
    effects.seed()
    lang.load()
    if on_reload then on_reload() end
end

local function apply_configs(list, on_reload)
    conf.write_configs(list)
    M.reload_configs(on_reload)
    notify.show(lang.t("configs_applied", { list = M.get_configs_display() }))
end

local function setting_pickers()
    return {
        video_encoder     = M.select_encoder,
        quality           = M.set_quality,
        fps               = M.set_fps,
        preset            = M.set_preset,
        keyframe_interval = M.set_keyframes,
        audio_encoder     = M.select_audio_encoder,
        audio_bitrate     = M.set_audio_bitrate,
        space_replacement = M.set_space_replacement,
        resolution        = M.resolution_menu,
        tracks            = M.tracks_menu,
        effects_presets   = M.effects_menu,
        version           = M.set_version
    }
end

function M.select_configs(on_reload, on_complete)
    ui_configs.show(conf.configs, function(list)
        apply_configs(list, on_reload)
        if on_complete then on_complete() end
    end, on_complete, function(list, row)
        if list then apply_configs(list, on_reload) end
        ui_settings.show(row.name, row.pinned or row.enabled, setting_pickers(), on_reload)
    end, function(list) apply_configs(list, on_reload) end, function() M.select_menu(on_reload) end, function() M.update(on_reload) end, function() M.select_packs(on_reload) end, function() M.select_language() end, function() M.select_version() end, function() ui_devices.show() end, { toggle = M.toggle_stats, visible = function() return M.stats_visible end })
end

function M.select_language(on_complete)
    local codes = options.choices("language")
    ui_list.show(lang.t("menu_language"), codes, state.opts.language, function(code)
        if code ~= state.opts.language then
            state.set("language", code)
            conf.write_option("language", code)
            lang.load()
        end
        notify_set("language", code)
        if on_complete then on_complete() end
    end, on_complete, { detail = function(i) return i > 1 and lang.name(codes[i]) or "" end })
end

return M
