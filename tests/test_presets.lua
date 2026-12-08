local t          = ...
local stub       = t.stub
local tracks     = require 'src.tracks'
local resolution = require 'src.resolution'
local effects    = require 'src.effects'
local warnings   = require 'src.warnings'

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

t.test("user presets override by bare name, file/name picks one", function()
    write("mine.trk", "first_only = keep 2\n# mine\nboth = mix 1,2\ndisabled gone = keep 1\ndefault/audio_only = off\n")
    tracks.reload()
    t.eq(tracks.parse("first_only").layers[1].chain, "keep 2")
    t.eq(tracks.parse("default/first_only").layers[1].chain, "keep 1")
    t.eq(tracks.parse("both").layers[1].chain, "mix 1,2")
    t.eq(select(2, tracks.parse("gone")), "Tracks: preset 'gone' is disabled")
    t.eq(select(2, tracks.parse("audio_only")), "Tracks: preset 'audio_only' is disabled")
    local labels = {}
    for _, p in ipairs(tracks.presets()) do labels[#labels + 1] = p.label end
    t.ok(table.concat(labels, " "):find("default/first_only", 1, true), "duplicate names get their file")
end)

t.test("invalid and redefined lines warn", function()
    write("mine.res", "720p = 1280x720\ngood = 0.5x\ngood = 0.25x\n")
    resolution.reload()
    t.eq(keys(), { "warn_invalid_line", "warn_redefined" })
    t.eq(resolution.build("good").layers[1].layers[1].size, "0.25x")
end)

t.test("effects load from blocks", function()
    write("mine.eff", "effect flash\n    duration 0.2\n    video negate\nend\n\nduration 3\n")
    warnings.clear("res")
    effects.reload_presets()
    local p = effects.preset("flash")
    t.ok(p, "flash loaded")
    t.eq(p.d, 0.2)
    t.eq(p.id, "mine/flash")
    t.eq(keys(), { "warn_invalid_line" })
    t.ok(effects.preset("fade"), "builtin still there")
end)

os.remove(dir .. "/mine.trk")
os.remove(dir .. "/mine.res")
os.remove(dir .. "/mine.eff")
tracks.reload()
resolution.reload()
effects.reload_presets()
