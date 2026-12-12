local mp          = require 'mp'
local fmt         = require 'src.fmt'
local state       = require 'src.state'
local theme       = require 'src.theme'
local list_search = require 'src.list_search'
local ui          = require 'src.ui'
local view        = require 'src.view'

local M = {}

function M.show(title, items, current_val, on_select, on_cancel, opts)
    opts = opts or {}

    local v         = view.new("list")
    v.help          = opts.help
    local cursor    = 1
    local keys      = opts.keys or {}
    local width     = 0
    local labels    = items
    local described = opts.describe or opts.tips
    local search
    local pick

    for i, item in ipairs(items) do
        if item == current_val then
            cursor = i
            break
        end
    end

    local function load()
        labels = items
        width  = 0
        if opts.label then
            labels = {}
            for i, item in ipairs(items) do labels[i] = opts.label(item) end
        end
        if opts.detail then
            for _, label in ipairs(labels) do width = math.max(width, fmt.text_len(label)) end
        end
    end

    local function visible()
        return ui.visible(#items, function(i) return search.keep(labels[i]) end)
    end

    local function draw()
        local vis = visible()
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local tips = {}
        if described then
            for i = 1, #items do tips[i] = ui.join_tips(opts.describe and opts.describe(i), opts.tips) end
        end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local i      = vis[k]
            local marker = items[i] == current_val and string.format(" %s%s", theme.c("on_color"), state.opts.on_text) or ""
            local detail = ""
            if opts.detail then
                local pad = string.rep("\\h", width - fmt.text_len(labels[i]))
                detail    = string.format("%s\\h\\h%s%s%s", pad, theme.c("dim_text_color"), opts.detail(i), theme.c("text_color"))
            end
            return ui.number_prefix(k) .. theme.escape(labels[i]) .. detail .. marker
        end, described and ui.tip_lines(tips) or nil)
        if #vis == 0 then body = #items == 0 and opts.empty and ui.dim(opts.empty) or search.empty() end
        local hints = { { "0-9/Enter", opts.action or "select" } }
        for _, key in ipairs(keys) do hints[#hints + 1] = { key[1], key[2] } end
        hints[#hints + 1] = { "/", "search" }
        if not opts.close then hints[#hints + 1] = { "Esc", "cancel" } end
        hints             = search.hints(hints)
        if described and #vis > 0 then body = body .. ui.tips(tips[cursor]) end
        v:render(search.title(v:path(title)) .. "\\N" .. body .. "\\N" .. ui.tooltip(hints))
    end

    local function move(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    pick = function(i)
        local val = items[i]
        if val == nil then return end
        if opts.stay then return on_select(val, i) end
        v:close(function()
            if on_select then on_select(val, i) end
        end)
    end

    search = list_search.new({
        prefix = "list",
        labels = function() return labels end,
        redraw = draw,
        move   = move,
        pick   = pick
    })

    local function escape()
        if search.filtering() then return search.clear() end
        v:close(on_cancel)
    end

    local opened = false
    v:on_hide(search.close)
    v:on_open(function()
        if opened and opts.reload then
            items, current_val = opts.reload()
            load()
        end
        opened = true

        v:bind("UP", "list-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "list-down", function() move(1) end, {repeatable = true})
        v:bind("j", "list-j", function() move(1) end, {repeatable = true})
        v:bind("k", "list-k", function() move(-1) end, {repeatable = true})
        v:bind("ENTER", "list-enter", function()
            if #visible() > 0 then pick(cursor) end
        end)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "list-" .. n, function()
                local i = visible()[n]
                if i then pick(i) end
            end)
        end
        for _, key in ipairs(keys) do
            v:bind(key[1], "list-key-" .. key[1], function()
                if #visible() == 0 and not key.any then return end
                local i = cursor
                if key.stay then return key[3](items[i], i) end
                v:close(function() key[3](items[i], i) end)
            end)
        end
        v:bind("/", "list-search", search.start)
        v:bind("ESC", "list-esc", escape)
        draw()
    end)
    load()
    view.push(v)
    return {
        refresh = function()
            if opts.reload then items, current_val = opts.reload() end
            load()
            if view.top() == v and v.active then draw() end
        end
    }
end

return M
