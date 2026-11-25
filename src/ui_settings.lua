local mp          = require 'mp'
local common      = require 'src.common'
local conf        = require 'src.conf'
local effects     = require 'src.effects'
local resolution  = require 'src.resolution'
local tracks      = require 'src.tracks'
local ffmpeg      = require 'src.ffmpeg'
local options     = require 'src.options'
local list_search = require 'src.list_search'
local state       = require 'src.state'
local theme       = require 'src.theme'
local lang        = require 'src.lang'
local notify      = require 'src.notify'
local ui          = require 'src.ui'
local ui_input    = require 'src.ui_input'
local ui_list     = require 'src.ui_list'
local ui_choice   = require 'src.ui_choice'
local ui_confirm  = require 'src.ui_confirm'
local session     = require 'src.session'

local M = {}

local bindings = { "set-up", "set-down", "set-j", "set-k", "set-enter", "set-unset", "set-unset-all", "set-load", "set-save", "set-search", "set-esc" }
local groups   = {
    effects_enabled    = "effects",
    effects_presets    = "effects",
    resolution_enabled = "resolution",
    resolution         = "resolution",
    tracks             = "tracks"
}

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function snapshot()
    return {
        opts               = copy(state.opts),
        effects            = copy(state.effects),
        effects_enabled    = state.effects_enabled,
        resolution         = state.resolution,
        resolution_enabled = state.resolution_enabled,
        tracks             = state.tracks
    }
end

local function restore(snap)
    for k, v in pairs(snap.opts) do state.opts[k] = v end
    state.effects            = copy(snap.effects)
    state.effects_enabled    = snap.effects_enabled
    state.resolution         = snap.resolution
    state.resolution_enabled = snap.resolution_enabled
    state.tracks             = snap.tracks
end

local function shown(key, val)
    if val == "" then return "\"\"" end
    return options.value_name(key, val)
end

local function change_line(key, from, to)
    return string.format("%s %s -> %s", options.name(key), from and shown(key, from) or lang.t("settings_unset"), to and shown(key, to) or lang.t("settings_unset"))
end

