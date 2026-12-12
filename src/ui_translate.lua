local mp        = require 'mp'
local state     = require 'src.state'
local theme     = require 'src.theme'
local lang      = require 'src.lang'
local notify    = require 'src.notify'
local paths     = require 'src.paths'
local translate = require 'src.translate'
local ui_list   = require 'src.ui_list'
local ui_input  = require 'src.ui_input'

local M = {
    enabled = false
}

local showing = false

local function id(entry)
    if #entry.path == 0 then return entry.key end
    return entry.key .. " " .. table.concat(entry.path, " ")
end

local function flat(text)
    return (text:gsub("\n", " | "))
end

local function show(entries, on_done)
    showing = true
    lang.record(false)
    local english = translate.english()

    local function source(entry)
        return translate.text(translate.get(english, entry.key, entry.path))
    end

    local function own(entry)
        return translate.text(translate.get(lang.translated(), entry.key, entry.path))
    end

    local function drops(entry, text)
        local list = translate.dropped(source(entry), text)
        if #list == 0 then return nil end
        return lang.t("translate_drops", { list = table.concat(list, ", ") })
    end

    local function detail(i)
        local text = own(entries[i])
        if not text then return string.format("%s%s", theme.c("off_color"), theme.escape(lang.t("translate_missing"))) end
        local out  = string.format("%s%s", theme.c("value_color"), theme.escape(flat(text)))
        local warn = drops(entries[i], text)
        if warn then out = string.format("%s %s%s", out, theme.c("warning_color"), theme.escape(warn)) end
        return out
    end

    local function edit(entry)
        local base = source(entry)
        ui_input.show({
            title       = id(entry),
            text        = own(entry) or base or "",
            current     = own(entry),
            tips        = base and { base } or nil,
            multiline   = type(translate.get(english, entry.key, entry.path)) == "table" or (base or ""):find("\n") ~= nil,
            allow_space = true,
            preview     = function(input) return input ~= "" and drops(entry, input) or "" end,
            on_submit   = function(input)
                local ok, path = translate.save(entry, lang.code, input)
                if not ok then return notify.show(lang.t("write_failed", { file = paths.display_path(path) }), true, "error") end
                local warn = input ~= "" and drops(entry, input)
                if warn then notify.show(lang.t("value_set", { label = id(entry), value = warn }), true, "warn") end
            end
        })
    end

    local function export()
        local ok, path = translate.export(lang.code)
        if not ok then return notify.show(lang.t("write_failed", { file = paths.display_path(path) }), true, "error") end
        notify.show(lang.t("translate_exported", { path = paths.display_path(path) }), true)
    end

    local function finish()
        showing = false
        lang.record(M.enabled)
        if on_done then on_done() end
    end

    ui_list.show(lang.t("translate_title", { code = lang.code }), entries, nil, edit, finish, {
        stay     = true,
        help     = "translations.md#translation-mode",
        action   = "edit",
        close    = true,
        label    = function(entry) return flat(source(entry) or id(entry)) end,
        detail   = detail,
        describe = function(i) return { id(entries[i]) } end,
        keys     = { { "e", "export", export, stay = true, any = true } }
    })
end

local function open()
    if showing then return end
    local entries = lang.screen()
    if #entries == 0 then return notify.show(lang.t("translate_empty"), true) end
    if state.ui_owner == "menu" then
        local menu = require 'src.menu'
        return menu.run(function(reopen) show(entries, reopen) end)
    end
    show(entries)
end

function M.toggle()
    M.enabled = not M.enabled
    lang.record(M.enabled)
    if not M.enabled then return mp.remove_key_binding("translate") end
    mp.add_forced_key_binding("ctrl+t", "translate", open)
    notify.show(lang.t("translate_on"), true)
end

return M
