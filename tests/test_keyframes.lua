local t         = ...
local keyframes = require 'src.keyframes'

local function near(got, want, label)
    t.ok(math.abs(got - want) < 1e-6, string.format("%s: got %s, want %s", label, tostring(got), tostring(want)))
end

local function points(text, duration, vars)
    local keys = assert(keyframes.parse(text))
    return assert(keyframes.resolve(keys, duration, vars))
end

local function times(pts)
    local out = {}
    for _, p in ipairs(pts) do out[#out + 1] = p.t end
    return out
end

t.test("keyframes parse values, times and the curves between them", function()
    local keys = assert(keyframes.parse("0@start {in_curve} 1@{in}   1@-{out} ease_in_quad 0@end"))
    t.eq(#keys, 4)
    t.eq(keys[1].value, { n = 0 })
    t.eq(keys[1].at, { from = "start", n = 0 })
    t.eq(keys[1].curve, { param = "in_curve" })
    t.eq(keys[2].at, { from = "start", param = "in" })
    t.eq(keys[2].curve, nil)
    t.eq(keys[3].at, { from = "end", param = "out" })
    t.eq(keys[3].curve, { name = "ease_in_quad" })
    t.eq(keys[4].at, { from = "end", n = 0 })
    t.eq(keyframes.params(keys), { "in_curve", "in", "out" })

    t.eq(keyframes.parse("2@1.5")[1].at, { from = "start", n = 1.5 })
    t.eq(keyframes.parse("2@-0.5")[1].at, { from = "end", n = 0.5 })
    t.eq(keyframes.parse("2@-0")[1].at, { from = "end", n = 0 })
    t.eq(keyframes.parse("2@50%")[1].at, { from = "pct", n = 50 })
    t.eq(keyframes.parse("{amt}@start")[1].value, { param = "amt" })
    t.eq(#keyframes.parse("0@start bezier(0.22, 1, 0.36, 1) 1@end"), 2)
end)

t.test("keyframes reject what they can't read", function()
    t.eq(select(2, keyframes.parse("0@start wobbly 1@end")), "wobbly")
    t.eq(select(2, keyframes.parse("ease_in_quad 0@start")), "ease_in_quad")
    t.eq(select(2, keyframes.parse("0@start linear linear 1@end")), "linear")
    t.eq(select(2, keyframes.parse("0@start 1@later")), "1@later")
    t.eq(select(2, keyframes.parse("x@start")), "x@start")
    t.eq(select(2, keyframes.parse("0@-50%")), "0@-50%")
    t.ok(not keyframes.parse("0@start linear"), "trailing curve")
    t.ok(not keyframes.parse(""), "empty")
end)

t.test("keyframe times resolve against the duration and never go backwards", function()
    local vars = { ["in"] = 0.5, out = 1, in_curve = "linear" }
    t.eq(times(points("0@start {in_curve} 1@{in} 1@-{out} 0@end", 10, vars)), { 0, 0.5, 9, 10 })
    t.eq(times(points("0@25% 1@50% 2@20", 10)), { 2.5, 5, 10 })
    t.eq(times(points("0@start 1@{in} 1@-{out} 0@end", 1.2, vars)), { 0, 0.5, 0.5, 1.2 })
    t.eq(times(points("0@-3 1@2", 10)), { 7, 7 })
    t.eq(points("{v}@start", 4, { v = "3" })[1].v, 3)
    t.eq(select(2, keyframes.resolve(keyframes.parse("0@{nope}"), 4, {})), "nope")
    t.eq(select(2, keyframes.resolve(keyframes.parse("0@start {c} 1@end"), 4, { c = "wobbly" })), "c")
end)

t.test("keyframe values hold outside and follow the curve between", function()
    local pts = points("0@1 1@3 1@-1 ease_in_quad 0@end", 6)
    near(keyframes.value(pts, 0), 0, "before the first")
    near(keyframes.value(pts, 2), 0.5, "linear by default")
    near(keyframes.value(pts, 4), 1, "flat")
    near(keyframes.value(pts, 5.5), 0.75, "curve")
    near(keyframes.value(pts, 7), 0, "after the last")

    local off = points("0@start 1@0 1@-0 0@end", 6)
    near(keyframes.value(off, 0), 1, "a duration of 0 jumps")
    near(keyframes.value(off, 5.99), 1, "up to the end")

    local segs = keyframes.segments(pts)
    t.eq(#segs, 3)
    t.eq({ segs[1].st, segs[1].d, segs[1].from, segs[1].to }, { 1, 2, 0, 1 })
    near(segs[3].fn(0.5), 0.25, "segment curve")
    t.eq(#keyframes.segments(off), 1)
end)

t.test("keyframes split into rows to edit and join back", function()
    local rows = keyframes.split("0@start bezier(0.2, 0, 0.4, 1) 1@{in}   1@-{out} 0@end")
    t.eq(rows, {
        { value = "0", time = "start", curve = "bezier(0.2, 0, 0.4, 1)" },
        { value = "1", time = "{in}" },
        { value = "1", time = "-{out}" },
        { value = "0", time = "end" }
    })
    t.eq(keyframes.join(rows), "0@start bezier(0.2, 0, 0.4, 1) 1@{in} 1@-{out} 0@end")
    t.eq(keyframes.split("0@start wobbly 1@end"), nil)
    t.ok(keyframes.check_value("{amt}") and not keyframes.check_value("x"), "values")
    t.ok(keyframes.check_time("-{out}") and keyframes.check_time("50%") and not keyframes.check_time("later"), "times")
    t.ok(keyframes.check_curve("ease_in_quad") and not keyframes.check_curve("wobbly"), "curves")
end)
