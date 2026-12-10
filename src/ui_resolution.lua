local fmt            = require 'src.fmt'
local drafts         = require 'src.drafts'
local resolution     = require 'src.resolution'
local autocrop       = require 'src.autocrop'
local ui_input       = require 'src.ui_input'
local ui_list        = require 'src.ui_list'
local ui_presets     = require 'src.ui_presets'
local ui_preset_save = require 'src.ui_preset_save'
local ui_preset_edit = require 'src.ui_preset_edit'
local preset_files   = require 'src.preset_files'
local list_search    = require 'src.list_search'
local state          = require 'src.state'
local notify         = require 'src.notify'
local theme          = require 'src.theme'
local lang           = require 'src.lang'
local ui             = require 'src.ui'
local view           = require 'src.view'

local M = {}

function M.set_enabled(enabled)
    local changed = state.set("resolution_enabled", enabled)
    if enabled then autocrop.forget() end
    if #changed > 0 then
        notify.show(lang.t("value_set", { label = lang.t("menu_lossless_cut"), value = lang.t("value_off") }))
    end
    notify.show(lang.t("value_set", { label = lang.t("menu_resolution"), value = lang.t(enabled and "value_on" or "value_off") }))
end

function M.set_chain(text)
    state.set("resolution", text)
    if text ~= "" and not state.opts.resolution_enabled then M.set_enabled(true) end
end

