local mp           = require 'mp'
local effects      = require 'src.effects'
local ui_input     = require 'src.ui_input'
local ui_presets   = require 'src.ui_presets'
local preset_files = require 'src.preset_files'
local list_search  = require 'src.list_search'
local state        = require 'src.state'
local notify       = require 'src.notify'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local ui           = require 'src.ui'

local M = {}

function M.show(on_close, tips)
    local ov     = mp.create_osd_overlay("ass-events")
    local active = false
    local cursor = 1
    local rows   = {}
    local descs  = {}
    local saved  = { enabled = state.effects_enabled, lossless = state.opts.lossless_cut, effects = {} }
    local search
    for i, inst in ipairs(state.effects) do
        local params = {}
        for k, v in pairs(inst.params) do params[k] = v end
        saved.effects[i] = { name = inst.name, params = params }
    end

    local function remove_bindings()
        mp.remove_key_binding("fx-up")
        mp.remove_key_binding("fx-down")
        mp.remove_key_binding("fx-j")
        mp.remove_key_binding("fx-k")
        mp.remove_key_binding("fx-tab")
        mp.remove_key_binding("fx-enter")
        mp.remove_key_binding("fx-e")
        mp.remove_key_binding("fx-m")
        mp.remove_key_binding("fx-search")
        mp.remove_key_binding("fx-esc")
    end

    local function teardown()
        if not active then return end
        active         = false
        state.ui_owner = nil
        search.close()
        ov:remove()
        remove_bindings()
    end

    local function cleanup()
        if not active then return end
        teardown()
        if on_close then on_close() end
    end

    local function cancel()
        local kept = {}
        for _, inst in ipairs(saved.effects) do
            if effects.preset(inst.name) then kept[#kept + 1] = inst end
        end
        state.effects_enabled   = saved.enabled
        state.opts.lossless_cut = saved.lossless
        state.effects           = kept
        cleanup()
    end

    local function rebuild_rows()
        rows  = { { kind = "toggle" } }
        descs = preset_files.descriptions(effects.list(), "eff", true)
        for p, lines in pairs(descs) do descs[p] = ui.join_tips(lines, tips) end
        local file = nil
        for _, p in ipairs(effects.list()) do
            if p.file ~= file then
                file            = p.file
                rows[#rows + 1] = { kind = "header", file = file }
            end
            rows[#rows + 1] = { kind = "preset", preset = p }
        end
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.kind == "preset" and row.preset.file .. "/" .. effects.title(row.preset) or "" end
        return out
    end

    local function visible()
        local names = labels()
        local keep  = {}
        for i, row in ipairs(rows) do
            if row.kind == "preset" and search.keep(names[i]) then
                keep[i] = true
                for h = i - 1, 1, -1 do
                    if rows[h].kind == "header" then
                        keep[h] = true
                        break
                    end
                end
            elseif row.kind == "toggle" then
                keep[i] = not search.filtering()
            end
        end
        return ui.visible(#rows, function(i) return keep[i] end)
    end

    local function navigable(vis)
        local out = {}
        for _, i in ipairs(vis) do
            if rows[i].kind ~= "header" then out[#out + 1] = i end
        end
        return out
    end

    local function draw()
        local vis = visible()
        local nav = navigable(vis)
        if #nav > 0 and ui.position(nav, cursor) == 0 then cursor = nav[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            if row.kind == "toggle" then
                local val = state.effects_enabled
                    and string.format("%s%s", theme.c("on_color"), state.opts.on_text)
                    or  string.format("%s%s", theme.c("off_color"), state.opts.off_text)
                return string.format("%s > %s", theme.escape(lang.t("menu_effects")), val)
            elseif row.kind == "header" then
                return string.format("%s%s", theme.c("dim_text_color"), theme.escape(row.file))
            end
            local marker = effects.instance(row.preset.id) and string.format(" %s%s", theme.c("on_color"), state.opts.on_text) or ""
            return string.format("\\h%s%s", theme.escape(effects.title(row.preset)), marker)
        end, ui.tip_lines(descs))
        if #vis == 0 then body = search.empty() end
        local row   = #nav > 0 and rows[cursor]
        local hints = { { "Up/Down", "navigate" }, { "Tab", "toggle" } }
        if row and row.kind == "preset" then hints[#hints + 1] = { "e", "edit" } end
        hints[#hints + 1] = { "m", "manage" }
        hints[#hints + 1] = { "/", "search" }
        hints[#hints + 1] = { "Enter", "apply" }
        hints[#hints + 1] = { "Esc", "cancel" }
        hints             = search.hints(hints)
        if row and row.kind == "preset" then
            body = body .. ui.tips(descs[row.preset] or tips)
        elseif #vis > 0 then
            body = body .. ui.tips(tips)
        end
        ov.data = search.title(lang.t("menu_effects")) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints)
        ov:update()
    end

    local function set_enabled(enabled)
        state.effects_enabled = enabled
        if enabled and state.opts.lossless_cut then
            state.opts.lossless_cut = false
            notify.show(lang.t("value_set", { label = lang.t("menu_lossless_cut"), value = lang.t("value_off") }))
        end
        notify.show(lang.t("value_set", { label = lang.t("menu_effects"), value = lang.t(enabled and "value_on" or "value_off") }))
    end

    local open_ui
    local prompt_params

    local function apply_instance(name, params)
        local inst = effects.instance(name)
        if inst then
            inst.params = params
        else
            state.effects[#state.effects + 1] = { name = name, params = params }
        end
        notify.show(lang.t("effects_added", { name = effects.label(name) }))
    end

    prompt_params = function(p, params, idx)
        local prompts = {}
        if p.d then prompts[#prompts + 1] = { key = "d", label = lang.t("effects_duration"), default = params.d or p.d } end
        if p.params then
            for _, prm in ipairs(p.params) do
                local curve = effects.is_curve(prm.default)
                prompts[#prompts + 1] = {
                    key     = prm.key,
                    label   = lang.choose(prm.labels),
                    hint    = curve and lang.t("hint_easing") or nil,
                    curve   = curve,
                    default = params[prm.key] or prm.default
                }
            end
        end

        if idx > #prompts then
            apply_instance(p.id, params)
            open_ui()
            return
        end

        local pr = prompts[idx]
        ui_input.show({
            title     = string.format("%s %s %s", effects.title(p), state.opts.menu_path_separator, pr.label),
            current   = pr.default,
            hint      = pr.hint,
            on_cancel = open_ui,
            on_submit = function(input)
                if input == "" then input = tostring(pr.default) end
                local num     = tonumber(input)
                local numeric = type(pr.default) == "number"
                local ok      = false
                if pr.key == "d" then
                    ok = num ~= nil and num > 0
                elseif pr.curve then
                    ok = effects.is_curve(input)
                elseif numeric then
                    ok = num ~= nil
                else
                    ok = input ~= ""
                end
                if ok then
                    params[pr.key] = numeric and num or input
                    prompt_params(p, params, idx + 1)
                else
                    notify.show(lang.t("value_invalid", { label = pr.label, value = input }), true, "warn")
                    open_ui()
                end
            end
        })
    end

    local function toggle_preset(p)
        for i, inst in ipairs(state.effects) do
            if inst.name == p.id then
                table.remove(state.effects, i)
                notify.show(lang.t("effects_removed", { name = effects.title(p) }))
                draw()
                return
            end
        end
        apply_instance(p.id, {})
        draw()
    end

    local function edit_preset(p)
        local inst   = effects.instance(p.id)
        local params = {}
        if inst then
            for k, val in pairs(inst.params) do params[k] = val end
        end
        teardown()
        prompt_params(p, params, 1)
    end

    local function move(delta)
        cursor = ui.step(navigable(visible()), cursor, delta)
        draw()
    end

    search = list_search.new({
        prefix = "fx",
        labels = labels,
        redraw = draw,
        move   = move,
        pick   = function(i)
            cursor = i
            toggle_preset(rows[i].preset)
        end
    })

    local function bind()
        local function move_up() move(-1) end
        local function move_down() move(1) end

        mp.add_forced_key_binding("UP", "fx-up", move_up, {repeatable = true})
        mp.add_forced_key_binding("DOWN", "fx-down", move_down, {repeatable = true})
        mp.add_forced_key_binding("j", "fx-j", move_down, {repeatable = true})
        mp.add_forced_key_binding("k", "fx-k", move_up, {repeatable = true})

        mp.add_forced_key_binding("TAB", "fx-tab", function()
            local row = rows[cursor]
            if not row or #navigable(visible()) == 0 then return end
            if row.kind == "toggle" then
                set_enabled(not state.effects_enabled)
                draw()
            else
                toggle_preset(row.preset)
            end
        end)
        mp.add_forced_key_binding("ENTER", "fx-enter", cleanup)

        mp.add_forced_key_binding("e", "fx-e", function()
            local row = rows[cursor]
            if row and row.kind == "preset" then edit_preset(row.preset) end
        end)

        mp.add_forced_key_binding("m", "fx-m", function()
            teardown()
            ui_presets.show({
                title    = string.format("%s %s %s", lang.t("menu_effects"), state.opts.menu_path_separator, lang.t("presets_manage")),
                on_close = open_ui,
                kind     = {
                    ext    = "eff",
                    block  = true,
                    all    = effects.all,
                    reload = effects.reload_presets,
                    label  = effects.title
                }
            })
        end)

        mp.add_forced_key_binding("/", "fx-search", search.start)
        mp.add_forced_key_binding("ESC", "fx-esc", function()
            if search.filtering() then return search.clear() end
            cancel()
        end)
    end

    open_ui = function()
        rebuild_rows()
        if cursor > #rows then cursor = #rows end

        ui.clear_osd()

        active        = true
        state.ui_owner = "effects"
        bind()
        draw()
    end

    open_ui()
end

return M
