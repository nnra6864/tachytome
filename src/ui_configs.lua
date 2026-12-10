local mp          = require 'mp'
local platform    = require 'src.platform'
local paths       = require 'src.paths'
local conf        = require 'src.conf'
local file_lines  = require 'src.file_lines'
local options     = require 'src.options'
local list_search = require 'src.list_search'
local state       = require 'src.state'
local theme       = require 'src.theme'
local lang        = require 'src.lang'
local notify      = require 'src.notify'
local ui          = require 'src.ui'
local ui_input    = require 'src.ui_input'
local ui_confirm  = require 'src.ui_confirm'
local ui_choice   = require 'src.ui_choice'
local view        = require 'src.view'

local M = {}

local UNDO_TIME = 5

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
        if val then out[#out + 1] = { name = options.name(key), value = options.value_text(key, val) } end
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

local function copy_rows(rows)
    local out = {}
    for i, row in ipairs(rows) do out[i] = { name = row.name, enabled = row.enabled, exists = row.exists, pinned = row.pinned } end
    return out
end

local function read_rows(configs)
    local out = {}
    for _, c in ipairs(configs) do out[#out + 1] = { name = c.name, enabled = c.enabled, exists = c.exists, pinned = c.name == "user" } end
    return out
end

function M.show(configs, on_apply, on_close, on_edit, on_reset, on_menus, on_update, on_packs)
    local rows    = read_rows(configs)
    local changed = false
    local undo    = nil
    local timer   = nil
    local refresh = nil

    local function forget_undo()
        if timer then timer:kill() end
        timer = nil
        undo  = nil
    end

    local function taken(name, except)
        local low = name:lower()
        for _, row in ipairs(rows) do
            if row.name:lower() == low and row ~= except then return true end
        end
        return false
    end

    local function name_error(name, except)
        local err = conf.config_name_error(name)
        if err then return lang.t(err, { name = name }) end
        if taken(name, except) then return lang.t("name_taken", { name = name }) end
        return nil
    end

    local function ask_name(title, current, except, on_name)
        ui_input.show({
            title     = title,
            current   = current,
            hint      = lang.t("configs_hint_name"),
            preview   = function(input) return trim(input) ~= "" and name_error(trim(input), except) or "" end,
            on_submit = function(input)
                local name = trim(input):gsub("%.conf$", "")
                local err  = name_error(name, except)
                if name == "" or err then
                    if err then notify.show(err, true, "warn") end
                    return ask_name(title, current, except, on_name)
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
            forget_undo()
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
        return out
    end

    local function visible()
        return ui.visible(#rows, function(i) return search.keep(rows[i].name) end)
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
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row     = rows[vis[k]]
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

        local hints = { { "Up/Down", "navigate" }, { "Tab", "toggle" }, { "Enter", "edit" }, { "Shift+Up/Down", "move" }, { "n", "new" }, { "r", "rename" }, { "d", "delete" }, { "R", "reset" } }
        if on_menus then hints[#hints + 1] = { "m", "menus" } end
        if on_packs then hints[#hints + 1] = { "p", "packs" } end
        if undo then
            hints[#hints + 1] = { "u", "undo" }
        elseif on_update then
            hints[#hints + 1] = { "u", "update" }
        end
        hints[#hints + 1] = { "/", "search" }
        hints[#hints + 1] = { "Esc", "close" }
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
        if search.filtering() or target < 1 or target > #rows then return end
        rows[cursor], rows[target] = rows[target], rows[cursor]
        cursor  = target
        changed = true
        draw()
    end

    local function toggle()
        local row = rows[cursor]
        if not row or #visible() == 0 or pinned_warn(row) then return end
        row.enabled = not row.enabled
        changed     = true
        draw()
    end

    local function edit()
        local row = rows[cursor]
        if not row or #visible() == 0 or not on_edit then return end
        local applied = changed and list() or nil
        changed       = false
        reread        = true
        forget_undo()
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

    local function reset_to(keep_list)
        local files = {}
        local main  = conf.main_path()
        local lines = file_lines.read(main) or {}
        files[1] = { path = main, before = lines }
        if not file_lines.write(main, {}) then
            return notify.show(lang.t("configs_write_failed", { name = "user" }), true, "error")
        end
        local before_rows = copy_rows(rows)
        if not keep_list then
            for i = #rows, 1, -1 do
                local path = conf.config_path(rows[i].name)
                if rows[i].exists and not rows[i].pinned then
                    files[#files + 1] = { path = path, before = file_lines.read(path) or {} }
                    os.remove(path)
                end
                if not rows[i].pinned then table.remove(rows, i) end
            end
        end
        forget_undo()
        undo    = { files = files, rows = before_rows, changed = changed }
        timer   = mp.add_timeout(UNDO_TIME, function()
            timer = nil
            undo  = nil
            if refresh then refresh() end
        end)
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
        for i, choice in ipairs(choices) do choice.key = tostring(i) end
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

    local function undo_reset()
        if not undo then return end
        local entry = undo
        forget_undo()
        for _, f in ipairs(entry.files) do
            if not file_lines.write(f.path, f.before) then
                notify.show(lang.t("configs_write_failed", { name = f.path }), true, "error")
                return draw()
            end
        end
        rows    = entry.rows
        changed = entry.changed
        apply_now()
        notify.show(lang.t("presets_reset_undone"), true)
        draw()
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
    v:on_hide(function()
        refresh = nil
        search.close()
    end)

    v:on_open(function()
        if reread then
            rows   = read_rows(conf.configs)
            reread = false
        end
        sets    = {}
        refresh = draw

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
        v:bind("r", "cfg-rename", rename)
        v:bind("d", "cfg-delete", delete)
        v:bind("R", "cfg-reset", reset)
        v:bind("u", "cfg-undo", function()
            if undo then return undo_reset() end
            if on_update then on_update() end
        end)
        if on_menus then v:bind("m", "cfg-menus", on_menus) end
        if on_packs then v:bind("p", "cfg-packs", on_packs) end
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
