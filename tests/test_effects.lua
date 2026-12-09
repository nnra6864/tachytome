local t        = ...
local stub     = t.stub
local effects  = require 'src.effects'
local warnings = require 'src.warnings'

local dir = stub.config_home .. "/script-opts/tachytome"

local function write(name, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function keys()
    local out = {}
    for _, w in ipairs(warnings.list()) do out[#out + 1] = w.key end
    return out
end

local function build(name, params)
    return effects.build_filters({ { name = name, params = params or {} } }, 10, 5, { fps = 25 })
end

write("kf.eff", table.concat({
    "effect old",
    "    duration 2",
    "    ramp 8 0 90 ease_in_quad",
    "    afade",
    "    anchor end",
    "    vfade ease_out_expo",
    "    vanimate hue@x s 0 1",
    "end",
    "",
    "effect keyed",
    "    param in 0",
    "    param out 1",
    "    vfade 0@start 1@{in}   1@-{out} 0@end",
    "    ramp 0@start 4@50% 9",
    "    aanimate volume@v volume 2@1 linear 4@3",
    "end",
    "",
    "effect broken",
    "    fade 0@start wobbly 1@end",
    "    video noise=alls=[0@start 8@end]",
    "    video negate",
    "    tracks \"Mic, 2",
    "end",
    "",
    "effect aimed",
    "    tracks \"Mic\", 2",
    "    audio volume=2",
    "    video negate",
    "end",
    "",
    "effect raw",
    "    param to 1",
    "    video hue=h=90:s=[0@1 {to}@2],negate,hue@mine=h=[0@start 30@end]",
    "    audio volume=volume=[1@-1 0@-1]:eval=frame",
    "end",
    ""
}, "\n"))
warnings.clear("eff")
effects.reload_presets()

t.test("old timed lines load as keyframes", function()
    local atoms = effects.preset("old").atoms
    t.eq(atoms[1].args, { "8@start ease_in_quad 0@{d}", "90" })
    t.eq(atoms[2].args, { "0@start ease_out_sine 1@{d}" })
    t.eq(atoms[3].args, { "1@-{d} ease_out_expo 0@end" })
    t.eq(atoms[4].args, { "hue@x", "s", "0@-{d} 1@end" })
    t.eq(effects.preset("old").d, 2)
end)

t.test("keyframe lines load as they are and bad ones warn", function()
    local p = effects.preset("keyed")
    t.eq(p.d, nil)
    t.eq(p.atoms[2].args, { "0@start 4@50%", "9" })
    t.eq(p.atoms[3].args, { "volume@v", "volume", "2@1 linear 4@3" })
    t.eq(#effects.preset("broken").atoms, 1)
    t.eq(keys(), { "warn_invalid_line", "warn_invalid_line", "warn_invalid_line" })
end)

t.test("keyframes build one filter, a side of 0 turns off", function()
    local vf, af = build("keyed")
    t.ok(vf[1]:match(":enable='gte%(t,14%.0000%)'$"), "only the out side: " .. vf[1])
    t.ok(vf[2]:match("^sendcmd=c='5%.0000%-"), "ramp from the start")
    t.ok(vf[2]:find("dblur@fx2=angle=9:radius=0", 1, true), "angle after the keyframes")
    t.ok(vf[2]:find("10.0000 [enter] dblur@fx2 radius 4", 1, true), "ends at 50%")
    t.ok(af[1]:match("^asendcmd=c='5%.0000 %[enter%] volume@v volume 2;6%.0000%-"), "holds the first value: " .. af[1])
    t.ok(af[1]:find("8.0000 [enter] volume@v volume 4'", 1, true), "ends on the last")

    vf = build("keyed", { ["in"] = 0, out = 0 })
    t.eq(#vf, 1, "nothing to fade")
    vf = build("keyed", { ["in"] = 1, out = 0 })
    t.ok(vf[1]:match(":enable='lt%(t,6%.0000%)'$"), "only the in side: " .. vf[1])
end)

t.test("raw filters animate their keyframed options through commands", function()
    local vf, af = build("raw", { to = 0.5 })
    t.ok(vf[1]:find("^sendcmd=c='5%.0000 %[enter%] hue@fx1 s 0;6%.0000%-6%.0333 %[expr%] hue@fx1 s "), "holds, then changes: " .. vf[1])
    t.ok(vf[1]:find("7.0000 [enter] hue@fx1 s 0.5;", 1, true), "ends on the param")
    t.ok(vf[1]:find("',hue@fx1=h=90:s=0,negate,hue@mine=h=0$"), "named and set to the first value: " .. vf[1])
    t.ok(vf[1]:find("15.0000 [enter] hue@mine h 30", 1, true), "a named filter keeps its name")
    t.eq(af[1], "asendcmd=c='5.0000 [enter] volume@fx2 volume 1;14.0000 [enter] volume@fx2 volume 0',volume@fx2=volume=1:eval=frame")
end)

t.test("an effect's audio goes to the tracks it names, all without them", function()
    local vf, af, targets = build("aimed")
    t.eq(vf, { "negate" })
    t.eq(af, { "volume=2" })
    t.eq(targets, { { { name = "Mic" }, { n = 2 } } })
    _, _, targets = effects.build_filters({ { name = "aimed", params = {}, lines = { "tracks 1", "audio volume=2" } } }, 10, 5, { fps = 25 })
    t.eq(targets, { { { n = 1 } } })
    _, _, targets = build("raw")
    t.eq(targets, {})
end)

t.test("a session copy builds in place of its preset", function()
    local inst = { name = "keyed", params = {}, lines = { "param in 0", "param out 1", "tmix 3" } }
    local vf   = effects.build_filters({ inst }, 10, 5, { fps = 25 })
    t.eq(vf, { "tmix=frames=3" })
    t.eq(effects.resolve(inst).id, "kf/keyed")
    t.eq(effects.resolve({ name = "keyed", params = {}, lines = { "label Empty" } }), nil)
    t.eq(effects.body(effects.preset("old"))[1], "duration 2")
end)

os.remove(dir .. "/kf.eff")
warnings.clear("eff")
effects.reload_presets()
