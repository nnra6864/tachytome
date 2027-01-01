local mp      = require 'mp'
local cut_out = require 'src.cut_out'
local fmt     = require 'src.fmt'
local state   = require 'src.state'
local lang    = require 'src.lang'

local M = {}

local edge      = 0.001
local max_frame = 0.1

local ranges   = {}
local added    = {}
local inside   = nil
local seeking  = false
local watching = false

local function range_at(t)
    for _, r in ipairs(ranges) do
        if t >= r.from - edge and t < r.to - edge then return r end
    end
    return nil
end

local function land()
    local t = mp.get_property_number("time-pos")
    inside  = t and range_at(t)
end

local function frame_length()
    local fps = mp.get_property_number("container-fps", 0)
    return fps > 0 and math.min(1 / fps, max_frame) or 0
end

local function check(_, t)
    if not t or seeking then return end
    if mp.get_property_bool("pause") or mp.get_property("play-direction") == "backward" then return land() end
    local r = range_at(t) or range_at(t + frame_length())
    if r and r == inside then return end
    inside = nil
    if not r then return end
    seeking = true
    if mp.commandv("seek", tostring(r.to), "absolute+exact") then return end
    seeking = false
    inside  = r
end

local function watch(on)
    if on == watching then return end
    watching = on
    if on then mp.observe_property("time-pos", "number", check) else mp.unobserve_property(check) end
end

local function same_chapter(a, b)
    return a.title == b.title and math.abs(a.time - b.time) < edge
end

local function without_added(list)
    local out = {}
    for _, c in ipairs(list) do
        local ours = false
        for _, a in ipairs(added) do ours = ours or same_chapter(a, c) end
        if not ours then out[#out + 1] = c end
    end
    return out
end

local function update_chapters()
    if #added == 0 and #state.cut_outs == 0 then return end
    local list = without_added(mp.get_property_native("chapter-list") or {})
    added      = {}
    for i, c in ipairs(state.cut_outs) do
        local title = lang.t("cut_out_added", { from = fmt.format_time(c.from), to = fmt.format_time(c.to) })
        added[i]    = { title = c.off and title .. " " .. state.opts.off_text or title, time = c.from }
        list[#list + 1] = added[i]
    end
    table.sort(list, function(a, b) return a.time < b.time end)
    mp.set_property_native("chapter-list", list)
end

function M.sync()
    ranges = cut_out.normalize(state.cut_outs, -math.huge, math.huge)
    land()
    watch(#ranges > 0)
    update_chapters()
end

function M.file_loaded()
    added   = {}
    seeking = false
    M.sync()
end

mp.register_event("seek", function() seeking = true end)
mp.register_event("playback-restart", function()
    seeking = false
    land()
end)

return M
