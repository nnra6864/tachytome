local t       = ...
local state   = require 'src.state'
local ui_goto = require 'src.ui_goto'

local props = t.stub.props

t.test("times", function()
    t.eq(ui_goto.parse_input("90"), { kind = "abs", seconds = 90 })
    t.eq(ui_goto.parse_input("1:30"), { kind = "abs", seconds = 90 })
    t.eq(ui_goto.parse_input("1:00:05"), { kind = "abs", seconds = 3605 })
    t.eq(ui_goto.parse_input("+5"), { kind = "delta", seconds = 5 })
    t.eq(ui_goto.parse_input("-1:00"), { kind = "delta", seconds = -60 })
    t.eq(ui_goto.parse_input("abc"), nil)
end)

t.test("percent", function()
    props.duration = 200
    t.eq(ui_goto.parse_input("50%"), { kind = "percent", value = 50 })
    t.eq(ui_goto.parse_input("+10%"), { kind = "delta", seconds = 20 })
    props.duration = nil
    t.eq(select(2, ui_goto.parse_input("+10%")), "goto_no_duration")
end)

t.test("frames", function()
    props["container-fps"] = 25
    t.eq(ui_goto.parse_input("50f"), { kind = "abs", seconds = 2, exact = true })
    t.eq(ui_goto.parse_input("-25f"), { kind = "delta", seconds = -1, exact = true })
    props["container-fps"] = nil
    t.eq(select(2, ui_goto.parse_input("50f")), "goto_no_fps")
end)

t.test("relative to marks", function()
    state.mark_in           = 10
    state.mark_out          = 40
    state.opts.lossless_cut = false
    t.eq(ui_goto.parse_input("["), { kind = "abs", seconds = 10 })
    t.eq(ui_goto.parse_input("[+5"), { kind = "abs", seconds = 15 })
    t.eq(ui_goto.parse_input("]-1:00"), { kind = "abs", seconds = -20 })
end)
