local mp         = require 'mp'
local fmt        = require 'src.fmt'
local state      = require 'src.state'
local actions    = require 'src.actions'
local menus      = require 'src.menus'
local notify     = require 'src.notify'
local log        = require 'src.log'
local render     = require 'src.render'
local resolution = require 'src.resolution'
local conf       = require 'src.conf'
local tracks     = require 'src.tracks'
local theme      = require 'src.theme'
local easing     = require 'src.easing'
local lang       = require 'src.lang'
local dev        = require 'src.dev'
local ui         = require 'src.ui'
local view       = require 'src.view'
local screenshot = require 'src.screenshot'
local warnings   = require 'src.warnings'
local queue_edit = require 'src.queue_edit'
local key_repeat = require 'src.key_repeat'
local help       = require 'src.help'
local updater    = require 'src.updater'
local cleanup    = require 'src.cleanup'

local M             = {}
local menu_active   = false
local menu_overlay  = mp.create_osd_overlay("ass-events")
local root_level    = { rows = {}, map = {} }
local path          = {}
local active_rows   = {}
local active_map    = {}
local active_prefix = ""
local resume_row    = nil
local keep_path     = false
local bound_names   = {}
local flashes       = {}
local flash_timer   = nil
local pending_row   = nil
local values        = {}
local edit_resume   = nil
local help_mode     = false
local back_keys     = { ESC = true, BS = true }
local load_menu
local reload

local function resolve_easing(val, name)
    local fn = easing.parse(val)
    if not fn then
        fn = easing.parse("linear")
        log.config("specs", "warn_unknown_easing", { where = name, value = tostring(val) })
    end
    return fn
end

local function resolve_duration(val, fallback)
    local n = tonumber(val)
    if n == nil or n < 0 then return fallback end
    return n
end

local flash_spec = {}
local start_spec = {}

local function load_specs()
    warnings.clear("specs")
    flash_spec = {
        in_d  = state.opts.flash_in_duration,
        in_e  = resolve_easing(state.opts.flash_in_easing, "flash_in_easing"),
        out_d = state.opts.flash_out_duration,
        out_e = resolve_easing(state.opts.flash_out_easing, "flash_out_easing")
    }

    start_spec = {
        in_d  = resolve_duration(state.opts.start_in_duration, flash_spec.in_d),
        in_e  = state.opts.start_in_easing ~= "" and resolve_easing(state.opts.start_in_easing, "start_in_easing") or flash_spec.in_e,
        out_d = resolve_duration(state.opts.start_out_duration, flash_spec.out_d),
        out_e = state.opts.start_out_easing ~= "" and resolve_easing(state.opts.start_out_easing, "start_out_easing") or flash_spec.out_e
    }

    flash_spec.total = flash_spec.in_d + flash_spec.out_d
    start_spec.total = start_spec.in_d + start_spec.out_d
end

load_specs()

local function v(val) return string.format("%s%s%s", theme.c("value_color"), tostring(val), theme.reset()) end

local function toggle(val)
    if val then return string.format("%s%s%s", theme.c("on_color"), state.opts.on_text, theme.reset()) end
    return string.format("%s%s%s", theme.c("off_color"), state.opts.off_text, theme.reset())
end

local function state_value(key)
    local val = state.opts[key]
    if type(val) == "boolean" then return toggle(val) end
    return v(theme.escape(conf.format(val)))
end

