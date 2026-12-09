local effects        = require 'src.effects'
local ui_input       = require 'src.ui_input'
local ui_presets     = require 'src.ui_presets'
local ui_effect_edit = require 'src.ui_effect_edit'
local preset_files   = require 'src.preset_files'
local list_search    = require 'src.list_search'
local state          = require 'src.state'
local notify         = require 'src.notify'
local theme          = require 'src.theme'
local lang           = require 'src.lang'
local ui             = require 'src.ui'
local view           = require 'src.view'

local M = {}

function M.show(on_close, tips)
    local v      = view.new("effects", on_close)
    local cursor = 1
    local rows   = {}
    local descs  = {}
    local saved  = { session = state.snapshot(), effects = {} }
    local search
    for i, inst in ipairs(state.effects) do
        local params = {}
        for k, v in pairs(inst.params) do params[k] = v end
        saved.effects[i] = { name = inst.name, params = params, lines = inst.lines }
    end

    local function cleanup()
        v:close()
    end

    local function cancel()
        local kept = {}
        for _, inst in ipairs(saved.effects) do
            if effects.preset(inst.name) then kept[#kept + 1] = inst end
        end
        state.restore(saved.session)
        state.effects = kept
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
                local val = state.opts.effects_enabled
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
        if row and row.kind == "preset" then
            hints[#hints + 1] = { "e", "edit" }
            hints[#hints + 1] = { "t", "tweak" }
        end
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
        v:render(search.title(lang.t("menu_effects")) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
    end

    local function set_enabled(enabled)
        if #state.set("effects_enabled", enabled) > 0 then
            notify.show(lang.t("value_set", { label = lang.t("menu_lossless_cut"), value = lang.t("value_off") }))
        end
        notify.show(lang.t("value_set", { label = lang.t("menu_effects"), value = lang.t(enabled and "value_on" or "value_off") }))
    end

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
            return draw()
        end

        local pr = prompts[idx]
        ui_input.show({
            title     = string.format("%s %s %s", effects.title(p), state.opts.menu_path_separator, pr.label),
            current   = pr.default,
            hint      = pr.hint,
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
        prompt_params(inst and effects.resolve(inst) or p, params, 1)
    end

    local function tweak_preset(p)
        local inst  = effects.instance(p.id)
        local lines = inst and inst.lines or effects.body(p)
        local name  = lang.t("effects_tweak_title", { name = effects.title(p) })
        ui_effect_edit.show({
            preset   = p,
            lines    = lines,
            title    = string.format("%s %s %s", lang.t("menu_effects"), state.opts.menu_path_separator, name),
            on_apply = function(texts)
                if not effects.instance(p.id) then
                    state.effects[#state.effects + 1] = { name = p.id, params = {} }
                    notify.show(lang.t("effects_added", { name = effects.title(p) }))
                end
                effects.instance(p.id).lines = texts
            end
        })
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
    v:on_hide(search.close)

    local function bind()
        local function move_up() move(-1) end
        local function move_down() move(1) end

        v:bind("UP", "fx-up", move_up, {repeatable = true})
        v:bind("DOWN", "fx-down", move_down, {repeatable = true})
        v:bind("j", "fx-j", move_down, {repeatable = true})
        v:bind("k", "fx-k", move_up, {repeatable = true})

        v:bind("TAB", "fx-tab", function()
            local row = rows[cursor]
            if not row or #navigable(visible()) == 0 then return end
            if row.kind == "toggle" then
                set_enabled(not state.opts.effects_enabled)
                draw()
            else
                toggle_preset(row.preset)
            end
        end)
        v:bind("ENTER", "fx-enter", cleanup)

        v:bind("e", "fx-e", function()
            local row = rows[cursor]
            if row and row.kind == "preset" then edit_preset(row.preset) end
        end)

        v:bind("t", "fx-t", function()
            local row = rows[cursor]
            if row and row.kind == "preset" then tweak_preset(row.preset) end
        end)

        v:bind("m", "fx-m", function()
            local heading = string.format("%s %s %s", lang.t("menu_effects"), state.opts.menu_path_separator, lang.t("presets_manage"))
            ui_presets.show({
                title = heading,
                kind  = {
                    ext    = "eff",
                    block  = true,
                    all    = effects.all,
                    reload = effects.reload_presets,
                    label  = effects.title,
                    edit   = function(p)
                        local name = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new")
                        ui_effect_edit.show({ preset = p, title = string.format("%s %s %s", heading, state.opts.menu_path_separator, name) })
                    end
                }
            })
        end)

        v:bind("/", "fx-search", search.start)
        v:bind("ESC", "fx-esc", function()
            if search.filtering() then return search.clear() end
            cancel()
        end)
    end

    v:on_open(function()
        rebuild_rows()
        if cursor > #rows then cursor = #rows end
        bind()
        draw()
    end)
    view.push(v)
end

return M
