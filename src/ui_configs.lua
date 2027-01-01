local mp           = require 'mp'
local platform     = require 'src.platform'
local paths        = require 'src.paths'
local conf         = require 'src.conf'
local file_lines   = require 'src.file_lines'
local options      = require 'src.options'
local capable      = require 'src.capable'
local list_search  = require 'src.list_search'
local state        = require 'src.state'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local dev          = require 'src.dev'
local notify       = require 'src.notify'
local ui           = require 'src.ui'
local ui_input     = require 'src.ui_input'
local ui_confirm   = require 'src.ui_confirm'
local ui_choice    = require 'src.ui_choice'
local ui_translate = require 'src.ui_translate'
local view         = require 'src.view'
local share        = require 'src.share'
local updater      = require 'src.updater'

local M = {}

local function trim(s)
    return (s:match("^%s*(.-)%s*$"))
end

local function options_of(name)
    local vals = conf.file_options(name)
    local out  = {}
    for _, key in ipairs(conf.keys()) do
        if vals[key] then out[#out + 1] = string.format("%s %s", key, vals[key] == "" and "\"\"" or vals[key]) end
    end
    return out
end

local SET_LINES = 10

local function sets_of(row)
    if not row.exists then return {} end
    local vals = conf.file_options(row.name)
    local out  = {}
    for _, key in ipairs(conf.keys()) do
        local val = vals[key]
        if val then
            local note    = key == "video_encoder" and capable.note(val) or ""
            local value   = options.value_text(key, val)
            out[#out + 1] = { name = options.name(key), value = note == "" and value or string.format("%s %s%s", value, theme.c("warning_color"), theme.escape(note)) }
        end
    end
    if #out == 0 then return { { name = lang.t("configs_sets_none") } } end
    if #out > SET_LINES then
        local more = #out - SET_LINES + 1
        for i = #out, SET_LINES, -1 do out[i] = nil end
        out[SET_LINES] = { name = lang.t("more_count", { count = more }) }
    end
    return out
end

local function sets_text(lines)
    if not state.opts.tips or #lines == 0 then return "" end
    local text = ui.gap()
    for _, line in ipairs(lines) do
        text = text .. string.format("\\N%s%s%s", theme.f(true), theme.c("dim_text_color"), theme.escape(line.name))
        if line.value then text = text .. " " .. line.value end
        text = text .. theme.reset()
    end
    return text
end

local function read_rows(configs)
    local out = {}
    for _, c in ipairs(configs) do out[#out + 1] = { name = c.name, enabled = c.enabled, exists = c.exists, pinned = c.name == "user" } end
    return out
end

function M.show(configs, on_apply, on_close, on_edit, on_reset, on_menus, on_update, on_packs, on_language, on_version, on_devices, stats)
    local rows    = read_rows(configs)
    local changed = false
    local links   = {}
    if on_language then links[#links + 1] = { label = "menu_language", open = on_language, value = lang.display } end
    if on_menus then links[#links + 1] = { label = "configs_menus", open = on_menus } end
    if on_packs then links[#links + 1] = { label = "configs_packs", open = on_packs } end
    if on_devices then links[#links + 1] = { label = "devices_title", open = on_devices } end
    if on_version then links[#links + 1] = { label = "menu_version", open = on_version, value = function() return state.opts.version end } end
    if on_update then links[#links + 1] = { label = "configs_update", open = on_update, value = function() return updater.available or "" end } end
    if stats then links[#links + 1] = { label = "menu_stats", open = stats.toggle, on = stats.visible } end
    links[#links + 1] = { label = "configs_translate", open = ui_translate.toggle, on = function() return ui_translate.enabled end }
    links[#links + 1] = { label = "dev_mode", open = dev.toggle, on = function() return dev.enabled end }

    local function taken(name, except)
        local low = name:lower()
        for _, row in ipairs(rows) do
            if row.name:lower() == low and row ~= except then return true end
        end
        return false
    end

    local function name_error(name, except, files)
        local err = conf.config_name_error(name)
        if err then return lang.t(err, { name = name }) end
        if taken(name, except) or files and #share.taken(name) > 0 then return lang.t("name_taken", { name = name }) end
        return nil
    end

    local function ask_name(title, current, except, on_name, files, hint)
        ui_input.show({
            title     = title,
            current   = current,
            hint      = hint or lang.t("configs_hint_name"),
            preview   = function(input) return trim(input) ~= "" and name_error(trim(input), except, files) or "" end,
            on_submit = function(input)
                local name = trim(input):gsub("%.conf$", "")
                local err  = name_error(name, except, files)
                if name == "" or err then
                    if err then notify.show(err, true, "warn") end
                    return ask_name(title, current, except, on_name, files, hint)
                end
                on_name(name)
            end
        })
    end

    local v      = view.new("configs")
    local cursor = 1
    local reread = false
    local search

    local function list()
        return rows
    end

    local function close()
        v:close(function()
            if not changed then
                if on_close then on_close() end
                return
            end
            if on_apply then on_apply(list()) end
        end)
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.name end
        for _, link in ipairs(links) do out[#out + 1] = lang.t(link.label) end
        return out
    end

    local function visible()
        local all = labels()
        return ui.visible(#all, function(i) return search.keep(all[i]) end)
    end

    local function link_at(i)
        return i > #rows and links[i - #rows] or nil
    end

    local function apply_now()
        if not on_reset then return end
        on_reset(list())
        changed = false
    end

    local sets = {}

    local function set_lines(row)
        if not sets[row] then sets[row] = sets_of(row) end
        return sets[row]
    end

    local function draw()
        local vis = visible()
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local all = {}
        for i, row in ipairs(rows) do all[i] = set_lines(row) end
        local shown = {}
        for _, i in ipairs(vis) do
            if link_at(i) and #shown > 0 and not link_at(shown[#shown]) then shown[#shown + 1] = 0 end
            shown[#shown + 1] = i
        end
        local body = ui.list(#shown, ui.position(shown, cursor), function(k)
            if shown[k] == 0 then return "" end
            local link = link_at(shown[k])
            if link and link.on then return string.format("%s %s%s", theme.escape(lang.t(link.label)), theme.c(link.on() and "on_color" or "off_color"), link.on() and state.opts.on_text or state.opts.off_text) end
            if link and link.value and link.value() ~= "" then return string.format("%s %s%s", theme.escape(lang.t(link.label)), theme.c("value_color"), theme.escape(link.value())) end
            if link then return theme.escape(lang.t(link.label)) end
            local row     = rows[shown[k]]
            local val     = row.pinned and string.format("%s%s", theme.c("dim_text_color"), theme.escape(lang.t("configs_always")))
                or row.enabled and string.format("%s%s", theme.c("on_color"), state.opts.on_text)
                or string.format("%s%s", theme.c("off_color"), state.opts.off_text)
            local missing = row.exists and "" or string.format(" %s%s", theme.c("warning_color"), theme.escape(lang.t("configs_missing")))
            return string.format("%s %s%s", theme.escape(row.name), val, missing)
        end, ui.tip_lines(all))
        if #vis == 0 then
            body = search.empty()
        elseif rows[cursor] then
            body = body .. sets_text(all[cursor])
        end

        local hints = {}
        if link_at(cursor) then
            hints[#hints + 1] = link_at(cursor).on and { "Tab/Enter", "toggle" } or { "Enter", "open" }
        else
            for _, hint in ipairs({ { "Tab", "toggle" }, { "Enter", "edit" }, { "Shift+Up/Down", "move" }, { "r", "rename" }, { "d", "delete" }, { "e", "export" } }) do hints[#hints + 1] = hint end
        end
        hints[#hints + 1] = { "n", "new" }
        hints[#hints + 1] = { "i", "import" }
        hints[#hints + 1] = { "R", "reset" }
        if on_language then hints[#hints + 1] = { "l", "language" } end
        if on_menus then hints[#hints + 1] = { "m", "menus" } end
        if on_packs then hints[#hints + 1] = { "p", "packs" } end
        if on_devices then hints[#hints + 1] = { "D", "devices" } end
        if on_version then hints[#hints + 1] = { "v", "version" } end
        if on_update then hints[#hints + 1] = { "u", "update" } end
        if stats then hints[#hints + 1] = { "s", "stats" } end
        hints[#hints + 1] = { "t", "translate" }
        hints[#hints + 1] = { "/", "search" }
        hints = search.hints(hints)
        v:render(search.title(v:path(lang.t("menu_config_manager"))) .. "\\N" .. body .. "\\N" .. ui.tip(lang.t("configs_dir", { dir = paths.display_path(platform.get_conf_dir()) })) .. "\\N" .. ui.tooltip(hints))
    end

    local function move_cursor(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    local function pinned_warn(row)
        if not row.pinned then return false end
        notify.show(lang.t("configs_pinned", { name = row.name }), true, "warn")
        return true
    end

    local function move_row(delta)
        local target = cursor + delta
        if search.filtering() or cursor > #rows or target < 1 or target > #rows then return end
        rows[cursor], rows[target] = rows[target], rows[cursor]
        cursor  = target
        changed = true
        draw()
    end

    local function open_link()
        local link = link_at(cursor)
        link.open()
        if link.on then draw() end
    end

    local function toggle()
        if link_at(cursor) then return open_link() end
        local row = rows[cursor]
        if not row or #visible() == 0 or pinned_warn(row) then return end
        row.enabled = not row.enabled
        changed     = true
        draw()
    end

    local function edit()
        if link_at(cursor) then return open_link() end
        local row = rows[cursor]
        if not row or #visible() == 0 or not on_edit then return end
        local applied = changed and list() or nil
        changed       = false
        reread        = true
        on_edit(applied, row)
    end

    local function create()
        ask_name(lang.t("configs_new"), nil, nil, function(name)
            if not conf.create_config(name) then
                return notify.show(lang.t("configs_write_failed", { name = name }), true, "error")
            end
            local at = math.min(cursor, #rows) + 1
            table.insert(rows, at, { name = name, enabled = true, exists = true })
            changed = true
            cursor  = at
            notify.show(lang.t("configs_created", { name = name }))
        end)
    end

    local function rename()
        local row = rows[cursor]
        if not row or #visible() == 0 or pinned_warn(row) then return end
        ask_name(lang.t("rename_title", { name = row.name }), row.name, row, function(name)
            if row.exists and not conf.rename_config(row.name, name) then
                return notify.show(lang.t("configs_write_failed", { name = row.name }), true, "error")
            end
            notify.show(lang.t("configs_renamed", { from = row.name, to = name }))
            row.name = name
            changed  = true
        end)
    end

    local function delete()
        local row = rows[cursor]
        if not row or #visible() == 0 or pinned_warn(row) then return end
        local lines = row.exists and options_of(row.name) or {}
        if row.exists and #lines == 0 then lines[1] = lang.t("configs_sets_none") end
        ui_confirm.show(lang.t("delete_confirm", { name = row.name }), paths.display_path(conf.config_path(row.name)), function()
            if row.exists and not conf.delete_config(row.name) then
                return notify.show(lang.t("configs_write_failed", { name = row.name }), true, "error")
            end
            table.remove(rows, cursor)
            changed = true
            cursor  = math.min(cursor, #rows)
            notify.show(lang.t("configs_deleted", { name = row.name }))
        end, nil, lines)
    end

    local function export()
        local row = rows[cursor]
        if link_at(cursor) or not row or #visible() == 0 then return notify.show(lang.t("configs_export_none"), true) end
        if not row.exists then return notify.show(lang.t("configs_export_missing", { name = row.name }), true, "warn") end
        local code = share.encode(row.name)
        if mp.set_property("clipboard/text", code) then return notify.show(lang.t("configs_exported", { name = row.name }), true) end
        mp.msg.info(code)
        notify.show(lang.t("configs_export_failed"), true, "warn")
    end

    local function row_named(name)
        local low = name:lower()
        for i, row in ipairs(rows) do
            if row.name:lower() == low then return i end
        end
        return nil
    end

    local function import_as(data, name)
        local plan = share.plan(data, name)
        if not share.write(plan) then
            return notify.show(lang.t("configs_write_failed", { name = name }), true, "error")
        end
        share.reload()
        local at = row_named(name)
        if at then
            rows[at].exists = true
        else
            at = math.min(cursor, #rows) + 1
            table.insert(rows, at, { name = name, enabled = true, exists = true })
        end
        cursor  = at
        changed = true
        sets    = {}
        notify.show(lang.t("configs_imported", { name = name }))
        if #plan.packs == 0 then return end
        notify.show(lang.t("packs_installing"), true)
        share.install(plan, function(failed)
            share.reload()
            local names = {}
            for _, pack in ipairs(plan.packs) do names[#names + 1] = pack.name end
            if #failed > 0 then
                notify.show(lang.t("packs_failed", { name = table.concat(failed, ", ") }), true, "error")
            else
                notify.show(lang.t("packs_installed", { name = table.concat(names, ", ") }), true)
            end
            draw()
        end)
    end

    local function confirm_import(data, name)
        local plan  = share.plan(data, name)
        local files = share.taken(name)
        local clash = #files > 0 or row_named(name) ~= nil
        local lines = {}
        local function section(title, items)
            if #items == 0 then return end
            lines[#lines + 1] = title
            for _, item in ipairs(items) do lines[#lines + 1] = "  " .. item end
        end
        local set  = {}
        local need = {}
        for _, item in ipairs(plan.values) do set[#set + 1] = string.format("%s %s", item.key, item.val == "" and "\"\"" or item.val) end
        for _, pack in ipairs(plan.packs) do need[#need + 1] = string.format("%s (%s)", pack.name, pack.url) end
        section(lang.t("configs_import_sets"), set)
        section(lang.t("configs_import_presets"), share.preset_items(plan))
        section(lang.t("configs_import_packs"), need)
        section(lang.t("configs_import_dropped"), plan.dropped)
        section(lang.t("configs_import_replaces"), files)
        local body    = plan.newer and lang.t("configs_import_newer", { version = data.v }) or ""
        local choices = clash and { { label = lang.t("choice_overwrite") }, { label = lang.t("choice_rename") }, { label = lang.t("choice_cancel") } }
            or { { label = lang.t("choice_import") }, { label = lang.t("choice_cancel") } }
        local title = clash and lang.t("name_taken", { name = name }) or lang.t("configs_import_title", { name = name })
        ui_choice.show(title, body, choices, #choices, function(idx)
            if idx == 1 then
                local at = row_named(name)
                return import_as(data, at and rows[at].name or name)
            end
            if clash and idx == 2 then
                ask_name(lang.t("rename_title", { name = name }), name, nil, function(new) import_as(data, new) end, true)
            end
        end, lines)
    end

    local function import()
        ui_input.show({
            title     = lang.t("configs_import"),
            hint      = lang.t("configs_hint_code"),
            on_submit = function(input)
                local data = share.decode(input)
                if not data then return notify.show(lang.t("configs_bad_code"), true, "warn") end
                if conf.config_name_error(data.name) then
                    return ask_name(lang.t("configs_import"), nil, nil, function(name) confirm_import(data, name) end, true, lang.t("configs_import_rename", { name = data.name }))
                end
                confirm_import(data, data.name)
            end
        })
    end

    local function reset_to(keep_list)
        if not file_lines.write(conf.main_path(), {}) then
            return notify.show(lang.t("configs_write_failed", { name = "user" }), true, "error")
        end
        if not keep_list then
            for i = #rows, 1, -1 do
                if rows[i].exists and not rows[i].pinned then os.remove(conf.config_path(rows[i].name)) end
                if not rows[i].pinned then table.remove(rows, i) end
            end
        end
        changed = true
        cursor  = 1
        apply_now()
        notify.show(lang.t("configs_reset_done"), true)
    end

    local function reset()
        local has_own = false
        for _, line in ipairs(file_lines.read(conf.main_path()) or {}) do
            if not file_lines.blank(line) and not line:match("^configs=") then has_own = true end
        end
        local choices = {}
        local actions = {}
        if has_own then
            choices[#choices + 1] = { label = lang.t("presets_reset_user", { file = "user.conf" }) }
            actions[#choices]     = function() reset_to(true) end
        end
        if #rows > 1 then
            choices[#choices + 1] = { label = lang.t("configs_reset_all") }
            actions[#choices]     = function() reset_to(false) end
        end
        if #choices == 0 then return notify.show(lang.t("reset_none"), true) end
        choices[#choices + 1] = { label = lang.t("choice_cancel") }
        local lines = {}
        local set   = options_of("user")
        if #set > 0 then lines[1] = "user.conf:" end
        for _, line in ipairs(set) do lines[#lines + 1] = "  " .. line end
        if #rows > 1 then lines[#lines + 1] = lang.t("configs_reset_list") end
        for _, row in ipairs(rows) do
            if not row.pinned then lines[#lines + 1] = "  " .. row.name .. ".conf" end
        end
        ui_choice.show(lang.t("presets_reset"), "", choices, #choices, function(idx)
            if actions[idx] then actions[idx]() end
        end, lines)
    end

    search = list_search.new({
        prefix = "cfg",
        labels = labels,
        redraw = draw,
        move   = move_cursor,
        pick   = function(i)
            cursor = i
            toggle()
        end
    })
    v:on_hide(search.close)

    v:on_open(function()
        if reread then
            rows   = read_rows(conf.configs)
            reread = false
        end
        sets = {}

        v:bind("UP", "cfg-up", function() move_cursor(-1) end, {repeatable = true})
        v:bind("DOWN", "cfg-down", function() move_cursor(1) end, {repeatable = true})
        v:bind("j", "cfg-j", function() move_cursor(1) end, {repeatable = true})
        v:bind("k", "cfg-k", function() move_cursor(-1) end, {repeatable = true})
        v:bind("shift+UP", "cfg-move-up", function() move_row(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "cfg-move-down", function() move_row(1) end, {repeatable = true})
        v:bind("K", "cfg-K", function() move_row(-1) end, {repeatable = true})
        v:bind("J", "cfg-J", function() move_row(1) end, {repeatable = true})
        v:bind("TAB", "cfg-tab", toggle)
        v:bind("ENTER", "cfg-enter", edit)
        v:bind("n", "cfg-new", create)
        v:bind("e", "cfg-export", export)
        v:bind("i", "cfg-import", import)
        v:bind("r", "cfg-rename", rename)
        v:bind("d", "cfg-delete", delete)
        v:bind("R", "cfg-reset", reset)
        if on_version then v:bind("v", "cfg-version", on_version) end
        if on_update then v:bind("u", "cfg-update", on_update) end
        if on_language then v:bind("l", "cfg-language", on_language) end
        if on_menus then v:bind("m", "cfg-menus", on_menus) end
        if on_packs then v:bind("p", "cfg-packs", on_packs) end
        if on_devices then v:bind("D", "cfg-devices", on_devices) end
        if stats then
            v:bind("s", "cfg-stats", function()
                stats.toggle()
                draw()
            end)
        end
        v:bind("t", "cfg-translate", function()
            ui_translate.toggle()
            draw()
        end)
        v:bind("/", "cfg-search", search.start)
        v:bind("ESC", "cfg-esc", function()
            if search.filtering() then return search.clear() end
            close()
        end)
        draw()
    end)
    view.push(v)
end

return M
