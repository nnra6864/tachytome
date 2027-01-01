local t          = ...
local stub       = t.stub
local state      = require 'src.state'
local lang       = require 'src.lang'
local cut_out    = require 'src.cut_out'
local actions    = require 'src.actions'
local queue      = require 'src.queue'
local queue_edit = require 'src.queue_edit'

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
    state.cut_outs, state.mark_in, state.mark_out = cuts, 0, 100
    local ok, err  = pcall(fn)
    while state.ui_owner do stub.press("ESC") end
    cut_out.real            = real
    state.opts.lossless_cut = lossless
    stub.props              = {}
    state.cut_outs, state.mark_in, state.mark_out = {}, 0, 0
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

t.test("x cuts out what's marked and puts the marks back", function()
    run({}, function()
        state.mark_in, state.mark_out = 10, 20
        actions.cut_out()
        t.eq(state.cut_outs, { { from = 10, to = 20 } })
        t.eq({ state.mark_in, state.mark_out }, { 0, 100 })
        t.ok(said("cut_out_added", { from = "00:00:10.000", to = "00:00:20.000" }))
        t.eq(actions.get_cut_outs_display(), 1)
    end)
end)

t.test("x with nothing marked says so", function()
    run({}, function()
        actions.cut_out()
        t.eq(state.cut_outs, {})
        t.ok(said("cut_out_no_marks"))
        state.mark_in, state.mark_out = 30, 20
        actions.cut_out()
        t.eq(state.cut_outs, {})
        t.ok(said("render_invalid_marks", { mark_in = "00:00:30.000", mark_out = "00:00:20.000" }))
    end)
end)

t.test("cut-outs that touch become one, ones that are off don't grow it", function()
    local list = cut_out.add({ { from = 1, to = 5 }, { from = 8, to = 9 }, { from = 20, to = 30 } }, 5, 8.5)
    t.eq(list, { { from = 1, to = 9 }, { from = 20, to = 30 } })
    list = cut_out.add({ { from = 1, to = 5, off = true }, { from = 6, to = 7, off = true } }, 4, 8)
    t.eq(list, { { from = 1, to = 5, off = true }, { from = 4, to = 8 } })
end)

t.test("X opens on the nearest one, Enter brings it back", function()
    run({ { from = 1, to = 5 }, { from = 40, to = 45 }, { from = 90, to = 95.5 } }, function()
        actions.show_cut_outs()
        t.eq(state.ui_owner, "cut_outs")
        local list = rows()
        t.ok(list[2].cursor and list[2].on, stub.text())
        t.ok(list[3].text:find("00:01:30.000 - 00:01:35.500", 1, true) and list[3].text:find("5.50s", 1, true), list[3].text)
        stub.press("ENTER")
        t.eq(state.cut_outs[2].off, true)
        t.eq(rows()[2].on, false)
        t.eq(actions.get_cut_outs_display(), 2)
        stub.press("TAB")
        t.eq(state.cut_outs[2].off, nil)
        stub.press("1")
        t.eq(state.cut_outs[1].off, true)
    end)
end)

t.test("d deletes, the last one closes the list and then X says there are none", function()
    run({ { from = 1, to = 5 }, { from = 40, to = 45 } }, function()
        local closed = 0
        actions.show_cut_outs(function() closed = closed + 1 end)
        stub.press("d")
        t.eq(state.cut_outs, { { from = 1, to = 5 } })
        stub.press("d")
        t.eq(state.cut_outs, {})
        t.eq(state.ui_owner, nil)
        t.eq(closed, 1)
        actions.show_cut_outs(function() closed = closed + 1 end)
        t.ok(said("cut_out_none"))
        t.eq(closed, 2)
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
        local job = queue.copy_settings({ input_file = "/v/a.mkv", output_file = "/v/b.mkv", mark_in = 0, mark_out = 90, cut_outs = { { from = 7, to = 8, off = true } } })
        queue_edit.load(job)
        t.eq(state.cut_outs, { { from = 7, to = 8, off = true } })
        state.cut_outs[1].off = nil
        t.eq(job.cut_outs[1].off, true, "a copy")
        job.cut_outs = nil
        queue_edit.load(job)
        t.eq(state.cut_outs, {})
    end)
end)