local items = {
    {
        name      = "mark_in",
        label_key = "menu_mark_in",
        get_val   = function() return v(actions.get_mark_in_display()) end,
        action    = function() actions.mark(0) end,
        keep_open = true
    },
    {
        name      = "mark_out",
        label_key = "menu_mark_out",
        get_val   = function() return v(actions.get_mark_out_display()) end,
        action    = function() actions.mark(1) end,
        keep_open = true
    },
    {
        name      = "goto",
        label_key = "menu_goto",
        action    = function() actions.goto_prompt(M.open) end,
        keep_open = false
    },
    {
        name      = "set_mark_in",
        label_key = "menu_set_mark_in",
        action    = function() actions.set_mark(0, M.open) end,
        keep_open = false
    },
    {
        name      = "set_mark_out",
        label_key = "menu_set_mark_out",
        action    = function() actions.set_mark(1, M.open) end,
        keep_open = false
    },
    {
        name      = "cut_out",
        label_key = "menu_cut_out",
        get_val   = function() return state.cut_from and v(actions.get_cut_out_display()) or "" end,
        action    = function() actions.cut_out() end,
        keep_open = true
    },
    {
        name      = "cut_outs",
        label_key = "menu_cut_outs",
        get_val   = function() return v(actions.get_cut_outs_display()) end,
        action    = function() actions.show_cut_outs(M.open) end,
        keep_open = false
    },
    {
        name      = "encoder",
        label_key = "menu_encoder",
        value     = "video_encoder",
        action    = function() actions.select_encoder(M.open) end,
        keep_open = false
    },
    {
        name      = "quality",
        label_key = "menu_quality",
        value     = "quality",
        action    = function() actions.set_quality(M.open) end,
        keep_open = false
    },
    {
        name      = "fps",
        label_key = "menu_fps",
        get_val   = function() return v(actions.get_fps_display()) end,
        info      = function()
            local fps = actions.get_fps_display()
            if tonumber(fps) then return v(lang.t("value_fps", { fps = fps })) end
            return v(fps)
        end,
        action    = function() actions.set_fps(M.open) end,
        keep_open = false
    },
    {
        name      = "keyframes",
        label_key = "menu_keyframes",
        get_val   = function() return v(actions.get_keyframes_display()) end,
        action    = function() actions.set_keyframes(M.open) end,
        keep_open = false
    },
    {
        name      = "preset",
        label_key = "menu_preset",
        value     = "preset",
        action    = function() actions.set_preset(M.open) end,
        keep_open = false
    },
    {
        name      = "resolution",
        label_key = "menu_resolution",
        get_val   = function()
            local text = actions.get_resolution_display()
            if text == "" then return toggle(state.opts.resolution_enabled) end
            return toggle(state.opts.resolution_enabled) .. " " .. v(theme.escape(text))
        end,
        info      = function()
            local out = state.opts.resolution_enabled and state.opts.resolution ~= "" and resolution.output(state.opts.resolution)
            if out then return v(out) end
            local src = resolution.source()
            return src and v(resolution.dims(src)) or v(lang.t("value_source"))
        end,
        action    = function() actions.resolution_menu(M.open) end,
        keep_open = false
    },
    {
        name      = "lossless_cut",
        label_key = "menu_lossless_cut",
        value     = "lossless_cut",
        action    = actions.toggle_lossless,
        keep_open = true
    },
    {
        name      = "accurate_cut",
        label_key = "menu_accurate_cut",
        value     = "accurate_cut",
        action    = actions.toggle_accurate,
        keep_open = true
    },
    {
        name      = "audio_encoder",
        label_key = "menu_audio_encoder",
        value     = "audio_encoder",
        action    = function() actions.select_audio_encoder(M.open) end,
        keep_open = false
    },
    {
        name      = "audio_bitrate",
        label_key = "menu_audio_bitrate",
        get_val   = function() return v(theme.escape(actions.get_audio_bitrate_display())) end,
        action    = function() actions.set_audio_bitrate(M.open) end,
        keep_open = false
    },
    {
        name      = "combine_audio",
        label_key = "menu_combine_audio",
        get_val   = function() return toggle(tracks.combine_on()) end,
        action    = actions.toggle_combine_audio,
        keep_open = true
    },
    {
        name      = "combined_audio_only",
        label_key = "menu_combined_audio_only",
        get_val   = function() return toggle(tracks.only_on()) end,
        action    = actions.toggle_combined_audio_only,
        keep_open = true
    },
    {
        name      = "tracks",
        label_key = "menu_tracks",
        get_val   = function() return v(theme.escape(actions.get_tracks_display())) end,
        action    = function() actions.tracks_menu(M.open) end,
        keep_open = false
    },
    {
        name      = "effects",
        label_key = "menu_effects",
        get_val   = function()
            local list = actions.get_effects_display()
            if list == "" then return toggle(state.opts.effects_enabled) end
            return toggle(state.opts.effects_enabled) .. " " .. v(theme.escape(list))
        end,
        action    = function() actions.effects_menu(M.open) end,
        keep_open = false
    },
    {
        name      = "presets",
        label_key = "menu_presets",
        action    = function() actions.select_presets(M.open) end,
        keep_open = false
    },
    {
        name      = "space_replacement",
        label_key = "menu_space_replacement",
        get_val   = function() return v(theme.escape(actions.get_space_replacement_display())) end,
        action    = function() actions.set_space_replacement(M.open) end,
        keep_open = false
    },
    {
        name      = "path",
        label_key = "menu_path",
        get_val   = function() return v(theme.escape(actions.get_final_path_display())) end,
        action    = function() actions.set_path(M.open) end,
        keep_open = false
    },
    {
        name      = "trash_source",
        label_key = "menu_trash_source",
        value     = "trash_source",
        action    = actions.toggle_trash_source,
        keep_open = true
    },
    {
        name      = "screenshot",
        label_key = "menu_screenshot",
        action    = screenshot.take,
        keep_open = true
    },
    {
        name      = "render",
        label_key = "menu_render",
        edit_key  = "menu_save_changes",
        action    = function() actions.start_render(M.open) end,
        keep_open = false
    },
    {
        name      = "render_queue",
        label_key = "menu_render_queue",
        action    = function() actions.manage_queue(M.open) end,
        keep_open = false,
        no_edit   = true
    },
    {
        name      = "render_pause",
        label_key = "menu_render_pause",
        get_val   = function() return toggle(render.is_paused()) end,
        action    = function() actions.toggle_render_pause() end,
        keep_open = true
    },
    {
        name      = "trash_source_now",
        label_key = "menu_trash_source_now",
        action    = function() actions.trash_source(M.open) end,
        keep_open = false,
        no_edit   = true
    },
    {
        name      = "join",
        label_key = "menu_join",
        action    = function() actions.join_clips(M.open) end,
        keep_open = false,
        no_edit   = true
    },
    {
        name      = "stats",
        label_key = "menu_stats",
        get_val   = function() return toggle(actions.stats_visible) end,
        action    = actions.toggle_stats,
        keep_open = true
    },
    {
        name      = "menu_preset",
        label_key = "menu_menu_preset",
        value     = "selected_menu",
        action    = function() actions.select_menu(reload, M.open) end,
        keep_open = false
    },
    {
        name      = "config_manager",
        label_key = "menu_config_manager",
        get_val   = function() return v(theme.escape(actions.get_configs_display())) end,
        action    = function() actions.select_configs(reload, M.open) end,
        keep_open = false,
        no_edit   = true
    },
    {
        name      = "language",
        label_key = "menu_language",
        get_val   = function() return v(theme.escape(lang.display())) end,
        action    = function() actions.select_language(M.open) end,
        keep_open = false
    },
    {
        name      = "version",
        label_key = "menu_version",
        value     = "version",
        action    = function() actions.select_version(M.open) end,
        keep_open = false
    },
    {
        name      = "update",
        label_key = "menu_update",
        action    = function() actions.update(M.open) end,
        keep_open = false,
        no_edit   = true
    },
    {
        name      = "help",
        label_key = "menu_help",
        action    = function() end,
        keep_open = true
    },
    {
        name      = "close",
        label_key = "menu_close",
        action    = queue_edit.cancel,
        keep_open = false
    }
}

