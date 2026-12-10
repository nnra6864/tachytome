local mp    = require 'mp'
local view  = require 'src.view'
local theme = require 'src.theme'
local lang  = require 'src.lang'
local edit  = require 'src.text_edit'
local ui    = require 'src.ui'

local M = {}

local layers                  = edit.create_layers()
local v                       = nil
local buffer                  = ""
local cursor                  = 0
local current_title           = ""
local current_value           = ""
local current_callback        = nil
local current_cancel_callback = nil
local current_preview         = nil
local current_hint            = nil
local current_tips            = nil
local current_multiline       = false

local history      = {}
local history_idx  = 1
local draft_buffer = ""

local function render()
    local hints = { { "Enter", "confirm" }, { "Esc", "cancel" } }
    if #history > 0 then table.insert(hints, 1, { "Up/Down", "history" }) end
    if current_multiline then table.insert(hints, 1, { "Shift+Enter", "new_line" }) end
    if buffer ~= "" then table.insert(hints, 1, { "Ctrl+U", "clear" }) end

    local preview     = current_preview and current_preview(buffer) or ""
    local preview_str = preview ~= "" and string.format("\\N%s%s-> %s%s", theme.f(true), theme.c("value_color"), theme.escape(preview), theme.reset()) or ""
    local current_str = current_value ~= "" and ui.dim(lang.t("value_current", { value = current_value })):gsub("\n", "\\N") or ""
    local hint_str    = ui.tip(current_hint) .. ui.tips(current_tips)
    local rest        = current_str .. hint_str
    if preview_str ~= "" and rest ~= "" then rest = ui.gap() .. rest end

    local line = edit.render(layers, theme.align(7) .. theme.f() .. theme.c("text_color"), ui.header(v:path(current_title)) .. " > ", buffer, cursor)
    v:render(string.format("%s%s%s%s%s", line, theme.reset(), preview_str, rest, ui.tooltip(hints)))
end

local function active()
    return v ~= nil and v.active
end

local function finish(fn, res)
    v:close(function()
        if not fn then return end
        local ok, err = pcall(fn, res)
        if not ok then mp.msg.error(err) end
    end)
end

local function cancel()
    if not active() then return end
    finish(current_cancel_callback)
end

local function confirm()
    if not active() then return end
    finish(current_callback, buffer)
end

local function apply_edit(fn)
    local text, pos = fn(buffer, cursor)
    if text ~= buffer and history_idx <= #history then history_idx = #history + 1 end
    buffer = text
    cursor = pos
    render()
end

local function add_char(c)
    apply_edit(function(t, p) return edit.insert(t, p, c) end)
end

local function history_up()
    if #history == 0 then return end
    if history_idx == #history + 1 then draft_buffer = buffer end
    if history_idx > 1 then
        history_idx = history_idx - 1
        buffer = history[history_idx]
        cursor = #buffer
        render()
    end
end

local function history_down()
    if #history == 0 then return end
    if history_idx <= #history then
        history_idx = history_idx + 1
        if history_idx > #history then
            buffer = draft_buffer
        else
            buffer = history[history_idx]
        end
        cursor = #buffer
        render()
    end
end

function M.show(opts)
    if active() then return end
    v = view.new("input")
    v:on_hide(function()
        edit.remove_layers(layers)
        edit.remove_bindings("osd-input")
        edit.remove_char_bindings("osd-input")
    end)
    current_title           = opts.title or ""
    current_value           = opts.current and tostring(opts.current) or ""
    current_callback        = opts.on_submit
    current_cancel_callback = opts.on_cancel
    current_preview         = opts.preview
    current_hint            = opts.hint
    current_tips            = opts.tips
    current_multiline       = opts.multiline or false
    buffer                  = opts.text or ""
    cursor                  = #buffer

    history      = opts.history or {}
    history_idx  = #history + 1
    draft_buffer = buffer

    v:on_open(function()
        render()

        edit.add_bindings("osd-input", apply_edit, function(text)
            if not current_multiline then text = text:gsub("\n", " ") end
            if not opts.allow_space then text = text:gsub(" ", "") end
            return text
        end)
        v:bind("ENTER", "osd-input-enter", confirm)
        v:bind("KP_ENTER", "osd-input-kp-enter", confirm)
        if current_multiline then v:bind("shift+ENTER", "osd-input-newline", function() add_char("\n") end, {repeatable=true}) end
        v:bind("ESC", "osd-input-esc", cancel)
        v:bind("UP", "osd-input-up", history_up, {repeatable=true})
        v:bind("DOWN", "osd-input-down", history_down, {repeatable=true})
        v:bind("ctrl+j", "osd-input-cj", history_down, {repeatable=true})
        v:bind("ctrl+k", "osd-input-ck", history_up, {repeatable=true})
        edit.add_char_bindings("osd-input", add_char, opts.allow_space)
    end)
    view.push(v)
end

function M.refresh()
    if active() then render() end
end

return M
