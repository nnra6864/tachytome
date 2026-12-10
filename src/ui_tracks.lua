local fmt            = require 'src.fmt'
local drafts         = require 'src.drafts'
local tracks         = require 'src.tracks'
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

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function track_label(entry, track)
    if entry.kind == "mix" then return entry.name end
    return entry.title or track and track.title or lang.t("tracks_track", { n = entry.n })
end

local function mix_inputs(entry)
    local audio  = tracks.list("audio")
    local inputs = {}
    for _, e in ipairs(entry.inputs) do inputs[#inputs + 1] = track_label(e, e.kind == "source" and audio[e.n] or nil) end
    return table.concat(inputs, "+")
end

local function added(step, prev)
    local seen = {}
    for _, e in ipairs(prev or {}) do seen[e] = true end
    for _, e in ipairs(step) do
        if e.kind == "mix" and not seen[e] then return e end
    end
    return nil
end

local function track_details(entry, track)
    if entry.kind == "mix" then return lang.t("tracks_mix_of", { list = mix_inputs(entry) }) end
    if not track then return "" end
    local parts = {}
    if track.codec then parts[#parts + 1] = track.codec end
    if track["demux-channel-count"] then parts[#parts + 1] = track["demux-channel-count"] .. "ch" end
    if track["demux-w"] and track["demux-h"] then parts[#parts + 1] = track["demux-w"] .. "x" .. track["demux-h"] end
    if track.lang then parts[#parts + 1] = track.lang end
    return table.concat(parts, " ")
end

local function origin(entry)
    if entry.kind == "mix" then return track_details(entry) end
    return lang.t("tracks_source", { n = entry.n })
end

local function toggle(val)
    if val then return string.format("%s%s", theme.c("on_color"), state.opts.on_text) end
    return string.format("%s%s", theme.c("off_color"), state.opts.off_text)
end

local function pad(text, width)
    return theme.escape(text) .. string.rep("\\h", width - fmt.text_len(text))
end

local function labels(present)
    local out = {}
    local audio = tracks.list("audio")
    for _, e in ipairs(present) do out[#out + 1] = track_label(e, e.kind == "source" and audio[e.n] or nil) end
    if #out == 0 then return lang.t("value_none") end
    return table.concat(out, ", ")
end

local function splice(list, at, remove, insert)
    local out = {}
    for i = 1, at - 1 do out[#out + 1] = list[i] end
    for _, item in ipairs(insert) do out[#out + 1] = item end
    for i = at + remove, #list do out[#out + 1] = list[i] end
    return out
end

local function summary(text)
    local result, err = tracks.build(text, #tracks.list("audio"), #tracks.list("video"))
    if not result then return err end
    return lang.t("tracks_in_out", { input = #tracks.list("audio"), output = #result.audio })
end

local function preset_kind()
    return {
        ext        = "trk",
        all        = tracks.all,
        reload     = tracks.reload,
        valid_name = tracks.valid_name,
        name_hint  = lang.t("hint_tracks_save")
    }
end

function M.show(on_close, tips, edit)
    local snap   = edit and state.snapshot()
    local draft  = edit and drafts.new("trk")
    local v      = view.new("tracks", edit and function()
        draft.drop()
        state.restore(snap)
        if on_close then on_close() end
    end or on_close)
    local meta   = edit and ui_preset_edit.new({ kind = preset_kind(), preset = edit.preset, draft = edit.draft and edit.draft.meta, chain = function() return state.opts.tracks end })
    local kind   = state.opts.tracks_type == "video" and "video" or "audio"
    local cursor = 1
    local rows   = {}
    local output = nil
    local chain  = nil
    local err    = nil
    local focus  = nil
    local loaded = 0
    local child  = nil
    local open_picker
    local open_move
    local pick_preset
    local close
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

    local function save()
        state.set("tracks", tracks.format(chain))
    end

    local function rebuild()
        chain, err = tracks.parse(state.opts.tracks)
        rows       = {}
        output     = nil

        local function section(key)
            if #rows > 0 then rows[#rows + 1] = { kind = "gap" } end
            rows[#rows + 1] = { kind = "header", key = key }
        end

        if kind == "video" then
            for k, row in ipairs(tracks.rows("video") or {}) do rows[k] = { kind = "track", row = row, k = k } end
        elseif not chain then
            rows[1] = { kind = "chain" }
            rows[2] = { kind = "presets" }
        else
            local audio                = tracks.list("audio")
            local list, rerr           = tracks.rows("audio")
            local present, perr, steps = tracks.run(chain.layers, #audio)
            err                        = rerr or perr
            if list and #list > 0 then
                section("tracks_picks")
                for k, row in ipairs(list) do rows[#rows + 1] = { kind = "track", row = row, k = k } end
            end
            if #chain.layers > 0 then
                section("chain_layers")
                for i in ipairs(chain.layers) do
                    local step      = steps and steps[i]
                    rows[#rows + 1] = { kind = "layer", index = i, step = step, prev = steps and steps[i - 1], failed = not present and not step and i == #(steps or {}) + 1 }
                end
            end
            if #rows > 0 then rows[#rows + 1] = { kind = "gap" } end
            rows[#rows + 1] = { kind = "chain" }
            rows[#rows + 1] = { kind = "presets" }
            output          = audio
        end
        if edit and kind == "audio" then
            local top = {}
            for _, field in ipairs(meta.fields()) do top[#top + 1] = { kind = "meta", field = field } end
            top[#top + 1] = { kind = "gap" }
            for _, row in ipairs(rows) do top[#top + 1] = row end
            rows = top
        end
        if cursor > #rows then cursor = #rows end
        if cursor < 1 then cursor = 1 end
    end

    local function row_texts()
        local out = {}
        for i, row in ipairs(rows) do
            local text = ""
            if row.kind == "meta" then
                text = meta.text(row.field)
            elseif row.kind == "chain" then
                text = lang.t("chain") .. " " .. (chain and tracks.format(chain) or state.opts.tracks)
            elseif row.kind == "presets" then
                text = lang.t("chain_presets")
            elseif row.kind == "track" then
                text = track_label(row.row.entry, row.row.track) .. " " .. track_details(row.row.entry, row.row.track)
            elseif row.kind == "layer" then
                text = tracks.layer_text(chain.layers[row.index])
            end
            out[i] = text
        end
        return out
    end

    local function visible()
        if not search.filtering() then return ui.visible(#rows, function() return true end) end
        local texts = row_texts()
        return ui.visible(#rows, function(i) return search.keep(texts[i]) end)
    end

    local function navigable()
        local out = {}
        for _, i in ipairs(visible()) do
            local k = rows[i].kind
            if k == "chain" or k == "presets" or k == "track" or k == "layer" or k == "meta" then out[#out + 1] = i end
        end
        return out
    end

    local function fix_cursor()
        local nav = navigable()
        if #nav > 0 and ui.position(nav, cursor) == 0 then cursor = nav[1] end
    end

    local function preview()
        local row = rows[cursor]
        return state.opts.layer_preview and not search.filtering() and row and row.kind == "layer" and row or nil
    end

    local function preview_rows(row)
        local out = { { kind = "note", text = lang.t("tracks_after", { layer = tracks.layer_text(chain.layers[row.index]) }), color = "dim_text_color" } }
        if not row.step then
            out[2] = { kind = "note", text = err, color = "error_color" }
        elseif #row.step == 0 then
            out[2] = { kind = "note", text = lang.t("tracks_no_output"), color = "dim_text_color" }
        end
        for k, e in ipairs(row.step or {}) do out[#out + 1] = { kind = "out", entry = e, track = e.kind == "source" and output[e.n] or nil, k = k } end
        return out
    end

    local function displayed()
        local row = preview()
        if not row then
            local vis = visible()
            local out = {}
            for k, i in ipairs(vis) do out[k] = rows[i] end
            return out, ui.position(vis, cursor)
        end
        local list = preview_rows(row)
        if rows[1].key ~= "tracks_picks" then list[#list + 1] = { kind = "gap" } end
        for _, r in ipairs(rows) do
            if r.kind ~= "track" and r.key ~= "tracks_picks" then list[#list + 1] = r end
        end
        for i, r in ipairs(list) do
            if r == rows[cursor] then return list, i end
        end
        return list, 1
    end

    local function active_preset()
        local current = state.opts.tracks:lower():match("^%s*(.-)%s*$")
        for _, p in ipairs(tracks.presets()) do
            if current == p.label:lower() or current == p.id:lower() then return p end
        end
        return nil
    end

    local function store()
        if not draft or not v.active then return end
        local was = edit.preset and edit.preset.chain or ""
        draft.update(trim(state.opts.tracks) ~= trim(was) or meta.changed(), meta.label(), { preset = meta.preset(), meta = meta.values(), chain = state.opts.tracks })
    end

    local function draw()
        store()
        fix_cursor()
        local list, at = displayed()
        local widths   = { track = 0, layer = 0, out = 0 }
        for _, row in ipairs(list) do
            if row.kind == "track" then
                widths.track = math.max(widths.track, fmt.text_len(track_label(row.row.entry, row.row.track)))
            elseif row.kind == "layer" then
                widths.layer = math.max(widths.layer, fmt.text_len(tracks.layer_text(chain.layers[row.index])))
            elseif row.kind == "out" then
                widths.out = math.max(widths.out, fmt.text_len(track_label(row.entry, row.track)))
            end
        end

        local function line(row)
            if row.kind == "gap" then
                return ""
            elseif row.kind == "meta" then
                return meta.line(row.field)
            elseif row.kind == "header" then
                return string.format("%s%s", theme.c("dim_text_color"), theme.escape(lang.t(row.key)))
            elseif row.kind == "note" then
                return string.format("%s%s", theme.c(row.color), theme.escape(row.text or ""))
            elseif row.kind == "chain" then
                local text = chain and tracks.format(chain) or state.opts.tracks
                if text == "" then text = lang.t("value_none") end
                return string.format("%s > %s%s", theme.escape(lang.t("chain")), theme.c("value_color"), theme.escape(text))
            elseif row.kind == "presets" then
                local in_use = active_preset()
                return string.format("%s >%s%s", theme.escape(lang.t("chain_presets")), theme.c("value_color"), in_use and " " .. theme.escape(in_use.label) or "")
            elseif row.kind == "track" then
                local entry   = row.row.entry
                local details = track_details(entry, row.row.track)
                local line    = string.format("%s%s\\h> %s", ui.number_prefix(row.k), pad(track_label(entry, row.row.track), widths.track), toggle(row.row.on))
                if details ~= "" then line = string.format("%s %s%s", line, theme.c("dim_text_color"), theme.escape(details)) end
                return line
            elseif row.kind == "layer" then
                local text = pad(tracks.layer_text(chain.layers[row.index]), widths.layer)
                if row.failed then return string.format("\\h%s\\h\\h%s!", text, theme.c("error_color")) end
                if not row.step or state.opts.layer_preview then return "\\h" .. text end
                local mix = chain.layers[row.index].op == "mix" and added(row.step, row.prev)
                local to  = mix and string.format("%s = %s", mix.name, mix_inputs(mix)) or labels(row.step)
                return string.format("\\h%s\\h\\h%s-> %s", text, theme.c("dim_text_color"), theme.escape(to))
            end
            local label = pad(track_label(row.entry, row.track), widths.out)
            if row.entry.kind == "mix" then label = theme.c("value_color") .. label .. theme.c("text_color") end
            local details = row.entry.kind == "mix" and "" or track_details(row.entry, row.track)
            local tail    = details ~= "" and details .. ", " .. origin(row.entry) or origin(row.entry)
            return string.format("\\h%d %s\\h\\h%s%s", row.k, label, theme.c("dim_text_color"), theme.escape(tail))
        end

        local body = ui.list(#list, at, function(i) return line(list[i]) end)
        if #list == 0 and #rows > 0 then body = search.empty() end

        local title = { edit and edit.title or lang.t("menu_tracks"), lang.t("tracks_" .. kind) }
        local head  = search.title(v:path(title))
        local hints
        if kind == "video" then
            if #rows == 0 then body = string.format("\\N%s\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(lang.t("tracks_no_video")), theme.reset()) end
            hints = { { "Tab/Enter/0-9", "toggle" }, { "Up/Down", "navigate" }, { "a", "audio" }, { "p", "presets" }, { "s", "save_as" }, { "Esc", "close" } }
        else
            local sum = chain and summary(state.opts.tracks) or err
            if sum and sum ~= "" then head = head .. ui.dim(sum) end
            local row = rows[cursor]
            hints     = { { "Up/Down", "navigate" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "v", "video" }, { "Enter", "edit" }, { "Esc", "close" } }
            if row and row.kind == "track" then
                hints = { { "Up/Down", "navigate" }, { "Shift+Up/Down", "move" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "r", "rename" }, { "o", "position" }, { "v", "video" }, { "Tab/Enter/0-9", "toggle" }, { "Esc", "close" } }
            elseif row and row.kind == "layer" then
                local layer = chain.layers[row.index]
                hints       = { { "Up/Down", "navigate" }, { "Shift+Up/Down", "move" }, { "a", "add" }, { "p", "presets" }, { "s", "save_as" }, { "e", "type" } }
                if layer.op == "mix" then
                    hints[#hints + 1] = { "r", "rename" }
                    hints[#hints + 1] = { "o", "position" }
                end
                hints[#hints + 1] = { "v", "video" }
                hints[#hints + 1] = { "d", "delete" }
                if layer.op == "preset" then hints[#hints + 1] = { "x", "expand" } end
                hints[#hints + 1] = { "Enter", "edit" }
                hints[#hints + 1] = { "Esc", "close" }
            end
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

    local function same_row(a, b)
        return a.kind == b.kind and a.index == b.index and a.k == b.k
    end

    local function refresh(focus)
        focus = focus or rows[cursor]
        rebuild()
        for i, row in ipairs(rows) do
            if focus and same_row(row, focus) then cursor = i end
        end
        fix_cursor()
        draw()
    end

    local function commit(layers, video)
        chain.layers = layers
        if video then chain.video = video end
        save()
    end

    local function prompt(title, current, hint, history, compose, submit, after)
        local file = loaded
        local function done()
            if file == loaded and after then after() end
        end
        child = back
        ui_input.show({
            title       = title,
            current     = current,
            hint        = hint,
            tips        = history == tracks.history and tips or nil,
            history     = history,
            allow_space = true,
            on_cancel   = done,
            preview     = function(input)
                local text, cerr = compose(input)
                if not text then return cerr or "" end
                return summary(text)
            end,
            on_submit   = function(input)
                if file ~= loaded then return end
                local text, bad = compose(input)
                if not text then
                    notify.show(bad or lang.t("tracks_unknown", { token = input }), true, "warn")
                else
                    if submit then submit(input) end
                    state.set("tracks", text)
                end
                done()
            end
        })
    end

    local function layers_text(input, at, remove)
        local parsed, perr = tracks.parse(input)
        if not parsed then return nil, perr end
        local copy = { layers = splice(chain.layers, at, remove, parsed.layers), video = parsed.video or not parsed.preset_video and chain.video or nil }
        return tracks.format(copy)
    end

    local function edit_chain()
        prompt(lang.t("chain"), state.opts.tracks, lang.t("hint_tracks"), tracks.history, function(input)
            local parsed, perr = tracks.parse(input)
            if not parsed then return nil, perr end
            return tracks.format(parsed)
        end, tracks.remember)
    end

    local function edit_layer(i)
        prompt(lang.t("chain_layer"), tracks.layer_text(chain.layers[i]), lang.t("hint_tracks"), tracks.history, function(input)
            return layers_text(input, i, 1)
        end, tracks.remember)
    end

    local function edit_mix(i, field)
        local layer = chain.layers[i]
        if layer.op ~= "mix" then return end
        local is_name = field == "name"
        local current = is_name and (layer.name or "") or (layer.at and tostring(layer.at) or "")
        prompt(lang.t(is_name and "field_name" or "tracks_position"), current, lang.t(is_name and "hint_tracks_name" or "hint_tracks_at"), is_name and tracks.names or nil, function(input)
            local copy  = tracks.parse(state.opts.tracks)
            local mix   = copy.layers[i]
            local value = input:match("^%s*(.-)%s*$")
            if is_name then
                mix.name = value ~= "" and value or nil
            else
                local n = tonumber(value:match("^%d+$") or "")
                if value ~= "" and (not n or n < 1) then return nil end
                mix.at = n
            end
            local text = tracks.format(copy)
            return tracks.parse(text) and text or nil
        end, is_name and tracks.remember_name or nil)
    end

    local function rename(entry)
        local current = entry.kind == "mix" and entry.name or entry.title or ""
        local hint    = lang.t(entry.kind == "mix" and "hint_tracks_name" or "hint_tracks_title")
        prompt(lang.t("rename_title", { name = track_label(entry, entry.n and tracks.list("audio")[entry.n]) }), current, hint, tracks.names, function(input)
            return tracks.rename_text(entry, input)
        end, tracks.remember_name)
    end

    local function rename_row()
        local row = rows[cursor]
        if kind ~= "audio" or not row then return end
        if row.kind == "track" then return rename(row.row.entry) end
        if row.kind ~= "layer" or chain.layers[row.index].op ~= "mix" then return end
        local mix = row.step and added(row.step, row.prev)
        if mix then return rename(mix) end
        edit_mix(row.index, "name")
    end

    local function toggle_row(target)
        local on, terr = tracks.toggle(kind, target.row.entry)
        if on == nil then return notify.show(terr, true, "error") end
        notify.show(lang.t("value_set", { label = lang.t("tracks_" .. kind) .. " " .. track_label(target.row.entry, target.row.track), value = lang.t(on and "value_on" or "value_off") }))
        refresh({ kind = "track", k = target.k })
    end

    local function toggle_track(n)
        for _, row in ipairs(rows) do
            if row.kind == "track" and row.k == n then return toggle_row(row) end
        end
    end

    local function tab_row()
        local row = rows[cursor]
        if row and row.kind == "track" then toggle_row(row) end
    end

    local function edit_row()
        local row = rows[cursor]
        if not row then return end
        if row.kind == "track" then return toggle_row(row) end
        if row.kind == "meta" then
            child = nil
            return meta.edit(row.field)
        end
        if row.kind == "presets" then return pick_preset() end
        if not chain then return edit_chain() end
        if row.kind == "chain" then return edit_chain() end
        if row.kind ~= "layer" then return end
        local op = chain.layers[row.index].op
        if op == "rename" or op == "preset" then return edit_layer(row.index) end
        if op == "move" then return open_move(row.index, nil, true) end
        open_picker(row.index)
    end

    local function add_layer()
        if kind ~= "audio" then return end
        if not chain then return edit_chain() end
        local row   = rows[cursor]
        local at    = (row and row.kind == "layer") and row.index + 1 or #chain.layers + 1
        local items = { "mix", "keep", "drop", "move", lang.t("tracks_type") }
        local title = lang.t("chain_add")
        local before = state.opts.tracks
        child = back
        ui_list.show(title, items, nil, function(op)
            if op == lang.t("tracks_type") then
                return prompt(lang.t("chain_add"), "", lang.t("hint_tracks"), tracks.history, function(input)
                    return layers_text(input, at, 0)
                end, function(input)
                    tracks.remember(input)
                    focus = { kind = "layer", index = at }
                end)
            end
            if op == "move" then return open_move(at, before, false) end
            local layer = { op = op }
            if op == "keep" then layer.list = { { kind = "all" } } end
            if op == "drop" then layer.list = { { kind = "none" } } end
            commit(splice(chain.layers, at, 0, { layer }))
            open_picker(at, before)
        end)
    end

    local function layer_row()
        local row = rows[cursor]
        if kind ~= "audio" or not row or row.kind ~= "layer" then return nil end
        return row.index
    end

    local function delete_layer()
        local i = layer_row()
        if not i then return end
        table.remove(chain.layers, i)
        save()
        refresh()
    end

    local function expand_layer()
        local i = layer_row()
        if not i or not tracks.expand(chain, i) then return end
        save()
        refresh({ kind = "layer", index = i })
    end

    local function move_layer(delta)
        if search.filtering() then return end
        local row = rows[cursor]
        if kind == "audio" and row and row.kind == "track" then
            local n = row.k + delta
            if not rows[cursor + delta] or rows[cursor + delta].kind ~= "track" then return end
            local text, merr = tracks.move_text(row.row.entry, tostring(n))
            if not text then return notify.show(merr, true, "error") end
            state.set("tracks", text)
            return refresh({ kind = "track", k = n })
        end
        local i = layer_row()
        if not i then return end
        local j = i + delta
        if not chain.layers[j] then return end
        chain.layers[i], chain.layers[j] = chain.layers[j], chain.layers[i]
        save()
        refresh({ kind = "layer", index = j })
    end

    local function type_layer()
        local i = layer_row()
        if i then edit_layer(i) end
    end

    local function switch(to)
        if to == kind then return end
        kind   = to
        cursor = 1
        search.close()
        refresh()
    end

    local function save_preset()
        child = nil
        if edit then
            if not state.opts.tracks:find("%S") then return notify.show(lang.t("presets_nothing"), true, "warn") end
            return meta.save({ chain = state.opts.tracks }, drop)
        end
        ui_preset_save.show({
            chain = state.opts.tracks,
            kind  = preset_kind()
        })
    end

    local function leave()
        child = nil
        meta.leave(edit.preset and edit.preset.chain or "", state.opts.tracks, save_preset, drop, cleanup)
    end

    close = function()
        if edit then return leave() end
        cleanup()
    end

    pick_preset = function()
        local row   = rows[cursor]
        local at    = chain and (row and row.kind == "layer" and row.index + 1 or #chain.layers + 1)
        local title = lang.t("chain_presets")
        local list, descs, items, width

        local function load()
            list  = tracks.presets()
            descs = preset_files.descriptions(list, "trk")
            items = {}
            width = 0
            child = back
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
                    ext    = "trk",
                    all    = tracks.all,
                    reload = function() tracks.reload() end,
                    detail = function(p) return p.chain end,
                    edit   = function(p)
                        local name = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new")
                        M.show(nil, tips, { preset = p, title = name })
                    end
                }
            })
        end

        local function detail(i)
            return pad(list[i].chain, width) .. "\\h\\h" .. theme.escape(summary(list[i].label) or "")
        end

        local function add(label)
            if not at then
                state.set("tracks", label)
                focus = { kind = "layer", index = 1 }
                return
            end
            local text = layers_text(label, at, 0)
            if text then
                state.set("tracks", text)
                focus = { kind = "layer", index = at }
            end
        end

        local _, in_use = load()
        local keys      = edit and {} or { { "m", "manage", manage, any = true, stay = true }, { "s", "save_as", save_preset, any = true, stay = true } }
        ui_list.show(title, items, in_use, add, nil, { detail = detail, describe = function(i) return descs[list[i]] end, action = at and "add" or "use", empty = lang.t("presets_none"), keys = keys, reload = load })
    end

    open_picker = function(index, before)
        local restore = before or state.opts.tracks
        local pv      = view.new("tracks")
        local pcursor = 1
        local extra   = {}
        local audio, present, names, layer, is_mix, exclude, set, flags

        local function load()
            rebuild()
            audio          = tracks.list("audio")
            present, names = tracks.run(chain.layers, #audio, index)
            layer          = chain.layers[index]
            is_mix         = layer.op == "mix"
            exclude        = is_mix and tracks.excludes(layer.list)
            set            = {}
            flags          = {}
            present        = present or {}
            names          = type(names) == "table" and names or {}
            extra          = tracks.merge_extra(extra, layer.list, present, names)
            if not layer.list then
                for _, e in ipairs(present) do set[e] = true end
            elseif exclude or tracks.excludes(layer.list) or not names then
                set = names and tracks.resolve(layer.list, present, names) or {}
            else
                local rest = {}
                for _, item in ipairs(layer.list) do
                    if item.kind == "mixes" or item.kind == "sources" then
                        flags[item.kind] = true
                    else
                        rest[#rest + 1] = item
                    end
                end
                set = #rest > 0 and tracks.resolve(rest, present, names) or {}
            end
        end

        local function groups()
            local out  = {}
            local seen = {}
            if exclude then return out end
            for _, e in ipairs(present) do seen[tracks.group_of(e)] = true end
            for _, g in ipairs({ "mixes", "sources" }) do
                if seen[g] or flags[g] or #audio == 0 then out[#out + 1] = g end
            end
            return out
        end

        local function shown(on)
            return on ~= (layer.op == "drop")
        end

        local function group_on(g)
            if flags[g] then return true end
            local any = false
            for _, e in ipairs(present) do
                if tracks.group_of(e) == g then
                    if not set[e] then return false end
                    any = true
                end
            end
            return any
        end

        local function count()
            return #present + #extra + #groups()
        end

        local function close(keep)
            pv:close(function()
                if not keep then state.set("tracks", restore) end
                if keep and before then focus = { kind = "layer", index = index } end
            end)
        end

        local function write()
            layer.list = tracks.list_for(set, present, exclude, layer.op, flags, extra)
            save()
        end

        local function draw_picker()
            local gs    = groups()
            local width = 0
            for _, e in ipairs(present) do width = math.max(width, fmt.text_len(track_label(e, audio[e.n]))) end
            for _, x in ipairs(extra) do width = math.max(width, fmt.text_len(tracks.item_text(x.item))) end
            for _, g in ipairs(gs) do width = math.max(width, fmt.text_len(lang.t("tracks_" .. g))) end
            local body = ui.list(count(), pcursor, function(k)
                local e = present[k]
                local x = not e and extra[k - #present]
                if x then
                    return string.format("%s%s\\h> %s %s%s", ui.number_prefix(11), pad(tracks.item_text(x.item), width), toggle(shown(x.on)), theme.c("dim_text_color"), theme.escape(lang.t("tracks_missing")))
                end
                if not e then
                    local g = gs[k - #present - #extra]
                    return string.format("%s%s\\h> %s %s@%s", ui.number_prefix(11), pad(lang.t("tracks_" .. g), width), toggle(shown(group_on(g))), theme.c("dim_text_color"), g)
                end
                local details = track_details(e, e.kind == "source" and audio[e.n] or nil)
                local on      = set[e] == true or flags[tracks.group_of(e)] == true
                local line    = string.format("%s%s\\h> %s", ui.number_prefix(k), pad(track_label(e, audio[e.n]), width), toggle(shown(on)))
                if details ~= "" then line = string.format("%s %s%s", line, theme.c("dim_text_color"), theme.escape(details)) end
                return line
            end)
            if count() == 0 then body = string.format("\\N%s\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(lang.t("tracks_no_audio")), theme.reset()) end
            local title = tracks.layer_text(layer)
            local sum   = summary(state.opts.tracks)
            if is_mix then sum = lang.t(exclude and "tracks_all_except" or "tracks_include") .. ", " .. sum end
            local head  = ui.title(pv:path(title)) .. ui.dim(sum)
            local hints = { { "Up/Down", "navigate" }, { "Tab/0-9", "toggle" }, { "a", "add" }, { "Enter", "apply" }, { "Esc", "cancel" } }
            if is_mix then
                hints[#hints + 1] = { "m", "mode" }
                hints[#hints + 1] = { "r", "rename" }
                hints[#hints + 1] = { "o", "position" }
            end
            pv:render(head .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
        end

        local function flip(k)
            local e = present[k]
            local x = not e and extra[k - #present]
            if x then
                pcursor = k
                x.on    = not x.on
                write()
                return draw_picker()
            end
            local g = e and tracks.group_of(e) or groups()[k - #present - #extra]
            if not g then return end
            pcursor = k
            if not e then
                local was = group_on(g)
                flags[g]  = not was or nil
                for _, m in ipairs(present) do
                    if tracks.group_of(m) == g then set[m] = nil end
                end
            elseif flags[g] then
                flags[g] = nil
                for _, m in ipairs(present) do
                    if tracks.group_of(m) == g then set[m] = true end
                end
                set[e] = nil
            else
                set[e] = not set[e] or nil
            end
            write()
            draw_picker()
        end

        local function move(delta)
            if count() == 0 then return end
            pcursor = ui.wrap(pcursor, delta, count())
            draw_picker()
        end

        local function compose(input)
            local items, ierr = tracks.parse_items(input)
            if not items then return nil, ierr end
            local s, f, x           = tracks.pick_items(items, present, names, set, flags, extra, exclude)
            local copy              = tracks.parse(state.opts.tracks)
            copy.layers[index].list = tracks.list_for(s, present, exclude, layer.op, f, x)
            local text              = tracks.format(copy)
            local ok, berr          = tracks.build(text, #audio, #tracks.list("video"))
            if not ok then return nil, berr end
            return text, nil, x
        end

        local function add_items()
            prompt(lang.t("add"), "", lang.t("hint_tracks_items"), nil, compose, function(input)
                local _, _, x = compose(input)
                if #x > #extra then pcursor = #present + #x end
                extra = x
            end)
        end

        pv:on_open(function()
            load()
            child   = back
            pcursor = math.min(pcursor, math.max(count(), 1))

            pv:bind("UP", "trp-up", function() move(-1) end, {repeatable = true})
            pv:bind("DOWN", "trp-down", function() move(1) end, {repeatable = true})
            pv:bind("k", "trp-k", function() move(-1) end, {repeatable = true})
            pv:bind("j", "trp-j", function() move(1) end, {repeatable = true})
            pv:bind("TAB", "trp-tab", function() flip(pcursor) end)
            pv:bind("ENTER", "trp-enter", function() close(true) end)
            pv:bind("a", "trp-a", add_items)
            pv:bind("r", "trp-r", function()
                if not is_mix then return end
                local _, _, steps = tracks.run(chain.layers, #audio, index + 1)
                local mix         = steps and steps[index] and added(steps[index], steps[index - 1])
                if mix then return rename(mix) end
                edit_mix(index, "name")
            end)
            pv:bind("o", "trp-o", function()
                if is_mix then edit_mix(index, "position") end
            end)
            pv:bind("m", "trp-m", function()
                if not is_mix then return end
                for _, e in ipairs(present) do
                    if flags[tracks.group_of(e)] then set[e] = true end
                end
                flags   = {}
                exclude = not exclude
                pcursor = math.min(pcursor, math.max(#present, 1))
                write()
                draw_picker()
            end)
            for n = 1, 10 do
                pv:bind(ui.number_key(n), "trp-" .. n, function()
                    if present[n] then flip(n) end
                end)
            end
            pv:bind("ESC", "trp-esc", function() close(false) end)
            draw_picker()
        end)
        view.push(pv)
    end

    open_move = function(index, before, exists)
        local restore = before or state.opts.tracks
        local mv      = view.new("tracks")
        local mcursor = 1
        local picked  = nil
        local audio, input, names

        local function output()
            if not exists then return input end
            local _, _, steps = tracks.run(chain.layers, #audio, index + 1)
            return steps and steps[index] or input
        end

        local function load()
            rebuild()
            audio        = tracks.list("audio")
            input, names = tracks.run(chain.layers, #audio, index)
            input        = input or {}
            if picked then mcursor = tracks.position(output(), picked) or 1 end
            picked = nil
        end

        local function close(keep)
            mv:close(function()
                if not keep then state.set("tracks", restore) end
                if keep and exists then focus = { kind = "layer", index = index } end
            end)
        end

        local function draw_move()
            local out   = output()
            local width = 0
            for _, e in ipairs(out) do width = math.max(width, fmt.text_len(track_label(e, audio[e.n]))) end
            local body = ui.list(#out, mcursor, function(k)
                local e    = out[k]
                local from = tracks.position(input, e)
                local line = string.format("%s%s", ui.number_prefix(k), pad(track_label(e, audio[e.n]), width))
                if from and from ~= k then line = string.format("%s\\h\\h%s%s", line, theme.c("dim_text_color"), theme.escape(lang.t("tracks_from", { n = from }))) end
                return line
            end)
            if #out == 0 then body = string.format("\\N%s\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(lang.t("tracks_no_audio")), theme.reset()) end
            local title = exists and tracks.layer_text(chain.layers[index]) or "move"
            local hints = { { "Up/Down", "navigate" }, { "Shift+Up/Down", "move" }, { "o", "position" }, { "Enter", "apply" }, { "Esc", "cancel" } }
            mv:render(ui.title(mv:path(title)) .. ui.dim(summary(state.opts.tracks)) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
        end

        local function build(entry, text)
            local n, verr = tracks.at_value(text)
            if n == nil then return nil, verr end
            local copy   = tracks.parse(state.opts.tracks)
            local layer  = exists and copy.layers[index] or { op = "move", pairs = {} }
            local layers = splice(copy.layers, index, exists and 1 or 0, { layer })
            tracks.place(layers, index, input, names, entry, n or nil)
            local has = #layer.pairs > 0
            if not has then table.remove(layers, index) end
            tracks.rebase(tracks.parse(state.opts.tracks).layers, layers, has and index or index - 1, (has and 1 or 0) - (exists and 1 or 0))
            return tracks.format({ layers = layers, video = copy.video }), nil, has
        end

        local function position()
            local entry = output()[mcursor]
            if not entry then return end
            local layer   = exists and chain.layers[index]
            local k       = tracks.pair_index(layer, input, names, entry)
            local current = k and tostring(layer.pairs[k].at) or ""
            local after   = exists
            prompt(lang.t("tracks_move", { name = track_label(entry, audio[entry.n]) }), current, lang.t("hint_tracks_move"), nil, function(text)
                return build(entry, text)
            end, function(text)
                local _, _, has = build(entry, text)
                after           = has
            end, function()
                exists = after
                picked = entry
            end)
        end

        local function step(delta)
            local count = #output()
            if count == 0 then return end
            mcursor = ui.wrap(mcursor, delta, count)
            draw_move()
        end

        local function shift(delta)
            local out   = output()
            local entry = out[mcursor]
            local n     = mcursor + delta
            if not entry or not out[n] then return end
            local text, _, has = build(entry, tostring(n))
            if not text then return end
            state.set("tracks", text)
            exists = has
            picked = entry
            load()
            draw_move()
        end

        mv:on_open(function()
            load()
            child = back

            mv:bind("UP", "trm-up", function() step(-1) end, {repeatable = true})
            mv:bind("DOWN", "trm-down", function() step(1) end, {repeatable = true})
            mv:bind("k", "trm-k", function() step(-1) end, {repeatable = true})
            mv:bind("j", "trm-j", function() step(1) end, {repeatable = true})
            mv:bind("shift+UP", "trm-move-up", function() shift(-1) end, {repeatable = true})
            mv:bind("shift+DOWN", "trm-move-down", function() shift(1) end, {repeatable = true})
            mv:bind("K", "trm-K", function() shift(-1) end, {repeatable = true})
            mv:bind("J", "trm-J", function() shift(1) end, {repeatable = true})
            mv:bind("o", "trm-o", position)
            mv:bind("ENTER", "trm-enter", function() close(true) end)
            mv:bind("ESC", "trm-esc", function() close(false) end)
            draw_move()
        end)
        view.push(mv)
    end

    local function bind()
        local function move(delta)
            cursor = ui.step(navigable(), cursor, delta)
            draw()
        end

        v:bind("UP", "tr-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "tr-down", function() move(1) end, {repeatable = true})
        v:bind("k", "tr-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "tr-j", function() move(1) end, {repeatable = true})
        v:bind("shift+UP", "tr-move-up", function() move_layer(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "tr-move-down", function() move_layer(1) end, {repeatable = true})
        v:bind("K", "tr-K", function() move_layer(-1) end, {repeatable = true})
        v:bind("J", "tr-J", function() move_layer(1) end, {repeatable = true})
        v:bind("TAB", "tr-tab", tab_row)
        v:bind("ENTER", "tr-enter", edit_row)
        v:bind("a", "tr-a", function()
            if kind == "video" then return switch("audio") end
            add_layer()
        end)
        v:bind("v", "tr-v", function() switch("video") end)
        v:bind("e", "tr-e", type_layer)
        v:bind("r", "tr-r", rename_row)
        v:bind("o", "tr-o", function()
            local row = rows[cursor]
            if kind == "audio" and row and row.kind == "track" then
                local entry = row.row.entry
                return prompt(lang.t("tracks_move", { name = track_label(entry, row.row.track) }), "", lang.t("hint_tracks_move"), nil, function(input)
                    return tracks.move_text(entry, input)
                end, nil, function()
                    for k, r in ipairs(tracks.rows("audio") or {}) do
                        if tracks.same_entry(r.entry, entry) then focus = { kind = "track", k = k } end
                    end
                end)
            end
            local i = layer_row()
            if i then edit_mix(i, "position") end
        end)
        v:bind("p", "tr-p", pick_preset)
        v:bind("s", "tr-s", save_preset)
        v:bind("d", "tr-d", delete_layer)
        v:bind("x", "tr-x", expand_layer)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "tr-" .. n, function() toggle_track(n) end)
        end
        v:bind("/", "tr-search", search.start)
        v:bind("ESC", "tr-esc", function()
            if search.filtering() then return search.clear() end
            close()
        end)
    end

    search = list_search.new({
        prefix = "tr",
        labels = row_texts,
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
        child = nil
        bind()
        refresh(focus)
        focus = nil
    end)

    ui.on_file(edit and "tracks_preset" or "tracks", function()
        loaded = loaded + 1
        focus  = nil
        if v.active then return refresh() end
        if child then child() end
    end)

    if edit then state.override("tracks", edit.draft and edit.draft.chain or edit.preset and edit.preset.chain or "") end
    view.push(v)
end

function M.recover(data)
    local p = data.preset and ui_preset_save.find(preset_kind(), data.preset.file, data.preset.name)
    M.show(nil, nil, { preset = p, draft = data, title = p and lang.t("presets_edit", { name = p.id }) or lang.t("presets_new") })
end

return M
