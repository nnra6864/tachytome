local mp          = require 'mp'
local utils       = require 'mp.utils'
local paths       = require 'src.paths'
local probe       = require 'src.probe'
local join        = require 'src.join'
local join_match  = require 'src.join_match'
local list_search = require 'src.list_search'
local fmt         = require 'src.fmt'
local state       = require 'src.state'
local theme       = require 'src.theme'
local lang        = require 'src.lang'
local notify      = require 'src.notify'
local ui          = require 'src.ui'
local view        = require 'src.view'

local M = {}

local function gather(files)
    local rows, seen = {}, {}
    local function add(file)
        if not file or paths.is_url(file) then return end
        file       = paths.absolute(file)
        local key  = paths.key(file)
        local info = not seen[key] and not join.of(file) and utils.file_info(file)
        if not info or not info.is_file then return end
        seen[key]       = true
        rows[#rows + 1] = { file = file, name = select(2, utils.split_path(file)), mtime = info.mtime, on = false }
    end
    for _, file in ipairs(files) do add(file) end
    for _, entry in ipairs(mp.get_property_native("playlist") or {}) do add(entry.filename) end
    table.sort(rows, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime < b.mtime end
        return a.file < b.file
    end)
    return rows
end

local function find_row(rows, file)
    for i, row in ipairs(rows) do
        if paths.same_path(row.file, file) then return i end
    end
    return nil
end

local function arrange(rows, files)
    local spots, picked = {}, {}
    for _, file in ipairs(files) do
        local i = find_row(rows, file)
        if i then
            spots[#spots + 1]   = i
            picked[#picked + 1] = rows[i]
        end
    end
    table.sort(spots)
    for k, i in ipairs(spots) do rows[i] = picked[k] end
end

function M.show(path, on_close)
    local joined  = join.of(path)
    local files   = joined and joined.clips or { paths.absolute(path) }
    local v       = view.new("join", on_close)
    local rows    = gather(files)
    local cursor  = 1
    local width   = 0
    local closed  = false
    local checks  = false
    local working = nil
    local task    = 0
    local abort   = nil
    local search

    arrange(rows, files)
    for _, row in ipairs(rows) do width = math.max(width, fmt.text_len(row.name)) end

    local function picked()
        local out = {}
        for _, row in ipairs(rows) do
            if row.on and row.clip then out[#out + 1] = row.clip end
        end
        return out
    end

    local function layout()
        local missing = nil
        local kept, links, inside = join_match.connect(picked(), function(a, b)
            local found, known = join_match.peek(a, b)
            if not known and not missing then missing = { a, b } end
            return found
        end)
        return kept, links, inside, missing
    end

    local function relation(above, clip, link)
        if link then return lang.t("join_overlap", { time = fmt.format_short(above.duration - link.shift) }) end
        local found, known = join_match.peek(above, clip)
        if not known then return lang.t("value_detecting") end
        if found then return lang.t("join_before") end
        local gap = clip.starts - above.ends
        return gap >= 1 and lang.t("join_apart", { time = fmt.format_short(gap) }) or lang.t("join_none")
    end

    local function relations()
        local kept, links, inside = layout()
        local out = {}
        for file in pairs(inside) do out[file] = lang.t("join_inside") end
        for i = 2, #kept do out[kept[i].file] = relation(kept[i - 1], kept[i], links[i - 1]) end
        return out
    end

    local function labels()
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.name end
        return out
    end

    local function visible()
        return ui.visible(#rows, function(i) return search.keep(rows[i].name) end)
    end

    local function status()
        if working == "search" then return ui.note(lang.t("join_searching")) end
        if working == "join" then return ui.note(lang.t("join_working", { count = #picked() })) end
        return ""
    end

    local function hints()
        if working then return { { "Esc", "cancel" } } end
        return search.hints({ { "Tab/0-9", "toggle" }, { "Enter", "join" }, { "a", "auto" }, { "Shift+Up/Down", "move" }, { "/", "search" }, { "Esc", "cancel" } })
    end

    local function draw()
        if closed then return end
        local vis   = visible()
        local texts = relations()
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            if not row.on then return ui.number_prefix(k) .. theme.escape(row.name) end
            local pad  = string.rep("\\h", width - fmt.text_len(row.name))
            local text = row.clip and texts[row.clip.file]
            text       = text and string.format("\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(text)) or ""
            return string.format("%s%s%s\\h\\h%s%s%s", ui.number_prefix(k), theme.escape(row.name), pad, theme.c("on_color"), state.opts.on_text, text)
        end)
        if #vis == 0 then body = search.empty() end
        v:render(search.title(v:path(lang.t("menu_join"))) .. "\\N" .. body .. status() .. "\\N" .. ui.tooltip(hints()))
    end

    local function check()
        local _, _, _, missing = layout()
        if checks or closed or working or not missing then return end
        checks = true
        probe.async(function() return join_match.overlap(missing[1], missing[2]) end, function()
            checks = false
            draw()
            if select(2, join_match.peek(missing[1], missing[2])) then check() end
        end)
    end

    local function refresh()
        draw()
        check()
    end

    local function begin(kind)
        working = kind
        task    = task + 1
        draw()
        return task
    end

    local function stop()
        working = nil
        abort   = nil
        task    = task + 1
        refresh()
    end

    local function busy()
        if not working then return false end
        notify.show(lang.t(working == "search" and "join_searching" or "join_working", { count = #picked() }), true)
        return true
    end

    local function pick(row)
        probe.async(function() return join_match.info(row.file) end, function(clip)
            if closed or working == "join" then return end
            local first = picked()[1]
            if not clip then
                row.on = false
                notify.show(lang.t("join_unreadable", { name = row.name }), true, "error")
            elseif not join_match.same_format(clip, first or clip) then
                row.on = false
                notify.show(lang.t("join_format", { name = row.name }), true, "warn")
            else
                row.clip = clip
                row.on   = true
            end
            refresh()
        end)
    end

    local function toggle(i)
        local row = rows[i]
        if not row or busy() then return end
        cursor = i
        if not row.on then return pick(row) end
        row.on = false
        refresh()
    end

    local function move_cursor(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    local function move_row(delta)
        if search.filtering() or busy() then return end
        local other = rows[cursor + delta]
        if not other then return end
        rows[cursor], rows[cursor + delta] = other, rows[cursor]
        cursor                             = cursor + delta
        refresh()
    end

    local function auto()
        if busy() then return end
        local id  = begin("search")
        local all = {}
        for i, row in ipairs(rows) do all[i] = row.file end
        probe.async(function()
            local near = join_match.nearby(files[1], all)
            local clip = join_match.info(files[1])
            return clip and join_match.chain(clip, near)
        end, function(chain)
            if closed or id ~= task then return end
            if not chain or #chain < 2 then
                notify.show(lang.t("join_nothing"), true)
                return stop()
            end
            local order = {}
            for i, clip in ipairs(chain) do
                local row = rows[find_row(rows, clip.file)]
                row.clip  = clip
                row.on    = true
                order[i]  = clip.file
            end
            local at = rows[cursor]
            arrange(rows, order)
            cursor = find_row(rows, at.file)
            stop()
        end)
    end

    local function submit()
        if busy() then return end
        local clips = picked()
        if #clips < 2 then return notify.show(lang.t("join_need_more"), true, "warn") end
        local id = begin("join")
        probe.async(function() return join_match.connect(clips) end, function(kept, links)
            if closed or id ~= task then return end
            if not kept then
                notify.show(lang.t("join_failed", { error = links }), true, "error")
                return stop()
            end
            if #kept < 2 then
                notify.show(lang.t("join_all_inside", { name = select(2, utils.split_path(kept[1].file)) }), true, "warn")
                return stop()
            end
            abort = join.start(kept, links, function(output, err)
                if not output then
                    notify.show(err, true, "error")
                    return stop()
                end
                closed = true
                v:close()
                join.open(output)
            end)
        end)
    end

    local function back()
        if working then
            if abort then abort() end
            return stop()
        end
        if search.filtering() then return search.clear() end
        closed = true
        v:close()
    end

    search = list_search.new({
        prefix = "join",
        labels = labels,
        redraw = draw,
        move   = move_cursor,
        pick   = toggle
    })
    v:on_hide(search.close)

    v:on_open(function()
        v:bind("UP", "join-up", function() move_cursor(-1) end, {repeatable = true})
        v:bind("DOWN", "join-down", function() move_cursor(1) end, {repeatable = true})
        v:bind("j", "join-j", function() move_cursor(1) end, {repeatable = true})
        v:bind("k", "join-k", function() move_cursor(-1) end, {repeatable = true})
        v:bind("shift+UP", "join-move-up", function() move_row(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "join-move-down", function() move_row(1) end, {repeatable = true})
        v:bind("K", "join-K", function() move_row(-1) end, {repeatable = true})
        v:bind("J", "join-J", function() move_row(1) end, {repeatable = true})
        v:bind("TAB", "join-tab", function()
            if #visible() > 0 then toggle(cursor) end
        end)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "join-" .. n, function() toggle(visible()[n]) end)
        end
        v:bind("ENTER", "join-enter", submit)
        v:bind("a", "join-a", auto)
        v:bind("/", "join-search", search.start)
        v:bind("ESC", "join-esc", back)
        draw()
    end)

    cursor = find_row(rows, files[1]) or 1
    view.push(v)
    for _, file in ipairs(files) do
        local row = rows[find_row(rows, file)]
        if row then pick(row) end
    end
end

return M
