local t          = ...
local stub       = t.stub
local mp         = require 'mp'
local state      = require 'src.state'
local cut_skip   = require 'src.cut_skip'
local ui_cut_out = require 'src.ui_cut_outs'

local function run(cuts, fn)
    local real     = { observe = mp.observe_property, unobserve = mp.unobserve_property, commandv = mp.commandv }
    local p        = { seeks = {} }
    stub.props     = { duration = 100, ["time-pos"] = 0, ["container-fps"] = 25, pause = false, ["chapter-list"] = { { title = "Own", time = 5 } } }
    state.cut_outs = cuts
    mp.observe_property   = function(_, _, fn) p.watcher = fn end
    mp.unobserve_property = function() p.watcher = nil end
    mp.commandv           = function(name, to)
        if name ~= "seek" then return true end
        p.seeks[#p.seeks + 1] = tonumber(to)
        return not p.stuck
    end
    function p.at(time)
        stub.props["time-pos"] = time
        if p.watcher then p.watcher("time-pos", time) end
    end
    function p.seek(time)
        stub.emit("seek")
        p.at(time)
        stub.emit("playback-restart")
        p.at(time)
    end
    function p.chapters()
        local out = {}
        for i, c in ipairs(stub.props["chapter-list"]) do out[i] = c.time end
        return out
    end
    cut_skip.file_loaded()
    local ok, err = pcall(fn, p)
    while state.ui_owner do stub.press("ESC") end
    state.cut_outs = {}
    cut_skip.file_loaded()
    mp.observe_property, mp.unobserve_property, mp.commandv = real.observe, real.unobserve, real.commandv
    stub.props     = {}
    if not ok then error(err, 0) end
end

t.test("playback skips cut-outs before their first frame shows", function()
    run({ { from = 10, to = 20 }, { from = 20, to = 30 }, { from = 40, to = 50, off = true } }, function(p)
        p.at(9.92)
        t.eq(p.seeks, {})
        p.at(9.96)
        t.eq(p.seeks, { 30 })
        p.at(10)
        t.eq(p.seeks, { 30 })
        p.seek(30)
        p.at(45)
        t.eq(p.seeks, { 30 })
    end)
end)

t.test("seeking into a cut-out plays the rest of it, coming back to it skips it", function()
    run({ { from = 10, to = 20 } }, function(p)
        p.seek(10)
        p.at(15)
        p.at(19.99)
        p.at(20)
        t.eq(p.seeks, {})
        p.seek(5)
        p.at(9.97)
        t.eq(p.seeks, { 20 })
    end)
end)

t.test("frame stepping and playing backwards go into cut-outs", function()
    run({ { from = 10, to = 20 } }, function(p)
        stub.props.pause = true
        p.at(9.96)
        p.at(10)
        stub.props.pause = false
        p.at(10.04)
        t.eq(p.seeks, {})
        p.at(25)
        stub.props["play-direction"] = "backward"
        p.at(19)
        t.eq(p.seeks, {})
    end)
end)

t.test("a video that can't seek plays on", function()
    run({ { from = 10, to = 20 } }, function(p)
        p.stuck = true
        p.at(10)
        p.at(11)
        t.eq(p.seeks, { 20 })
    end)
end)

t.test("nothing watches the time without cut-outs that are on", function()
    run({ { from = 10, to = 20, off = true } }, function(p)
        t.eq(p.watcher, nil)
        state.cut_outs[1].off = nil
        cut_skip.sync()
        t.ok(p.watcher)
    end)
end)

t.test("cut-outs are chapters next to the video's own", function()
    run({ { from = 2, to = 3 }, { from = 10, to = 20 } }, function(p)
        t.eq(p.chapters(), { 2, 5, 10 })
        cut_skip.sync()
        t.eq(p.chapters(), { 2, 5, 10 })
        ui_cut_out.show("/v/a.mkv")
        stub.press("d")
        t.eq(p.chapters(), { 5, 10 })
        stub.press("ENTER")
        t.eq(p.watcher, nil)
        t.ok(stub.props["chapter-list"][2].title:find(state.opts.off_text, 1, true))
        stub.press("d")
        t.eq(stub.props["chapter-list"], { { title = "Own", time = 5 } })
    end)
end)
