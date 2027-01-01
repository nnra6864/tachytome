local t          = ...
local stub       = t.stub
local state      = require 'src.state'
local lang       = require 'src.lang'
local cut_out    = require 'src.cut_out'
local actions    = require 'src.actions'
local queue_edit = require 'src.queue_edit'
local build      = require 'src.build'

local function said(key, vars)
    local want = lang.t(key, vars)
    for _, entry in ipairs(stub.logs) do
        if entry.text:find(want, 1, true) then return true end
    end
    return false
end

local function run(cuts, fn)
    local real     = cut_out.real
    local lossless = state.opts.lossless_cut
    stub.logs      = {}
    stub.props     = { path = "/v/a.mkv", duration = 100, ["time-pos"] = 50, ["track-list"] = { { type = "video", ["ff-index"] = 0 } } }
    state.cut_outs, state.cut_from, state.mark_in, state.mark_out = cuts, nil, 0, 100
    local ok, err  = pcall(fn)
    while state.ui_owner do stub.press("ESC") end
    cut_out.real            = real
    state.opts.lossless_cut = lossless
    stub.props              = {}
    state.cut_outs, state.cut_from, state.mark_in, state.mark_out = {}, nil, 0, 0
    if not ok then error(err, 0) end
end

local function rows()
    local out = {}
    for line in stub.text():gmatch("[^\n]+") do
        local n, text = line:match("(%d) %-> (.*)$")
        if n then out[tonumber(n)] = { on = text:find(state.opts.on_text, 1, true) ~= nil, text = text, cursor = line:find("> " .. n, 1, true) ~= nil } end
    end
    return out
end

local function x_at(time)
    stub.props["time-pos"] = time
    actions.cut_out()
end

t.test("x starts a cut-out, x again ends it, the marks stay", function()
    run({}, function()
        state.mark_in, state.mark_out = 5, 60
        x_at(10)
        t.eq(state.cut_outs, {})
        t.ok(said("cut_out_started", { from = "00:00:10.000" }))
        t.eq(actions.get_cut_out_display(), "00:00:10.000 -")
        x_at(20)
        t.eq(state.cut_outs, { { from = 10, to = 20 } })
        t.eq(state.cut_from, nil)
        t.eq({ state.mark_in, state.mark_out }, { 5, 60 })
        t.ok(said("cut_out_added", { from = "00:00:10.000", to = "00:00:20.000" }))
        x_at(40)
        x_at(30)
        t.eq(state.cut_outs, { { from = 30, to = 40 }, { from = 10, to = 20 } }, "backwards works, the newest is first")
        t.eq(actions.get_cut_outs_display(), 2)
    end)
end)

t.test("x twice in one spot says there's no end yet, x at the end of the video takes its last frame too", function()
    run({}, function()
        x_at(99.9)
        x_at(99.9)
        t.eq(state.cut_outs, {})
        t.ok(said("cut_out_open", { from = "00:01:39.900" }))
        stub.props["eof-reached"] = true
        x_at(99.9)
        t.eq(state.cut_outs, { { from = 99.9, to = 100 } })
    end)
end)

t.test("a render doesn't start while a cut-out has no end", function()
    run({}, function()
        local render = require 'src.render'
        local start  = render.start
        local begun  = 0
        local done   = 0
        render.start = function() begun = begun + 1 end
        local ok, err = pcall(function()
            x_at(10)
            actions.start_render(function() done = done + 1 end)
            t.eq({ begun, done }, { 0, 1 })
            t.ok(said("cut_out_open", { from = "00:00:10.000" }))
            x_at(20)
            actions.start_render(function() done = done + 1 end)
            t.eq({ begun, done }, { 1, 1 })
        end)
        render.start = start
        if not ok then error(err, 0) end
    end)
end)

t.test("X opens on the newest, Enter brings it back", function()
    run({ { from = 90, to = 95.5 }, { from = 1, to = 5 }, { from = 40, to = 45 } }, function()
        actions.show_cut_outs()
        t.eq(state.ui_owner, "cut_outs")
        local list = rows()
        t.ok(list[1].cursor and list[1].on, stub.text())
        t.ok(list[1].text:find("00:01:30.000 - 00:01:35.500", 1, true) and list[1].text:find("5.50s", 1, true), list[1].text)
        stub.press("ENTER")
        t.eq(state.cut_outs[1].off, true)
        t.eq(rows()[1].on, false)
        t.eq(actions.get_cut_outs_display(), 2)
        stub.press("TAB")
        t.eq(state.cut_outs[1].off, nil)
        stub.press("2")
        t.eq(state.cut_outs[2].off, true)
    end)
end)