local function loads(value, inherited, live)
    local pending = {}
    local lines   = {}
    for _, key in ipairs(conf.keys()) do
        local val  = value(key)
        local from = session.format(key, inherited[key])
        local to   = nil
        if live[key] ~= from and live[key] ~= val then
            to = live[key]
        elseif live[key] == from and val and val ~= live[key] then
            to = false
        end
        if to ~= nil then
            pending[#pending + 1] = { key = key, val = to }
            lines[#lines + 1]     = change_line(key, val, to or nil)
        end
    end
    return pending, lines
end

local function cleared_of(own)
    local cleared = {}
    for key in pairs(own) do cleared[key] = false end
    return cleared
end

local function section_text(key)
    local id = conf.section(key)
    if not id then return "" end
    return options.section(key) .. " " .. id:gsub("_", " ")
end

function M.show(name, enabled, pickers, on_close)
    local keys    = conf.keys()
    local known   = {}
    local own     = conf.file_options(name)
    local values  = {}
    local touched = {}
    local start   = snapshot()
    local live    = session.values()
    local cursor  = 1
    for _, key in ipairs(keys) do known[key] = true end
    local inherited = conf.resolve(name, cleared_of(own))
    local effective = conf.resolve(name, values)

    local function value(key)
        if values[key] ~= nil then return values[key] or nil end
        return own[key]
    end

    local function dirty()
        return next(values) ~= nil
    end

    local function set(key, val)
        if val == (own[key] or false) then
            values[key] = nil
        else
            values[key] = val
        end
        touched[key] = true
    end

    local function push(list, all)
        local seed = {}
        for key in pairs(list) do
            local edited = all or values[key] ~= nil
            if edited then
                state.opts[key] = effective[key]
            else
                state.opts[key] = start.opts[key]
            end
            local group = groups[key]
            if group then seed[group] = seed[group] or edited end
        end
        if seed.effects then
            effects.seed()
        elseif seed.effects == false then
            state.effects         = copy(start.effects)
            state.effects_enabled = start.effects_enabled
        end
        if seed.resolution then
            resolution.seed()
        elseif seed.resolution == false then
            state.resolution         = start.resolution
            state.resolution_enabled = start.resolution_enabled
        end
        if seed.tracks then
            tracks.reset()
        elseif seed.tracks == false then
            state.tracks = start.tracks
        end
        if list.language then lang.load() end
    end

    local function apply_live()
        effective = conf.resolve(name, values)
        push(touched, false)
    end

    local function revert()
        restore(start)
        if touched.language then lang.load() end
        touched = {}
    end

    local open

    local function save(after)
        if not conf.save_options(name, values) then
            notify.show(lang.t("settings_save_failed", { name = name }), true, "error")
            return open()
        end
        own    = conf.file_options(name)
        values = {}
        notify.show(lang.t("settings_saved", { name = name }))
        local function keep()
            start   = snapshot()
            touched = {}
            after()
        end
        if enabled then return keep() end
        ui_choice.show(lang.t("settings_enable", { name = name }), common.display_path(conf.main_path()), {
            { key = "1", alt = "ENTER", label = lang.t("choice_yes") },
            { key = "2", label = lang.t("choice_no") }
        }, 2, function(idx)
            if idx == 1 then
                for _, c in ipairs(conf.configs) do
                    if c.name == name then c.enabled = true end
                end
                conf.write_configs(conf.configs)
                enabled   = true
                effective = conf.resolve(name, values)
                push(own, true)
                notify.show(lang.t("configs_applied", { list = name }))
                return keep()
            end
            revert()
            after()
        end)
    end

    open = function()
        local ov     = mp.create_osd_overlay("ass-events")
        local active = true
        local query  = ""
        local search

        ui.clear_osd()
        state.ui_owner = "settings"

        local function teardown()
            active         = false
            state.ui_owner = nil
            search.close()
            ov:remove()
            for _, b in ipairs(bindings) do mp.remove_key_binding(b) end
        end

        local function finish()
            if on_close then on_close() end
        end

        local function rank(key, query)
            if list_search.found(options.name(key), query) or list_search.found(key, query) then return 1 end
            if list_search.found(section_text(key), query) then return 2 end
            local val = value(key) or conf.format(effective[key])
            if val ~= "" and (list_search.found(val, query) or list_search.found(shown(key, val), query)) then return 3 end
        end

        local function visible()
            local query = search.query()
            if query == "" then return ui.visible(#keys, function() return true end) end
            local tiers = { {}, {}, {} }
            for i, key in ipairs(keys) do
                local tier = rank(key, query)
                if tier then tiers[tier][#tiers[tier] + 1] = i end
            end
            local out = {}
            for _, tier in ipairs(tiers) do
                for _, i in ipairs(tier) do out[#out + 1] = i end
            end
            return out
        end

        local function matches(query)
            local found = visible()
            local exact = nil
            for _, i in ipairs(found) do
                if options.name(keys[i]):lower() == query or keys[i] == query then exact = i end
            end
            return found, exact
        end

        local function rows(vis)
            local out = {}
            local at  = 0
            local last
            for _, i in ipairs(vis) do
                local id = conf.section(keys[i])
                if id and id ~= last then
                    if #out > 0 then out[#out + 1] = { gap = true } end
                    out[#out + 1] = { heading = options.section(keys[i]) }
                end
                last          = id
                out[#out + 1] = { index = i }
                if i == cursor then at = #out end
            end
            return out, at
        end

        local function heading_text(label)
            return string.format("%s%s%s%s", theme.b(true), theme.c("text_color"), theme.escape(label), theme.b(false))
        end

        local function value_text(key, val)
            local swatch = key:find("_color$") and theme.swatch(val, options.ffmpeg_colors[key] and ffmpeg.color_hex(val) or nil)
            if swatch then return swatch end
            if type(conf.default(key)) == "boolean" and (val == "yes" or val == "no") then return string.format("%s%s", theme.c(val == "yes" and "on_color" or "off_color"), theme.escape(shown(key, val))) end
            return string.format("%s%s", theme.c("value_color"), theme.escape(shown(key, val)))
        end

        local function row_text(key, hovered)
            local val = value(key)
            local eff = conf.format(effective[key])
            if not val then
                return string.format("%s%s %s", hovered and "" or theme.c("dim_text_color"), theme.escape(options.name(key)), value_text(key, eff))
            end
            local mark = values[key] ~= nil and "*" or ""
            local over = eff ~= val and string.format(" %s%s", theme.c("warning_color"), theme.escape(lang.t("settings_overridden", { value = shown(key, eff) }))) or ""
            return string.format("%s%s %s%s", theme.escape(options.name(key)), mark, value_text(key, val), over)
        end

        local function draw()
            if not active then return end
            local vis = visible()
            if #vis > 0 and (ui.position(vis, cursor) == 0 or search.query() ~= query and search.query() ~= "") then cursor = vis[1] end
            query = search.query()
            local tips = {}
            for i, key in ipairs(keys) do
                tips[i] = { key }
                for _, line in ipairs(options.describe(key, effective.video_encoder)) do tips[i][#tips[i] + 1] = line end
            end
            local list, at = rows(vis)
            local body     = ui.list(#list, at, function(k)
                local row = list[k]
                if row.gap then return "" end
                if row.heading then return heading_text(row.heading) end
                return row_text(keys[row.index], row.index == cursor)
            end, ui.tip_lines(tips))
            if #vis == 0 then
                body = search.empty()
            else
                body = body .. ui.tips(tips[cursor])
            end

            local title   = lang.t("config_editor", { name = name .. ".conf" })
            local section = #vis > 0 and options.section(keys[cursor])
            if section then title = string.format("%s %s %s", title, state.opts.menu_path_separator, section) end
            title = title .. (dirty() and " *" or "")
            local hints = search.hints({ { "Up/Down", "navigate" }, { "Enter", "edit" }, { "u", "unset" }, { "U", "unset_all" }, { "l", "load_current" }, { "s", "save" }, { "/", "search" }, { "Esc", "close" } })
            ov.data = search.title(title) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints)
            ov:update()
        end

        local function move_cursor(delta)
            cursor = ui.step(visible(), cursor, delta)
            draw()
        end

        local function changed(key, val)
            set(key, val)
            apply_live()
        end

        local function edit()
            if #visible() == 0 then return end
            local key   = keys[cursor]
            local label = options.name(key)
            local cur   = value(key) or conf.format(effective[key])
            if type(conf.default(key)) == "boolean" then
                changed(key, conf.format(cur ~= "yes"))
                return draw()
            end

            teardown()
            if pickers[key] then
                local before = session.values()
                local snap   = snapshot()
                return pickers[key](function()
                    local after = session.values()
                    restore(snap)
                    for k, v in pairs(after) do
                        if known[k] and v ~= before[k] then set(k, v) end
                    end
                    apply_live()
                    open()
                end)
            end
            local function type_value()
                ui_input.show({
                    title       = label,
                    current     = cur,
                    hint        = options.hint(key),
                    allow_space = true,
                    on_cancel   = open,
                    on_submit   = function(input)
                        local conv = conf.parse_value(key, input)
                        if conv == nil or not options.valid(key, input) then
                            notify.show(lang.t("value_invalid", { label = label, value = input }), true, "warn")
                        else
                            changed(key, conf.format(conv))
                        end
                        open()
                    end
                })
            end

            local list = options.choices(key)
            if not list then return type_value() end
            ui_list.show(label, list, cur, function(val)
                changed(key, val)
                open()
            end, open, {
                keys  = options.typed(key) and { { "e", "edit", type_value, any = true } } or nil,
                label = function(val) return options.value_name(key, val) end
            })
        end

        local function unset()
            if #visible() == 0 then return end
            if not value(keys[cursor]) then return notify.show(lang.t("settings_not_set", { key = options.name(keys[cursor]), name = name .. ".conf" }), true) end
            changed(keys[cursor], false)
            draw()
        end

        local function unset_all()
            local lines = {}
            for _, key in ipairs(keys) do
                if value(key) then lines[#lines + 1] = change_line(key, value(key), nil) end
            end
            if #lines == 0 then return notify.show(lang.t("settings_nothing_to_unset", { name = name .. ".conf" }), true) end
            teardown()
            ui_confirm.show(lang.t("settings_unset_all", { name = name .. ".conf" }), "", function()
                for _, key in ipairs(keys) do
                    if value(key) then set(key, false) end
                end
                apply_live()
                open()
            end, open, lines)
        end

        local function load_current()
            local pending, lines = loads(value, inherited, live)
            if #pending == 0 then return notify.show(lang.t("settings_nothing_to_load", { name = name .. ".conf" }), true) end
            teardown()
            ui_confirm.show(lang.t("settings_load", { name = name .. ".conf" }), "", function()
                for _, p in ipairs(pending) do set(p.key, p.val) end
                apply_live()
                notify.show(lang.t("settings_loaded", { count = #pending }))
                open()
            end, open, lines)
        end

        local function changes()
            local out = {}
            for _, key in ipairs(keys) do
                if values[key] ~= nil then out[#out + 1] = change_line(key, own[key], values[key] or nil) end
            end
            return out
        end

        local function close()
            if search.filtering() then return search.clear() end
            teardown()
            if not dirty() then return finish() end
            ui_choice.show(lang.t("settings_unsaved", { name = name .. ".conf" }), "", {
                { key = "1", alt = "ENTER", label = lang.t("choice_save") },
                { key = "2", label = lang.t("choice_discard") },
                { key = "3", label = lang.t("choice_cancel") }
            }, 3, function(idx)
                if idx == 1 then
                    save(finish)
                elseif idx == 2 then
                    values = {}
                    revert()
                    finish()
                else
                    open()
                end
            end, changes())
        end

        search = list_search.new({
            prefix  = "set",
            matches = matches,
            redraw  = draw,
            move    = move_cursor,
            pick    = function(i)
                cursor = i
                edit()
            end
        })

        mp.add_forced_key_binding("UP", "set-up", function() move_cursor(-1) end, {repeatable = true})
        mp.add_forced_key_binding("DOWN", "set-down", function() move_cursor(1) end, {repeatable = true})
        mp.add_forced_key_binding("j", "set-j", function() move_cursor(1) end, {repeatable = true})
        mp.add_forced_key_binding("k", "set-k", function() move_cursor(-1) end, {repeatable = true})
        mp.add_forced_key_binding("ENTER", "set-enter", edit)
        mp.add_forced_key_binding("u", "set-unset", unset)
        mp.add_forced_key_binding("U", "set-unset-all", unset_all)
        mp.add_forced_key_binding("l", "set-load", load_current)
        mp.add_forced_key_binding("s", "set-save", function()
            if not dirty() then return notify.show(lang.t("settings_nothing_to_save", { name = name .. ".conf" }), true) end
            teardown()
            ui_confirm.show(lang.t("settings_save", { name = name .. ".conf" }), "", function() save(open) end, open, changes())
        end)
        mp.add_forced_key_binding("/", "set-search", search.start)
        mp.add_forced_key_binding("ESC", "set-esc", close)
        draw()
    end

    open()
end

function M.save_session(name, enabled, after)
    local own            = conf.file_options(name)
    local pending, lines = loads(function(key) return own[key] end, conf.resolve(name, cleared_of(own)), session.values())
    if #pending == 0 then
        notify.show(lang.t("settings_nothing_to_save_session", { name = name .. ".conf" }), true)
        return after(false)
    end
    ui_confirm.show(lang.t("settings_save_session", { name = name .. ".conf" }), "", function()
        local values = {}
        for _, p in ipairs(pending) do values[p.key] = p.val end
        if not conf.save_options(name, values) then
            notify.show(lang.t("settings_save_failed", { name = name }), true, "error")
            return after(false)
        end
        notify.show(lang.t("settings_saved", { name = name }))
        if enabled then return after(false) end
        ui_choice.show(lang.t("settings_enable", { name = name }), common.display_path(conf.main_path()), {
            { key = "1", alt = "ENTER", label = lang.t("choice_yes") },
            { key = "2", label = lang.t("choice_no") }
        }, 2, function(idx) after(idx == 1) end)
    end, function() after(false) end, lines)
end

return M
