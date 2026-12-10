local mp     = require 'mp'
local paths  = require 'src.paths'
local fmt    = require 'src.fmt'
local view   = require 'src.view'
local notify = require 'src.notify'
local lang   = require 'src.lang'
local ui     = require 'src.ui'

local M = {}

local visible_lines = 20
local wrap_width    = 110

local function wrap(lines)
    local out = {}
    for _, line in ipairs(lines) do
        if fmt.text_len(line) <= wrap_width then
            out[#out + 1] = line
        else
            local chunk = ""
            for char in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                chunk = chunk .. char
                if fmt.text_len(chunk) >= wrap_width then
                    out[#out + 1] = chunk
                    chunk         = ""
                end
            end
            if chunk ~= "" then out[#out + 1] = chunk end
        end
    end
    return out
end

function M.show(title, lines, path, on_close)
    local v     = view.new("log", on_close)
    local shown = wrap(lines)
    local top   = 1

    local function draw()
        local last = math.min(#shown, top + visible_lines - 1)
        local page = {}
        if top > 1 then page[1] = "..." end
        for i = top, last do page[#page + 1] = shown[i] end
        if last < #shown then page[#page + 1] = "..." end
        local where = lang.t("log_lines", { from = top, to = last, count = #shown })
        local hints = ui.tooltip({ { "Up/Down", "scroll" }, { "PgUp/PgDn", "page" }, { "c", "copy" }, { "Esc", "close" } })
        v:render(ui.title(v:path(title)) .. (path and ui.dim(paths.display_path(path)) or "") .. ui.dim(where) .. ui.dim_lines(page) .. "\\N" .. hints)
    end

    local function move(delta)
        top = math.max(1, math.min(#shown - visible_lines + 1, top + delta))
        draw()
    end

    local function copy()
        local ok = mp.set_property("clipboard/text", table.concat(lines, "\n"))
        if ok then
            notify.show(lang.t("log_copied"), true)
        else
            notify.show(lang.t("log_copy_failed", { path = path or "" }), true, "warn")
        end
    end

    v:on_open(function()
        v:bind("UP", "log-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "log-down", function() move(1) end, {repeatable = true})
        v:bind("k", "log-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "log-j", function() move(1) end, {repeatable = true})
        v:bind("PGUP", "log-pgup", function() move(-visible_lines) end, {repeatable = true})
        v:bind("PGDWN", "log-pgdwn", function() move(visible_lines) end, {repeatable = true})
        v:bind("HOME", "log-home", function() move(-#shown) end)
        v:bind("END", "log-end", function() move(#shown) end)
        v:bind("c", "log-copy", copy)
        v:bind("ESC", "log-esc", function() v:close() end)
        draw()
    end)
    view.push(v)
end

return M
