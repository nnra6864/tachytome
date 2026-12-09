local view  = require 'src.view'
local theme = require 'src.theme'
local lang  = require 'src.lang'
local ui    = require 'src.ui'

local M = {}

local list_max      = 6
local visible_lines = 10

function M.join(list)
    if #list <= list_max then return table.concat(list, ", ") end
    local shown = {}
    for i = 1, list_max do shown[i] = list[i] end
    return lang.t("choice_more", { list = table.concat(shown, ", "), count = #list - list_max })
end

function M.show(title, body, choices, esc_index, on_pick, lines)
    local v   = view.new("dialog")
    local top = 1
    lines     = lines or {}

    local rows  = {}
    local binds = {}
    for i, choice in ipairs(choices) do
        local keys = {}
        if choice.alt then keys[#keys + 1] = choice.alt end
        if i == esc_index then keys[#keys + 1] = "ESC" end
        keys[#keys + 1] = choice.key
        rows[i] = { keys = table.concat(keys, ","), label = choice.label }
        for _, key in ipairs(keys) do binds[#binds + 1] = { key = key, index = i } end
    end

    local body_lines = {}
    if body ~= "" then
        for line in (body .. "\n"):gmatch("(.-)\n") do body_lines[#body_lines + 1] = ui.dim(line) end
    end

    local scroll = #lines > visible_lines

    local function draw()
        local shown = {}
        if top > 1 then shown[1] = "..." end
        for i = top, math.min(#lines, top + visible_lines - 1) do shown[#shown + 1] = lines[i] end
        if top + visible_lines - 1 < #lines then shown[#shown + 1] = "..." end
        local hints = scroll and "\\N" .. ui.tooltip({ { "Up/Down", "scroll" } }) or ""
        v:render(string.format("%s%s%s%s%s%s%s\\N%s%s%s", theme.align(7), theme.f(), theme.c("warning_color"), theme.escape(title), theme.reset(),
            table.concat(body_lines), theme.f(), ui.rows(rows), ui.dim_lines(shown), hints))
    end

    local function move(delta)
        top = math.max(1, math.min(#lines - visible_lines + 1, top + delta))
        draw()
    end

    v:on_open(function()
        for _, b in ipairs(binds) do
            v:bind(b.key, "choice-" .. b.key, function()
                v:close(function()
                    if on_pick then on_pick(b.index) end
                end)
            end)
        end
        if scroll then
            v:bind("UP", "choice-up", function() move(-1) end, {repeatable = true})
            v:bind("DOWN", "choice-down", function() move(1) end, {repeatable = true})
            v:bind("k", "choice-k", function() move(-1) end, {repeatable = true})
            v:bind("j", "choice-j", function() move(1) end, {repeatable = true})
        end
        draw()
    end)
    view.push(v)
end

function M.show_exists(display_name, on_rename, on_overwrite, on_cancel, title, lines)
    M.show(title or lang.t("render_exists"), display_name, {
        { key = "1", label = lang.t("choice_rename") },
        { key = "2", label = lang.t("choice_overwrite") },
        { key = "3", label = lang.t("choice_cancel") }
    }, 3, function(idx)
        if idx == 1 then
            if on_rename then on_rename() end
        elseif idx == 2 then
            if on_overwrite then on_overwrite() end
        elseif on_cancel then
            on_cancel()
        end
    end, lines)
end

return M
