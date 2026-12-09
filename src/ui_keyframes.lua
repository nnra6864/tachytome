local keyframes = require 'src.keyframes'
local easing    = require 'src.easing'
local ui_input  = require 'src.ui_input'
local ui_list   = require 'src.ui_list'
local state     = require 'src.state'
local notify    = require 'src.notify'
local theme     = require 'src.theme'
local lang      = require 'src.lang'
local ui        = require 'src.ui'
local view      = require 'src.view'

local M = {}

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function unknown_var(value, params)
    for key in value:gmatch("{([%w_]+)}") do
        if not params[key] then return key end
    end
    return nil
end

function M.show(opts)
    local keys   = keyframes.split(opts.text) or { { value = "0", time = "start" } }
    local was    = keyframes.join(keys)
    local params = opts.params or {}
    local sep    = state.opts.menu_path_separator
    local cursor = 1
    local v      = view.new("keyframes")

    local function rows()
        local out = {}
        for i = 1, #keys do
            out[#out + 1] = { key = i }
            if i < #keys then out[#out + 1] = { curve = i } end
        end
        return out
    end

    local function selected()
        local row = rows()[cursor]
        if not row then return nil end
        return row.key or row.curve, row.curve ~= nil
    end

    local function draw()
        local list = rows()
        if cursor > #list then cursor = #list end
        local body = ui.list(#list, cursor, function(i)
            local row = list[i]
            if row.curve then
                local curve = keys[row.curve].curve
                return string.format("\\h\\h\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(curve or "linear"))
            end
            local k = keys[row.key]
            return string.format("\\h%s%s%s@%s", theme.c("value_color"), theme.escape(k.value), theme.c("text_color"), theme.escape(k.time))
        end, 2)
        local hints = { { "Up/Down", "navigate" }, { "Enter", "edit" }, { "a", "add" }, { "d", "delete" }, { "Esc", "back" } }
        local _, on_curve = selected()
        body = body .. ui.tips({ lang.t(on_curve and "effects_kf_curve_tip" or "effects_kf_key_tip") })
        v:render(ui.title(opts.title) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
    end

    local function ask(label, hint, current, check, done)
        local function valid(val)
            return check(val) and not unknown_var(val, params)
        end
        ui_input.show({
            title       = string.format("%s %s %s", opts.title, sep, label),
            text        = current,
            hint        = hint,
            allow_space = true,
            preview     = function(input)
                local val = trim(input)
                if val == "" or valid(val) then return "" end
                return lang.t("value_invalid", { label = label, value = val })
            end,
            on_submit   = function(input)
                local val = trim(input)
                if val == "" then return end
                if not valid(val) then
                    notify.show(lang.t("value_invalid", { label = label, value = val }), true, "warn")
                    return ask(label, hint, val, check, done)
                end
                done(val)
            end
        })
    end

    local function ask_value(i)
        ask(lang.t("effects_kf_value"), lang.t("effects_hint_kf_value"), keys[i].value, keyframes.check_value, function(val)
            keys[i].value = val
        end)
    end

    local function ask_time(i, done)
        ask(lang.t("effects_kf_time"), lang.t("effects_hint_kf_time"), keys[i].time, keyframes.check_time, done)
    end

    local function set_curve(i, curve)
        if curve == "linear" then curve = nil end
        keys[i].curve = curve
    end

    local function type_curve(i)
        ask(lang.t("effects_kf_curve"), lang.t("effects_hint_kf_curve"), keys[i].curve, keyframes.check_curve, function(val)
            set_curve(i, val)
        end)
    end

    local function pick_curve(i)
        local items = {}
        for _, key in ipairs(opts.curve_params or {}) do items[#items + 1] = "{" .. key .. "}" end
        for _, name in ipairs(easing.names) do items[#items + 1] = name end
        ui_list.show(string.format("%s %s %s", opts.title, sep, lang.t("effects_kf_curve")), items, keys[i].curve or "linear", function(val)
            set_curve(i, val)
        end, nil, { keys = { { "e", "type", function() type_curve(i) end, any = true } } })
    end

    local function edit()
        local i, on_curve = selected()
        if not i then return end
        if on_curve then return pick_curve(i) end
        local items = { lang.t("effects_kf_value"), lang.t("effects_kf_time") }
        ui_list.show(string.format("%s %s %s@%s", opts.title, sep, keys[i].value, keys[i].time), items, nil, function(_, k)
            if k == 1 then return ask_value(i) end
            ask_time(i, function(val) keys[i].time = val end)
        end, nil, { detail = function(k) return theme.escape(k == 1 and keys[i].value or keys[i].time) end, action = "edit" })
    end

    local function check_key(text)
        local value, time = text:match("^([^@%s]+)@(%S+)$")
        return value ~= nil and keyframes.check_value(value) and keyframes.check_time(time)
    end

    local function add()
        local i = selected() or #keys
        ask(lang.t("effects_kf_new"), lang.t("effects_hint_kf_new"), keys[i].value .. "@", check_key, function(val)
            local value, time = val:match("^(.-)@(.+)$")
            table.insert(keys, i + 1, { value = value, time = time })
            cursor = 2 * (i + 1) - 1
        end)
    end

    local function delete()
        local i, on_curve = selected()
        if not i then return end
        if on_curve then
            if not keys[i].curve then return notify.show(lang.t("effects_kf_linear"), true) end
            keys[i].curve = nil
            return draw()
        end
        if #keys == 1 then return notify.show(lang.t("effects_kf_last"), true) end
        table.remove(keys, i)
        if i > #keys then keys[#keys].curve = nil end
        draw()
    end

    local function leave()
        local text = keyframes.join(keys)
        v:close(function()
            if text ~= was then opts.on_done(text) end
        end)
    end

    v:on_open(function()
        local function move(delta)
            local list = rows()
            cursor     = math.max(1, math.min(#list, cursor + delta))
            draw()
        end

        v:bind("UP", "kf-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "kf-down", function() move(1) end, {repeatable = true})
        v:bind("k", "kf-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "kf-j", function() move(1) end, {repeatable = true})
        v:bind("ENTER", "kf-enter", edit)
        v:bind("a", "kf-a", add)
        v:bind("d", "kf-d", delete)
        v:bind("ESC", "kf-esc", leave)
        draw()
    end)
    view.push(v)
end

return M