local function splice(list, at, remove, insert)
    local out = {}
    for i = 1, at - 1 do out[#out + 1] = list[i] end
    for _, item in ipairs(insert) do out[#out + 1] = item end
    for i = at + remove, #list do out[#out + 1] = list[i] end
    return out
end

local function pad(text, width)
    return theme.escape(text) .. string.rep("\\h", width - fmt.text_len(text))
end

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function preset_kind()
    return {
        ext        = "res",
        all        = resolution.all,
        reload     = resolution.reload,
        valid_name = resolution.valid_name,
        name_hint  = lang.t("hint_resolution_name")
    }
end

function M.show(on_close, tips, edit)
    local snap   = edit and state.snapshot()
    local draft  = edit and drafts.new("res")
    local v      = view.new("resolution", edit and function()
        draft.drop()
        state.restore(snap)
        if on_close then on_close() end
    end or on_close)
    local meta   = edit and ui_preset_edit.new({ kind = preset_kind(), preset = edit.preset, draft = edit.draft and edit.draft.meta, chain = function() return state.opts.resolution end })
    local cursor = 1
    local rows   = {}
    local layers = {}
    local focus  = nil
    local child  = nil
    local pick_preset
    local search

    local function back()
        view.back_to(v)
    end

    local function cleanup()
        if not v.active then return end
        child = nil
        v:close()
    end

    local function drop()
        child = nil
        v:close()
    end

    local function set_text(text)
        if edit then return state.override("resolution", text) end
        M.set_chain(text)
    end

    local function rebuild_rows()
        layers = resolution.parse(state.opts.resolution) or {}
        rows   = edit and {} or { { kind = "toggle" } }
        for _, field in ipairs(edit and meta.fields() or {}) do rows[#rows + 1] = { kind = "meta", field = field } end
        rows[#rows + 1] = { kind = "presets" }
        local top       = #rows
        if #layers > 0 then
            rows[#rows + 1] = { kind = "gap" }
            rows[#rows + 1] = { kind = "header" }
        end
        for i in ipairs(layers) do rows[#rows + 1] = { kind = "layer", index = i } end
        rows[#rows + 1] = { kind = "gap" }
        rows[#rows + 1] = { kind = "chain" }
        if cursor > #rows then cursor = #rows end
        if rows[cursor].kind == "gap" or rows[cursor].kind == "header" then cursor = top end
    end

    local function active_preset()
        local current = state.opts.resolution:lower():match("^%s*(.-)%s*$")
        for _, p in ipairs(resolution.presets()) do
            if current == p.label:lower() or current == p.id:lower() then return p end
        end
        return nil
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do
            local text = ""
            if row.kind == "toggle" then
                text = lang.t("menu_resolution")
            elseif row.kind == "meta" then
                text = meta.text(row.field)
            elseif row.kind == "presets" then
                local in_use = active_preset()
                text         = lang.t("chain_presets") .. (in_use and " " .. in_use.label or "")
            elseif row.kind == "chain" then
                text = lang.t("chain") .. " " .. state.opts.resolution
            elseif row.kind == "layer" then
                text = resolution.layer_text(layers[row.index])
            end
            out[i] = text
        end
        return out
    end

    local function visible()
        if not search.filtering() then return ui.visible(#rows, function() return true end) end
        local names = labels()
        return ui.visible(#rows, function(i) return search.keep(names[i]) end)
    end

    local function navigable()
        local out = {}
        for _, i in ipairs(visible()) do
            if rows[i].kind ~= "gap" and rows[i].kind ~= "header" then out[#out + 1] = i end
        end
        return out
    end

    local function commit(list)
        set_text(resolution.format(list))
        rebuild_rows()
    end

    local function store()
        if not draft or not v.active then return end
        local was = edit.preset and edit.preset.chain or ""
        draft.update(trim(state.opts.resolution) ~= trim(was) or meta.changed(), meta.label(), { preset = meta.preset(), meta = meta.values(), chain = state.opts.resolution })
    end

    local function draw()
        store()
        local steps, err = resolution.trace(state.opts.resolution)
        local source     = resolution.source()
        steps            = steps or {}

        local o       = state.opts
        local default = o.scaler_down == o.scaler_up and o.scaler_down or o.scaler_down .. "/" .. o.scaler_up
        local cells   = {}
        local width   = { 0, 0, 0 }
        for i, layer in ipairs(layers) do
            local step   = steps[i]
            local auto   = layer.kind == "auto"
            local mode   = (auto or resolution.keeps_aspect(layer)) and "-" or (layer.mode or (layer.kind == "preset" and "-" or o.resolution_mode))
            local scaler = auto and "-" or layer.scaler or (step and (step.scaler or "-")) or default
            local cell   = { layer.size, mode, scaler }
            for c = 1, 3 do width[c] = math.max(width[c], fmt.text_len(cell[c])) end
            cells[i] = cell
        end

        local vis = visible()
        local nav = navigable()
        if #nav > 0 and ui.position(nav, cursor) == 0 then cursor = nav[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            if row.kind == "gap" then
                return ""
            elseif row.kind == "header" then
                return string.format("%s%s", theme.c("dim_text_color"), theme.escape(lang.t("chain_layers")))
            elseif row.kind == "meta" then
                return meta.line(row.field)
            elseif row.kind == "toggle" then
                local val = state.opts.resolution_enabled
                    and string.format("%s%s", theme.c("on_color"), state.opts.on_text)
                    or  string.format("%s%s", theme.c("off_color"), state.opts.off_text)
                return string.format("%s > %s", theme.escape(lang.t("menu_resolution")), val)
            elseif row.kind == "chain" then
                local chain = state.opts.resolution ~= "" and state.opts.resolution or lang.t("value_none")
                return string.format("%s > %s%s", theme.escape(lang.t("chain")), theme.c("value_color"), theme.escape(chain))
            elseif row.kind == "presets" then
                local in_use = active_preset()
                return string.format("%s >%s%s", theme.escape(lang.t("chain_presets")), theme.c("value_color"), in_use and " " .. theme.escape(in_use.label) or "")
            end

            local layer = layers[row.index]
            local cell  = cells[row.index]
            local step  = steps[row.index]
            local prev  = steps[row.index - 1] or steps.source
            local mode  = pad(cell[2], width[2])
            local sc    = pad(cell[3], width[3])
            mode        = layer.mode and theme.c("value_color") .. mode .. theme.c("text_color") or mode
            sc          = layer.scaler and theme.c("value_color") .. sc .. theme.c("text_color") or sc
            local sizes = ""
            if step and step.auto then
                sizes = string.format("%s%s", theme.c("dim_text_color"), theme.escape(lang.t("resolution_auto_" .. step.auto)))
            elseif step and prev and not o.layer_preview then
                sizes = string.format("%s%s -> %s", theme.c("dim_text_color"), resolution.dims(prev), resolution.dims(step))
            elseif err and row.index == #steps + 1 then
                sizes = string.format("%s!", theme.c("error_color"))
            end
            return string.format("\\h%s\\h\\h%s\\h\\h%s\\h\\h%s", pad(cell[1], width[1]), mode, sc, sizes)
        end)
        if #vis == 0 then body = search.empty() end

        local row     = #nav > 0 and rows[cursor] or nil
        local summary = err or (source and resolution.describe(state.opts.resolution) or lang.t("no_video"))
        local head    = search.title(v:path(edit and edit.title or lang.t("menu_resolution")))
        if o.layer_preview and source and row and row.kind == "layer" then
            local step = steps[row.index]
            local text = step and string.format("%s -> %s", resolution.dims(steps.source), resolution.dims(step)) or err or ""
            summary    = lang.t("resolution_after", { layer = layers[row.index].size, sizes = text })
        end
        if summary ~= "" then head = head .. ui.dim(summary) end

        local hints = { { "Up/Down", "navigate" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "Enter", "edit" }, { "Esc", "close" } }
        if row and row.kind == "layer" then
            hints = { { "Up/Down", "navigate" }, { "Shift+Up/Down", "move" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "m", "mode" }, { "S", "scaler" }, { "d", "delete" }, { "Enter", "edit" }, { "Esc", "close" } }
            if layers[row.index].kind == "preset" then table.insert(hints, #hints - 1, { "x", "expand" }) end
        elseif row and row.kind == "toggle" then
            hints = { { "Up/Down", "navigate" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "Tab/Enter", "toggle" }, { "Esc", "close" } }
        end
        if edit then
            for _, hint in ipairs(hints) do
                if hint[1] == "s" then hint[2] = "save" end
            end
        end
        if search.filtering() then
            for h = #hints, 1, -1 do
                if hints[h][2] == "move" then table.remove(hints, h) end
            end
        end
        table.insert(hints, #hints, { "/", "search" })
        v:render(head .. "\\N" .. body .. "\\N" .. ui.tooltip(search.hints(hints)))
    end

    local function prompt(title, current, allow_empty, compose)
        child = ui_input.refresh
        ui_input.show({
            title       = title,
            current     = current,
            hint        = lang.t("hint_resolution"),
            tips        = tips,
            history     = resolution.history,
            allow_space = true,
            on_cancel   = function() focus = nil end,
            preview     = function(input)
                local parsed, bad = resolution.parse(input)
                if not parsed then return resolution.unknown(bad) end
                return resolution.describe(resolution.format(compose(parsed)))
            end,
            on_submit   = function(input)
                local parsed, bad = resolution.parse(input)
                if not parsed then
                    notify.show(resolution.unknown(bad), true, "warn")
                elseif #parsed > 0 or allow_empty then
                    resolution.remember(input)
                    commit(compose(parsed))
                end
            end
        })
    end

    local function toggle_row()
        local row = rows[cursor]
        if not row or row.kind ~= "toggle" then return end
        M.set_enabled(not state.opts.resolution_enabled)
        draw()
    end

    local function edit_row()
        local row = rows[cursor]
        if not row then return end
        if row.kind == "meta" then
            child = nil
            meta.edit(row.field)
        elseif row.kind == "toggle" then
            toggle_row()
        elseif row.kind == "presets" then
            pick_preset()
        elseif row.kind == "chain" then
            prompt(lang.t("chain"), state.opts.resolution, true, function(parsed) return parsed end)
        else
            local i = row.index
            prompt(lang.t("chain_layer"), resolution.layer_text(layers[i]), false, function(parsed) return splice(layers, i, 1, parsed) end)
        end
    end

    local function add_layer()
        local row = rows[cursor]
        local at  = (row and row.kind == "layer") and row.index + 1 or #layers + 1
        prompt(lang.t("chain_add"), "", false, function(parsed)
            focus = at
            return splice(layers, at, 0, parsed)
        end)
    end

    local function save_preset()
        child = nil
        if edit then
            if trim(state.opts.resolution) == "" then return notify.show(lang.t("presets_nothing"), true, "warn") end
            return meta.save({ chain = state.opts.resolution }, drop)
        end
        ui_preset_save.show({
            chain = state.opts.resolution,
            kind  = preset_kind()
        })
    end

    local function leave()
        child = nil
        meta.leave(edit.preset and edit.preset.chain or "", state.opts.resolution, save_preset, drop, cleanup)
    end

    pick_preset = function()
        local row   = rows[cursor]
        local at    = (row and row.kind == "layer") and row.index + 1 or #layers + 1
        local title = lang.t("chain_presets")
        local list, descs, source, items, width

        local function load()
            list   = resolution.presets()
            descs  = preset_files.descriptions(list, "res")
            source = resolution.source()
            items  = {}
            width  = 0
            child  = back
            for i, p in ipairs(list) do
                items[i] = p.label
                width    = math.max(width, fmt.text_len(p.chain))
            end
            local in_use = active_preset()
            return items, in_use and in_use.label
        end

        local function manage()
            child = nil
            ui_presets.show({
                title = lang.t("presets_manage"),
                kind  = {
                    ext    = "res",
                    all    = resolution.all,
                    reload = function() resolution.reload() end,
                    detail = function(p) return p.chain end,
                    edit   = function(p)
                        local name = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new")
                        M.show(nil, tips, { preset = p, title = name })
                    end
                }
            })
        end

        local function detail(i)
            local p   = list[i]
            local out = source and resolution.output(p.label)
            return pad(p.chain, width) .. (out and "\\h\\h-> " .. out or "")
        end

        local function add(label)
            focus = at
            commit(splice(layers, at, 0, resolution.parse(label) or {}))
        end

        local _, in_use = load()
        local keys      = edit and {} or { { "m", "manage", manage, any = true, stay = true }, { "s", "save_as", save_preset, any = true, stay = true } }
        ui_list.show(title, items, in_use, add, nil, { detail = detail, describe = function(i) return descs[list[i]] end, action = "add", empty = lang.t("presets_none"), keys = keys, reload = load })
    end

    local function pick_option(key, options, default)
        local row = rows[cursor]
        if not row or row.kind ~= "layer" then return end
        local layer = layers[row.index]
        if layer.kind == "auto" or (key == "mode" and resolution.keeps_aspect(layer)) then return end

        local fallback = lang.t("resolution_default", { value = default })
        local items    = { fallback }
        for _, opt in ipairs(options) do items[#items + 1] = opt end
        local title    = lang.t("resolution_" .. key)

        child = back
        ui_list.show(title, items, layer[key] or fallback, function(val)
            layer[key] = val ~= fallback and val or nil
            commit(layers)
        end)
    end

    local function pick_mode()
        pick_option("mode", resolution.modes, state.opts.resolution_mode)
    end

    local function pick_scaler()
        local o = state.opts
        pick_option("scaler", resolution.scalers, o.scaler_down == o.scaler_up and o.scaler_down or o.scaler_down .. "/" .. o.scaler_up)
    end

    local function delete_layer()
        local row = rows[cursor]
        if not row or row.kind ~= "layer" then return end
        table.remove(layers, row.index)
        commit(layers)
        draw()
    end

    local function expand_layer()
        local row = rows[cursor]
        if not row or row.kind ~= "layer" then return end
        local out = resolution.expand(layers, row.index)
        if not out then return end
        commit(out)
        draw()
    end

    local function move_layer(delta)
        local row = rows[cursor]
        if search.filtering() or not row or row.kind ~= "layer" then return end
        local i, j = row.index, row.index + delta
        if not layers[j] then return end
        layers[i], layers[j] = layers[j], layers[i]
        cursor               = cursor + delta
        commit(layers)
        draw()
    end

    local function bind()
        local function move(delta)
            cursor = ui.step(navigable(), cursor, delta)
            draw()
        end

        v:bind("UP", "res-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "res-down", function() move(1) end, {repeatable = true})
        v:bind("k", "res-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "res-j", function() move(1) end, {repeatable = true})
        v:bind("shift+UP", "res-move-up", function() move_layer(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "res-move-down", function() move_layer(1) end, {repeatable = true})
        v:bind("K", "res-K", function() move_layer(-1) end, {repeatable = true})
        v:bind("J", "res-J", function() move_layer(1) end, {repeatable = true})
        v:bind("TAB", "res-tab", toggle_row)
        v:bind("ENTER", "res-enter", edit_row)
        v:bind("a", "res-a", add_layer)
        v:bind("m", "res-m", pick_mode)
        v:bind("S", "res-S", pick_scaler)
        v:bind("p", "res-p", pick_preset)
        v:bind("s", "res-s", save_preset)
        v:bind("d", "res-d", delete_layer)
        v:bind("x", "res-x", expand_layer)
        v:bind("/", "res-search", search.start)
        v:bind("ESC", "res-esc", function()
            if search.filtering() then return search.clear() end
            if edit then return leave() end
            cleanup()
        end)
    end

    search = list_search.new({
        prefix = "res",
        labels = labels,
        redraw = draw,
        move   = function(delta)
            cursor = ui.step(navigable(), cursor, delta)
            draw()
        end,
        pick   = function(i)
            cursor = i
            draw()
        end
    })
    v:on_hide(search.close)

    v:on_open(function()
        rebuild_rows()
        for i, row in ipairs(rows) do
            if focus and row.kind == "layer" and row.index == focus then cursor = i end
        end
        focus = nil
        child = nil
        bind()
        draw()
    end)

    autocrop.listen(edit and "resolution_preset" or "resolution", function()
        if v.active then draw() end
    end)

    ui.on_file(edit and "resolution_preset" or "resolution", function()
        if v.active then
            rebuild_rows()
            return draw()
        end
        if child then child() end
    end)

    if edit then state.override("resolution", edit.draft and edit.draft.chain or edit.preset and edit.preset.chain or "") end
    view.push(v)
end

function M.recover(data)
    local p = data.preset and ui_preset_save.find(preset_kind(), data.preset.file, data.preset.name)
    M.show(nil, nil, { preset = p, draft = data, title = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new") })
end

return M
