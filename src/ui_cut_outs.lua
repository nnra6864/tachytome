local mp       = require 'mp'
local probe    = require 'src.probe'
local cut_out  = require 'src.cut_out'
local cut_skip = require 'src.cut_skip'
local fmt      = require 'src.fmt'
local state    = require 'src.state'
local theme    = require 'src.theme'
local lang     = require 'src.lang'
local ui       = require 'src.ui'
local view     = require 'src.view'

local M = {}

local function video_index()
    for _, track in ipairs(mp.get_property_native("track-list") or {}) do
        if track.type == "video" and not track.albumart and not track.external then return track["ff-index"] end
    end
    return nil
end

function M.show(path, on_close)
    local v       = view.new("cut_outs", on_close)
    local rows    = state.cut_outs
    local cursor  = cut_out.nearest(rows, mp.get_property_number("time-pos", 0)) or 1
    local closed  = false
    local checks  = false
    local found   = {}
    local index   = video_index()
    local last    = mp.get_property_number("duration", 0)

    local function id(row)
        return string.format("%.4f-%.4f", row.from, row.to)
    end

    local function wanted(row)
        return state.opts.lossless_cut and index and not row.off and row.to < last - 0.001
    end

    local function note(row)
        if not wanted(row) then return nil end
        local real = found[id(row)]
        if real == nil then return lang.t("value_detecting") end
        if real == false then return nil end
        if not real.to then return lang.t("cut_out_short") end
        if math.abs(real.to - row.to) < 0.001 then return nil end
        return lang.t("cut_out_ends", { time = fmt.format_time(real.to) })
    end

    local function draw()
        if closed then return end
        local width = 0
        for _, row in ipairs(rows) do width = math.max(width, #fmt.format_length(row.to - row.from)) end
        local body = ui.list(#rows, cursor, function(i)
            local row    = rows[i]
            local length = fmt.format_length(row.to - row.from)
            local pad    = string.rep("\\h", width - #length + 2)
            local mark   = row.off and theme.c("off_color") .. state.opts.off_text or theme.c("on_color") .. state.opts.on_text
            local text   = note(row)
            text         = text and string.format("\\h\\h%s%s", theme.c("dim_text_color"), theme.escape(text)) or ""
            return string.format("%s%s - %s\\h\\h%s%s%s%s", ui.number_prefix(i), fmt.format_time(row.from), fmt.format_time(row.to), length, pad, mark, text)
        end)
        v:render(ui.title(v:path(lang.t("menu_cut_outs"))) .. "\\N" .. body .. "\\N" .. ui.tooltip({
            { "Enter/Tab/0-9", "toggle" }, { "d", "delete" }, { "Esc", "back" }
        }))
    end

    local function check()
        if checks or closed then return end
        for _, row in ipairs(rows) do
            if wanted(row) and found[id(row)] == nil then
                local key = id(row)
                checks    = true
                probe.async(function() return cut_out.real(path, row, index) end, function(real)
                    checks     = false
                    found[key] = real or false
                    draw()
                    check()
                end)
                return
            end
        end
    end

    local function back()
        closed = true
        v:close()
    end

    local function move(delta)
        cursor = (cursor - 1 + delta) % #rows + 1
        draw()
    end

    local function toggle(i)
        local row = rows[i]
        if not row then return end
        cursor  = i
        row.off = not row.off or nil
        cut_skip.sync()
        draw()
        check()
    end

    local function delete()
        table.remove(rows, cursor)
        cut_skip.sync()
        if #rows == 0 then return back() end
        cursor = math.min(cursor, #rows)
        draw()
    end

    v:on_open(function()
        v:bind("UP", "cut-outs-up", function() move(-1) end, {repeatable = true})
        v:bind("DOWN", "cut-outs-down", function() move(1) end, {repeatable = true})
        v:bind("k", "cut-outs-k", function() move(-1) end, {repeatable = true})
        v:bind("j", "cut-outs-j", function() move(1) end, {repeatable = true})
        v:bind("ENTER", "cut-outs-enter", function() toggle(cursor) end)
        v:bind("TAB", "cut-outs-tab", function() toggle(cursor) end)
        for n = 1, 10 do
            v:bind(ui.number_key(n), "cut-outs-" .. n, function() toggle(n) end)
        end
        v:bind("d", "cut-outs-d", delete)
        v:bind("ESC", "cut-outs-esc", back)
        draw()
    end)
    view.push(v)
    check()
end

return M
