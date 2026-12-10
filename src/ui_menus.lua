local mp           = require 'mp'
local utils        = require 'mp.utils'
local menus        = require 'src.menus'
local menu_doc     = require 'src.menu_doc'
local file_lines   = require 'src.file_lines'
local platform     = require 'src.platform'
local conf         = require 'src.conf'
local state        = require 'src.state'
local notify       = require 'src.notify'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local ui_list      = require 'src.ui_list'
local ui_input     = require 'src.ui_input'
local ui_confirm   = require 'src.ui_confirm'
local ui_choice    = require 'src.ui_choice'
local ui_menu_edit = require 'src.ui_menu_edit'

local M = {}

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function file_of(name)
    return name .. "." .. menus.ext
end

local function read(name)
    return menu_doc.parse(file_lines.read(menus.path(name)) or {})
end

local function detail(name)
    local doc   = read(name)
    local parts = {}
    local base  = menu_doc.base(doc)
    if menus.is_builtin(name) then parts[#parts + 1] = lang.t("menus_comes_with") end
    if base then parts[#parts + 1] = lang.t("menus_base", { base = base }) end
    local names = menu_doc.block_names(doc)
    if #names > 0 then parts[#parts + 1] = table.concat(names, ", ") end
    return theme.escape(table.concat(parts, " · "))
end

local function copy_lines(name)
    local lines = file_lines.read(menus.path(name)) or {}
    if not menus.is_builtin(name) then return lines end
    local first = 1
    while lines[first] and (file_lines.comment(lines[first]) or file_lines.blank(lines[first])) do first = first + 1 end
    local out = {}
    for i = first, #lines do out[#out + 1] = lines[i] end
    return out
end

local function uses(name)
    local out = {}
    for _, other in ipairs(menus.own()) do
        if other ~= name and menu_doc.base(read(other)) == name then
            out[#out + 1] = { file = file_of(other), path = menus.path(other), from = "^base%s+" .. name:gsub("%p", "%%%0") .. "%s*$", to = "base " }
        end
    end
    local dir = platform.get_conf_dir()
    for _, file in ipairs(utils.readdir(dir, "files") or {}) do
        if file:match("%.conf$") then
            local path = utils.join_path(dir, file)
            for _, line in ipairs(file_lines.read(path) or {}) do
                if trim(line:match("^selected_menu=(.*)$") or "") == name then
                    out[#out + 1] = { file = file, path = path, from = "^selected_menu=.*$", to = "selected_menu=" }
                    break
                end
            end
        end
    end
    return out
end

local function update_uses(list, to)
    local failed = nil
    for _, use in ipairs(list) do
        local lines, eol = file_lines.read(use.path)
        for i, line in ipairs(lines or {}) do
            if line:find(use.from) then lines[i] = use.to .. to end
        end
        if not lines or not file_lines.write(use.path, lines, eol) then failed = use.file end
    end
    return failed
end

function M.show(opts)
    local function changed()
        menus.load()
        if opts.on_change then opts.on_change() end
    end

    local function edit(name)
        ui_menu_edit.show({ name = name, on_save = changed })
    end

    local function builtin(name)
        if not menus.is_builtin(name) then return false end
        notify.show(lang.t("menus_builtin", { name = name }), true, "warn")
        return true
    end

    local function check(except)
        return function(val)
            local err = menus.name_error(val)
            if err then return lang.t(err, { name = val }) end
            if val ~= except and menus.exists(val) then return lang.t("configs_exists", { name = val }) end
            return nil
        end
    end

    local function ask_name(title, text, except, done)
        local valid = check(except)
        ui_input.show({
            title     = title,
            text      = text,
            hint      = lang.t("menus_hint_name"),
            preview   = function(input) return trim(input) ~= "" and valid(trim(input)) or "" end,
            on_submit = function(input)
                local name = trim(input):gsub("%.menu$", "")
                local err  = valid(name)
                if err then
                    notify.show(err, true, "warn")
                    return ask_name(title, input, except, done)
                end
                done(name)
            end
        })
    end

    local function create(from)
        ask_name({ lang.t("menus_new", { name = from }) }, nil, nil, function(name)
            platform.ensure_dir(platform.get_conf_dir())
            if not file_lines.write(menus.path(name), copy_lines(from)) then
                return notify.show(lang.t("presets_write_failed", { file = file_of(name) }), true, "error")
            end
            changed()
            notify.show(lang.t("configs_created", { name = file_of(name) }))
            edit(name)
        end)
    end

    local function rename(from)
        if builtin(from) then return end
        ask_name({ lang.t("configs_rename", { name = from }) }, from, from, function(to)
            if to == from then return end
            local list = uses(from)
            local function finish(update)
                local ok, err = os.rename(menus.path(from), menus.path(to))
                if not ok then
                    notify.show(lang.t("presets_write_failed", { file = file_of(from) }), true, "error")
                    return mp.msg.warn("Failed to rename " .. file_of(from) .. ": " .. tostring(err))
                end
                local failed = update and update_uses(list, to)
                if state.opts.selected_menu == from then state.set("selected_menu", to) end
                changed()
                if failed then return notify.show(lang.t("presets_write_failed", { file = failed }), true, "error") end
                notify.show(lang.t("configs_renamed", { from = from, to = to }))
            end
            if #list == 0 then return finish(false) end
            local lines = {}
            for i, use in ipairs(list) do lines[i] = use.file end
            ui_choice.show(lang.t("presets_rename_refs", { name = from }), "", {
                { key = "1", alt = "ENTER", label = lang.t("choice_update_uses") },
                { key = "2", label = lang.t("choice_rename_only") },
                { key = "3", label = lang.t("choice_cancel") }
            }, 3, function(idx)
                if idx < 3 then finish(idx == 1) end
            end, lines)
        end)
    end

    local function delete(name)
        if builtin(name) then return end
        local lines = menu_doc.block_names(read(name))
        ui_confirm.show(lang.t("configs_delete", { name = file_of(name) }), "", function()
            local ok = os.remove(menus.path(name))
            if not ok then return notify.show(lang.t("presets_write_failed", { file = file_of(name) }), true, "error") end
            if state.opts.selected_menu == name then
                state.set("selected_menu", menus.fallback)
                conf.write_option("selected_menu", menus.fallback)
            end
            changed()
            notify.show(lang.t("configs_deleted", { name = file_of(name) }))
        end, nil, lines)
    end

    local function current()
        return menus.names(), state.opts.selected_menu
    end

    local items, selected = current()
    ui_list.show(lang.t("menu_menu_preset"), items, selected, opts.on_select, opts.on_cancel, {
        detail = function(i) return detail(items[i]) end,
        reload = function()
            items, selected = current()
            return items, selected
        end,
        keys   = {
            { "e", "edit", function(name)
                if not builtin(name) then edit(name) end
            end, stay = true },
            { "n", "new", create, stay = true },
            { "r", "rename", rename, stay = true },
            { "d", "delete", delete, stay = true }
        }
    })
end

return M
