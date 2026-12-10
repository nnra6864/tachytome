local fmt          = require 'src.fmt'
local config_apply = require 'src.config_apply'
local options      = require 'src.options'
local list_search  = require 'src.list_search'
local state        = require 'src.state'
local theme        = require 'src.theme'
local lang         = require 'src.lang'
local notify       = require 'src.notify'
local ui           = require 'src.ui'
local view         = require 'src.view'

local M = {}

local function describe(name)
    local out = {}
    for _, item in ipairs(config_apply.values(name)) do out[#out + 1] = options.name(item.key) .. " " .. options.shown(item.key, item.val) end
    if #out == 0 then out[1] = lang.t("presets_no_output") end
    return out
end

function M.show(on_close)
    local rows   = config_apply.sync()
    local v      = view.new("layers")
    local cursor = 1
    local descs  = {}
    local width  = 0
    local search

    local function load()
        rows  = config_apply.sync()
        descs = {}
        width = 0
        for i, row in ipairs(rows) do
            descs[i] = describe(row.name)
            width    = math.max(width, fmt.text_len(row.name))
        end
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.name end
        return out
    end

    local function visible()
        return ui.visible(#rows, function(i) return search.keep(rows[i].name) end)
    end

    local function draw()
        local vis    = visible()
        local toggle = math.max(fmt.text_len(state.opts.on_text), fmt.text_len(state.opts.off_text))
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row    = rows[vis[k]]
            local text   = row.enabled and state.opts.on_text or state.opts.off_text
            local value  = string.format("%s%s%s", theme.c(row.enabled and "on_color" or "off_color"), text, string.rep("\\h", toggle - fmt.text_len(text)))
            local detail = config_apply.is_builtin(row.name) and string.format("\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(lang.t("menus_comes_with"))) or ""
            local pad    = string.rep("\\h", width - fmt.text_len(row.name))
            return string.format("%s%s%s\\h\\h%s%s", ui.number_prefix(k), theme.escape(row.name), pad, value, detail)
        end, ui.tip_lines(descs))
        if #vis == 0 then body = #rows == 0 and ui.dim(lang.t("presets_none")) or search.empty() end
        if #vis > 0 then body = body .. ui.tips(descs[cursor]) end
        local hints = search.hints({ { "Up/Down", "navigate" }, { "Tab/Enter/0-9", "toggle" }, { "Shift+Up/Down", "move" }, { "/", "search" }, { "Esc", "back" } })
        v:render(search.title(v:path(lang.t("menu_presets"))) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
    end

    local function move_cursor(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    local function toggle(i)
        if not rows[i] then return end
        cursor = i
        for _, item in ipairs(config_apply.toggle(i)) do
            notify.show(lang.t("value_invalid", { label = options.name(item.key), value = item.val }), true, "warn")
        end
        draw()
    end

    local function move_row(delta)
        if search.filtering() then return end
        if config_apply.move(cursor, delta) then cursor = cursor + delta end
        draw()
    end

    search = list_search.new({
        prefix = "layers",
        labels = labels,
        redraw = draw,
        move   = move_cursor,
        pick   = toggle
    })
    v:on_hide(search.close)

    v:on_open(function()
        load()
        v:bind("UP", "layers-up", function() move_cursor(-1) end, {repeatable = true})
        v:bind("DOWN", "layers-down", function() move_cursor(1) end, {repeatable = true})
        v:bind("j", "layers-j", function() move_cursor(1) end, {repeatable = true})
        v:bind("k", "layers-k", function() move_cursor(-1) end, {repeatable = true})
        v:bind("shift+UP", "layers-move-up", function() move_row(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "layers-move-down", function() move_row(1) end, {repeatable = true})
        v:bind("K", "layers-K", function() move_row(-1) end, {repeatable = true})
        v:bind("J", "layers-J", function() move_row(1) end, {repeatable = true})
        v:bind("TAB", "layers-tab", function()
            if #visible() > 0 then toggle(cursor) end
        end)
        v:bind("ENTER", "layers-enter", function()
            if #visible() > 0 then toggle(cursor) end
        end)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "layers-" .. n, function()
                local i = visible()[n]
                if i then toggle(i) end
            end)
        end
        v:bind("/", "layers-search", search.start)
        v:bind("ESC", "layers-esc", function()
            if search.filtering() then return search.clear() end
            v:close(on_close)
        end)
        draw()
    end)
    view.push(v)
end

return M
