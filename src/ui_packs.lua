local mp           = require 'mp'
local packs        = require 'src.packs'
local pack_install = require 'src.pack_install'
local notify       = require 'src.notify'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local ui_list      = require 'src.ui_list'
local ui_input     = require 'src.ui_input'
local ui_confirm   = require 'src.ui_confirm'

local M = {}

local busy = false

local function failed(key, vars, err)
    notify.show(lang.t(key, vars), true, "error")
    if err and err ~= "" then mp.msg.error(err) end
end

function M.update(name, on_change)
    if busy then return notify.show(lang.t("packs_busy"), true, "warn") end
    busy = true
    notify.show(lang.t("packs_checking", { name = name }), true)
    pack_install.check(name, function(info)
        local function finish()
            busy = false
            if info.finish then info.finish() end
        end
        if info.none then
            finish()
            return notify.show(lang.t("packs_no_source", { name = name }), true)
        end
        if info.err then
            finish()
            return failed("packs_failed", { name = name }, info.err)
        end
        if not info.update then
            finish()
            return notify.show(lang.t("packs_up_to_date", { name = name }), true)
        end
        local function apply()
            info.apply(function(ok, err)
                finish()
                if not ok then return failed("packs_failed", { name = name }, err) end
                notify.show(lang.t("packs_updated", { name = name }), true)
                on_change()
            end)
        end
        if #info.changed == 0 then return apply() end
        ui_confirm.show(lang.t("packs_update_title", { name = name }), lang.t("packs_update_changed"), apply, finish, info.changed)
    end)
end

function M.show(on_change, on_close)
    local list

    local function rows()
        local out = packs.all()
        if not packs.has_bundled() then
            out[#out + 1] = packs.bundled
            table.sort(out)
        end
        return out
    end

    local function missing(name)
        return name == packs.bundled and not packs.has_bundled()
    end

    local function detail(name)
        if missing(name) then return theme.escape(lang.t("packs_missing")) end
        local source, kind = pack_install.source(name)
        return theme.escape(source or lang.t("packs_kind_" .. kind))
    end

    local function changed()
        on_change()
        if list then list.refresh() end
    end

    local function add()
        ui_input.show({
            title     = { lang.t("packs_add") },
            hint      = lang.t("packs_hint_url"),
            on_submit = function(input)
                if input:match("^%s*$") then return end
                notify.show(lang.t("packs_installing"), true)
                pack_install.install(input, function(ok, key, vars, err)
                    if not ok then return failed(key, vars, err) end
                    notify.show(lang.t("packs_installed", { name = key }), true)
                    changed()
                end)
            end
        })
    end

    local function install_bundled()
        if not packs.install_bundled() then return failed("packs_failed", { name = packs.bundled }) end
        notify.show(lang.t("packs_installed", { name = packs.bundled }), true)
        changed()
    end

    local function delete(name)
        if missing(name) then return notify.show(lang.t("packs_not_installed", { name = name }), true) end
        ui_confirm.show(lang.t("delete_confirm", { name = name }), "", function()
            pack_install.remove(name, function(ok, err)
                if not ok then return failed("packs_failed", { name = name }, err) end
                notify.show(lang.t("configs_deleted", { name = name }), true)
                changed()
            end)
        end)
    end

    list = ui_list.show(lang.t("packs_title"), rows(), nil, function(name)
        if missing(name) then return install_bundled() end
        M.update(name, changed)
    end, on_close, {
        stay   = true,
        help   = "packs.md#pack-manager",
        action = "update",
        detail = function(i) return detail(rows()[i]) end,
        reload = function() return rows(), nil end,
        keys   = {
            { "a", "add", add, stay = true, any = true },
            { "d", "delete", delete, stay = true }
        }
    })
end

return M