local items_by_name = {}
for _, item in ipairs(items) do
    items_by_name[item.name] = item
    menus.actions[item.name] = true
    menus.action_list[#menus.action_list + 1] = item.name
    if item.value then item.get_val = function() return state_value(item.value) end end
end

local device_row = {
    action = "device",
    help   = "render-queue.md#editing",
    item    = {
        name      = "device",
        label_key = "menu_device",
        get_val   = actions.get_device_display,
        action    = function() actions.select_device(M.open) end,
        keep_open = false
    }
}

local device_keys = { "D", "ctrl+d" }

local function row_label(row)
    if row.label then
        if row.label.key and lang.has(row.label.key) then return lang.t(row.label.key) end
        if row.label.text ~= "" then return row.label.text end
    end
    if row.item then return lang.t(queue_edit.job and row.item.edit_key or row.item.label_key) end
    if lang.has("submenu_" .. row.action) then return lang.t("submenu_" .. row.action) end
    return (row.action:gsub("_", " "):gsub("^%l", string.upper))
end

local function prune_shadowed(map)
    local shadowed = {}
    for seq in pairs(map) do
        local prefix = seq:match("^(.*)-[^-]*$")
        while prefix do
            if map[prefix] then
                shadowed[#shadowed + 1] = seq
                break
            end
            prefix = prefix:match("^(.*)-[^-]*$")
        end
    end
    for _, seq in ipairs(shadowed) do
        log.config("menu", "warn_unreachable_seq", { seq = seq, prefix = seq:match("^(.*)-[^-]*$") })
        local row = map[seq]
        for i = #row.keys, 1, -1 do
            if row.keys[i] == seq then table.remove(row.keys, i) end
        end
        map[seq] = nil
    end
end

local function show_value(name)
    local item = items_by_name[name]
    if item and item.info then return item.info() end
    if item and item.get_val then return item.get_val() end
    return state_value(name)
end

local function check_show(row)
    local names = {}
    for _, name in ipairs(row.show) do
        local item = items_by_name[name]
        if (item and item.get_val) or state.opts[name] ~= nil then
            names[#names + 1] = name
        else
            log.config("menu", "warn_unknown_show", { name = name, submenu = row.action })
        end
    end
    row.show = names
end

local function row_value(row)
    if row.item then return row.item.get_val and row.item.get_val() end
    if not row.show or #row.show == 0 then return nil end
    local parts = {}
    for i, name in ipairs(row.show) do parts[i] = show_value(name) end
    return table.concat(parts, theme.c("text_color") .. " · ")
end

local function has_value(row)
    if row.item then return row.item.get_val ~= nil end
    return row.show ~= nil and #row.show > 0
end

local function build_level(tree)
    local rows = {}
    local map  = {}
    for _, row in ipairs(tree) do
        if row.separator then
            rows[#rows + 1] = row
        else
            local known = true
            if row.rows then
                if row.show then check_show(row) end
                row.level = build_level(row.rows)
                known     = #row.level.rows > 0
            elseif items_by_name[row.action] then
                row.item = items_by_name[row.action]
            else
                known = false
                log.config("menu", "warn_unknown_action", { action = row.action, keys = table.concat(row.keys, ",") })
            end
            if known then
                rows[#rows + 1] = row
                for _, seq in ipairs(row.keys) do map[seq] = row end
            end
        end
    end
    prune_shadowed(map)

    local level   = { rows = {}, map = map }
    local sep     = false
    local visible = 0
    for _, row in ipairs(rows) do
        if row.separator then
            sep = visible > 0
        elseif #row.keys > 0 and row.hidden then
            level.rows[#level.rows + 1] = row
        elseif #row.keys > 0 then
            visible = visible + 1
            if sep then level.rows[#level.rows + 1] = { separator = true } end
            sep = false
            level.rows[#level.rows + 1] = row
        end
    end
    return level
end

local function find_path(level, action, trail)
    for _, row in ipairs(level.rows) do
        if row.item and row.action == action then return row, trail end
        if row.level then
            trail[#trail + 1] = row
            local found = find_path(row.level, action, trail)
            if found then return found, trail end
            trail[#trail] = nil
        end
    end
    return nil, nil
end

local function key_taken(map, key)
    for seq in pairs(map) do
        if seq == key or seq:sub(1, #key + 1) == key .. "-" then return true end
    end
    return false
end

local function with_device(level)
    local rows, map, at = {}, {}, nil
    for i, row in ipairs(level.rows) do
        rows[i] = row
        if row.action == "render" then at = i end
    end
    for seq, row in pairs(level.map) do map[seq] = row end
    for _, key in ipairs(device_keys) do
        if not key_taken(map, key) then
            device_row.keys = { key }
            map[key]        = device_row
            table.insert(rows, at or #rows + 1, device_row)
            break
        end
    end
    return { rows = rows, map = map }
end

local function sync_level()
    local level   = #path > 0 and path[#path].level or root_level
    if level == root_level and actions.can_pick_device() then level = with_device(level) end
    active_rows   = level.rows
    active_map    = level.map
    active_prefix = ""
end

load_menu = function()
    warnings.clear("menu")
    root_level = build_level(menus.active())
    path       = {}
    if resume_row then
        local found, trail = find_path(root_level, resume_row.action, {})
        if pending_row then pending_row = found end
        resume_row = found
        path       = trail or {}
    end
    sync_level()
end

reload = function()
    menus.load()
    load_specs()
    load_menu()
end

load_menu()

local function seq_matches(seq)
    if active_prefix == "" then return false end
    if seq:sub(1, #active_prefix) ~= active_prefix then return false end
    return seq:sub(#active_prefix + 1, #active_prefix + 1) == "-"
end

local function render_seq(seq, base)
    if not seq_matches(seq) then
        return base .. seq
    end
    return theme.c("flash_color") .. active_prefix .. base .. seq:sub(#active_prefix + 1)
end

local function flash_progress(fl)
    local t    = mp.get_time() - fl.at
    local spec = fl.spec
    if t <= 0 then return 0 end
    if t < spec.in_d then return spec.in_e(t / spec.in_d) end
    if spec.out_d <= 0 then return 0 end
    local u = (t - spec.in_d) / spec.out_d
    if u >= 1 then return 0 end
    return 1 - spec.out_e(u)
end

local function trail(rows)
    local parts = { lang.t("menu_title") }
    for _, part in ipairs(queue_edit.parts()) do parts[#parts + 1] = part end
    for _, row in ipairs(rows) do parts[#parts + 1] = row_label(row) end
    return parts
end

local function is_shown(row)
    return not row.separator and #row.keys > 0 and (dev.enabled or not row.hidden)
end

local function enter(rows)
    local from = {}
    for i, row in ipairs(rows) do from[i] = row end
    view.root = function() return trail(from) end
end

local function draw(cached)
    if not cached then values = {} end
    local title = " < " .. theme.escape(ui.header(trail(path)))
    local text = string.format("%s%s%s%s%s > %s\\N\\N", theme.align(7), theme.f(), theme.b(true), theme.c("text_color"), title, theme.b(false))
    local max_key_len   = 0
    local max_label_len = 0

    for _, row in ipairs(active_rows) do
        if is_shown(row) then
            local key_str = table.concat(row.keys, ",")
            local label   = row_label(row)
            if #key_str > max_key_len then max_key_len = #key_str end
            if has_value(row) and fmt.text_len(label) > max_label_len then max_label_len = fmt.text_len(label) end
        end
    end

    for _, row in ipairs(active_rows) do
        if row.separator then
            text = text .. "\\N"
        elseif is_shown(row) then
            local label   = row_label(row)
            local key_str = table.concat(row.keys, ",")
            local key_pad = string.rep("\\h", max_key_len - #key_str)
            local base    = theme.c("text_color")
            local fl      = flashes[row]
            if fl then
                local p = flash_progress(fl)
                if p > 0 then base = theme.mix(state.opts.text_color, state.opts.flash_color, p) end
            end
            local key_txt = nil
            local matched = false
            for _, seq in ipairs(row.keys) do
                key_txt = key_txt and key_txt .. base .. "," .. render_seq(seq, base) or render_seq(seq, base)
                if seq_matches(seq) then matched = true end
            end

            local line = string.format("%s%s%s -> %s", key_pad, key_txt, base, theme.escape(label))
            local dim  = active_prefix ~= "" and not matched

            if dim then line = theme.a("66") .. line end

            if has_value(row) then
                local val_pad = string.rep("\\h", max_label_len - fmt.text_len(label) + 1)
                if values[row] == nil then values[row] = row_value(row) end
                if values[row] ~= "" then line = line .. val_pad .. "> " .. values[row] end
            end

            if dim then line = line .. theme.a("00") end

            text = text .. line .. "\\N"
        end
    end

    local list = warnings.list()
    if #list > 0 then
        text = text .. ui.gap() .. "\\N" .. theme.f() .. theme.c("warning_color") .. theme.escape(lang.t("config_warnings_title"))
        for _, w in ipairs(list) do
            text = text .. "\\N" .. theme.escape(lang.t(w.key, w.vars))
        end
        text = text .. theme.reset() .. "\\N"
    end

    if help_mode then
        text = text .. ui.gap() .. "\\N" .. theme.f() .. theme.c("dim_text_color") .. theme.escape(lang.t("help_pick")) .. theme.reset() .. "\\N"
    elseif help.hint() then
        text = text .. ui.gap() .. ui.help_hint()
    end

    if not cached then lang.drawn() end
    menu_overlay.data = text
    menu_overlay:update()
end

local function stop_flash()
    flashes = {}
    if flash_timer then
        flash_timer:kill()
        flash_timer = nil
    end
end

local function flash_tick()
    local now = mp.get_time()
    for row, fl in pairs(flashes) do
        if now >= fl.at + fl.spec.total then flashes[row] = nil end
    end
    if not next(flashes) and flash_timer then
        flash_timer:kill()
        flash_timer = nil
    end
    if menu_active then draw(true) end
end

local function start_flash(row, delay, spec)
    if spec.total <= 0 then return end
    flashes[row] = { at = mp.get_time() + (delay or 0), spec = spec }
    if not flash_timer then
        local fps   = mp.get_property_number("display-fps") or 0
        flash_timer = mp.add_periodic_timer(1 / (fps > 0 and fps or 60), flash_tick)
    end
end

local function start_cascade()
    if start_spec.total <= 0 then return end
    local stagger = math.max(0, state.opts.start_stagger)
    local i = 0
    for _, row in ipairs(active_rows) do
        if is_shown(row) then
            start_flash(row, i * stagger, start_spec)
            i = i + 1
        end
    end
end

local function level_keys(prefix)
    local keys = {}
    for seq in pairs(active_map) do
        local rest = nil
        if prefix == "" then
            rest = seq
        elseif seq:sub(1, #prefix + 1) == prefix .. "-" then
            rest = seq:sub(#prefix + 2)
        end
        if rest then
            local part = rest:match("^[^-]*")
            if part ~= "" then keys[part] = true end
        end
    end
    return keys
end

local bind_level
local fire
local show_help

local function cancel_help()
    help_mode     = false
    active_prefix = ""
    bind_level()
    draw()
end

local function handle_key(key)
    if help_mode and back_keys[key] then return cancel_help() end
    local seq = active_prefix == "" and key or active_prefix .. "-" .. key
    local row = active_map[seq]
    if row then
        fire(row)
    else
        active_prefix = seq
        bind_level()
        draw()
    end
end

local function cancel_prefix()
    active_prefix = ""
    bind_level()
    draw()
end

local function go_back()
    if help_mode then return cancel_help() end
    if active_prefix ~= "" then
        active_prefix = active_prefix:match("^(.*)-[^-]*$") or ""
    elseif #path > 0 then
        table.remove(path)
        sync_level()
    else
        return
    end
    bind_level()
    draw()
end

local function unbind_all()
    for _, name in ipairs(bound_names) do mp.remove_key_binding(name) end
    bound_names = {}
end

local function bind_key(key, name, fn)
    mp.add_forced_key_binding(key, name, fn)
    bound_names[#bound_names + 1] = name
end

fire = function(row)
    if help_mode then return show_help(row) end
    if row.level then
        path[#path + 1] = row
        sync_level()
        bind_level()
        draw()
        return
    end
    local item = row.item
    if not item then return end
    if item.name == "help" then
        help.used()
        help_mode     = true
        active_prefix = ""
        bind_level()
        return draw()
    end
    if item.no_edit and queue_edit.job then return notify.show(lang.t("edit_finish_first"), true) end
    enter(path)
    if not item.keep_open then
        M.close()
        resume_row = row
    end
    if flash_spec.total > 0 then pending_row = row end
    item.action()
    if menu_active then
        pending_row   = nil
        resume_row    = nil
        active_prefix = ""
        bind_level()
        start_flash(row, nil, flash_spec)
        draw()
    elseif not state.ui_owner then
        pending_row = nil
        resume_row  = nil
    end
end

show_help = function(row)
    local target  = row.help or row.level and help.submenu(row.action) or help.action(row.action)
    help_mode     = false
    active_prefix = ""
    if state.opts.help_viewer == "mpv" or help.undecided() then return M.run(function(back) help.open(target, back) end) end
    help.open(target)
    bind_level()
    draw()
end

bind_level = function()
    unbind_all()
    local continuations = level_keys(active_prefix)
    bind_key(dev.key, "menu-dev", function() dev.toggle(draw) end)
    for key in pairs(continuations) do
        bind_key(key, "menu-" .. key, function() handle_key(key) end)
    end
    if active_prefix ~= "" or #path > 0 then
        for key in pairs(back_keys) do
            if not continuations[key] then bind_key(key, "menu-back-" .. key, go_back) end
        end
    end
    if active_prefix == "" and #path > 0 then
        for seq, row in pairs(root_level.map) do
            if row.item and row.item.name == "help" and not seq:find("-", 1, true) and not continuations[seq] then
                bind_key(seq, "menu-help-" .. seq, function() fire(row) end)
            end
        end
    end
    if active_prefix ~= "" then
        for key in pairs(level_keys("")) do
            if not continuations[key] and not back_keys[key] then
                bind_key(key, "menu-root-" .. key, cancel_prefix)
            end
        end
    end
end

function M.close()
    if not menu_active then return end
    menu_active    = false
    state.ui_owner = nil
    active_prefix  = ""
    help_mode      = false
    stop_flash()
    menu_overlay:remove()
    unbind_all()
    actions.menu_stats(false)
    key_repeat.sync()
end

function M.open()
    if state.ui_owner and state.ui_owner ~= "menu" then
        return notify.show(lang.t("menu_busy"), true)
    end
    if menu_active then
        M.close()
        return queue_edit.cancel()
    end
    if cleanup.offer(function(removed)
        if removed then actions.reload_configs(reload) end
        M.open()
    end) then return end
    menu_active    = true
    state.ui_owner = "menu"
    key_repeat.sync()
    if not resume_row and not keep_path then path = {} end
    resume_row     = nil
    keep_path      = false
    sync_level()
    ui.clear_osd()
    actions.menu_stats(true)
    bind_level()
    if pending_row then
        start_flash(pending_row, nil, flash_spec)
        pending_row = nil
    else
        start_cascade()
    end
    draw()
    updater.check_once()
end

function M.edit_open()
    edit_resume = edit_resume or resume_row
    resume_row  = nil
    pending_row = nil
    path        = {}
    M.open()
end

function M.edit_close()
    M.close()
    resume_row  = edit_resume
    edit_resume = nil
end

queue_edit.open_menu  = M.edit_open
queue_edit.close_menu = M.edit_close

function M.refresh()
    if menu_active then draw() end
end

function M.reload()
    reload()
end

function M.run(fn)
    if state.ui_owner and state.ui_owner ~= "menu" then
        return notify.show(lang.t("menu_busy"), true)
    end
    enter({})
    if not menu_active then return fn() end
    M.close()
    keep_path = true
    fn(M.open)
end

return M