t.test("a started cut-out is on top of the list, d drops it", function()
    run({ { from = 1, to = 5 } }, function()
        x_at(50)
        actions.show_cut_outs()
        t.ok(rows()[1].cursor and rows()[1].text:find("00:00:50.000 -", 1, true), stub.text())
        t.ok(rows()[2].text:find("00:00:01.000 - 00:00:05.000", 1, true), stub.text())
        stub.press("ENTER")
        t.ok(said("cut_out_open", { from = "00:00:50.000" }))
        stub.press("2")
        t.eq(state.cut_outs[1].off, true)
        stub.press("UP")
        stub.press("d")
        t.eq(state.cut_from, nil)
        t.eq(#state.cut_outs, 1)
        stub.press("d")
        t.eq({ #state.cut_outs, state.ui_owner }, { 0, nil })
        x_at(50)
        actions.show_cut_outs()
        t.eq(state.ui_owner, "cut_outs", "opens with only a started one")
        stub.press("d")
        t.eq(state.ui_owner, nil)
    end)
end)

t.test("deleting the newest leaves the ones it overlapped as they were", function()
    run({}, function()
        x_at(10)
        x_at(20)
        x_at(15)
        x_at(30)
        t.eq(cut_out.normalize(state.cut_outs, 0, 100), { { from = 10, to = 30 } })
        actions.show_cut_outs()
        stub.press("d")
        t.eq(state.cut_outs, { { from = 10, to = 20 } })
    end)
end)

t.test("d deletes, the last one closes the list and then X says there are none", function()
    run({ { from = 1, to = 5 }, { from = 40, to = 45 } }, function()
        local closed = 0
        actions.show_cut_outs(function() closed = closed + 1 end)
        stub.press("d")
        t.eq(state.cut_outs, { { from = 40, to = 45 } })
        stub.press("d")
        t.eq(state.cut_outs, {})
        t.eq(state.ui_owner, nil)
        t.eq(closed, 1)
        actions.show_cut_outs(function() closed = closed + 1 end)
        t.ok(said("cut_out_none"))
        t.eq(closed, 2)
    end)
end)

t.test("with Lossless Cut overlapping ones show where they end together", function()
    run({ { from = 4, to = 8 }, { from = 1, to = 5 } }, function()
        local asked             = {}
        state.opts.lossless_cut = true
        cut_out.real            = function(_, cut)
            asked[#asked + 1] = { cut.from, cut.to }
            return { from = 1, to = 7.5 }
        end
        actions.show_cut_outs()
        t.eq(asked, { { 1, 8 } })
        t.ok(rows()[1].text:find(lang.t("cut_out_ends", { time = "00:00:07.500" }), 1, true), rows()[1].text)
        t.ok(not rows()[2].text:find("ends", 1, true), rows()[2].text)
    end)
end)

t.test("with Lossless Cut the list shows the real end or that it's too short", function()
    run({ { from = 1, to = 5 }, { from = 40, to = 41 }, { from = 60, to = 62 }, { from = 90, to = 100 } }, function()
        local asked             = 0
        state.opts.lossless_cut = true
        cut_out.real            = function(_, cut)
            asked = asked + 1
            if cut.from == 1 then return { from = 1, to = 4.5 } end
            if cut.from == 40 then return {} end
            return nil
        end
        actions.show_cut_outs()
        local list = rows()
        t.ok(list[1].text:find(lang.t("cut_out_ends", { time = "00:00:04.500" }), 1, true), list[1].text)
        t.ok(list[2].text:find(lang.t("cut_out_short"), 1, true), list[2].text)
        t.ok(not list[3].text:find(lang.t("cut_out_short"), 1, true), "couldn't be read, says nothing")
        t.eq(asked, 3, "the last one ends with the video")
    end)
end)

t.test("jobs keep cut-outs, editing one loads its own", function()
    run({ { from = 1, to = 5 } }, function()
        local job = build.copy_settings({ input_file = "/v/a.mkv", output_file = "/v/b.mkv", mark_in = 0, mark_out = 90, cut_outs = { { from = 7, to = 8, off = true } } })
        queue_edit.load(job)
        t.eq(state.cut_outs, { { from = 7, to = 8, off = true } })
        state.cut_outs[1].off = nil
        t.eq(job.cut_outs[1].off, true, "a copy")
        job.cut_outs = nil
        queue_edit.load(job)
        t.eq(state.cut_outs, {})
    end)
end)
