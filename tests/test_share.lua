local t          = ...
local stub       = t.stub
local base64     = require 'src.base64'
local share      = require 'src.share'
local conf       = require 'src.conf'
local tracks     = require 'src.tracks'
local resolution = require 'src.resolution'
local effects    = require 'src.effects'
local file_lines = require 'src.file_lines'

local dir = stub.config_home .. "/script-opts/tachytome"

local held = conf.hold
conf.hold  = false

local function write(name, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function reload()
    tracks.reload()
    resolution.reload()
    effects.reload_presets()
end

t.test("base64 round trips every length", function()
    for _, text in ipairs({ "", "a", "ab", "abc", "abcd", "{\"x\":\"é\"}" }) do
        t.eq(base64.decode(base64.encode(text)), text)
    end
    t.eq(base64.encode("abcd"), "YWJjZA==")
    t.eq(base64.decode("Y W\nJj ZA=="), "abcd")
    t.eq(base64.decode("YW=j"), nil)
end)

t.test("a code bundles own presets with their refs qualified, builtins stay by id", function()
    write("mine.res", "small = 0.5x\nhalf = small\n")
    write("mine.eff", "# flashes\neffect flash\n    duration 0.2 # short\n    video negate\nend\n")
    write("pal.conf", "quality=40\nresolution=half\neffects_presets=flash,fade\nfuture_key=1\n")
    reload()
    local data = share.decode(share.encode("pal"))
    t.eq(data.name, "pal")
    t.eq(data.set.resolution, "mine/half")
    t.eq(data.set.effects_presets, "mine/flash,tachytome/effects/fade")
    t.eq(data.res, { { id = "mine/half", name = "half", chain = "mine/small" }, { id = "mine/small", name = "small", chain = "0.5x" } })
    t.eq(data.eff, { { id = "mine/flash", name = "flash", lines = { "duration 0.2", "video negate" } } })
    t.eq(data.packs, {})
    t.eq(share.decode("nope"), nil)
end)

t.test("importing writes the presets under the config's name and points the config at them", function()
    local data      = share.decode(share.encode("pal"))
    data.set.gone   = "x"
    local plan      = share.plan(data, "friend")
    t.eq(plan.dropped, { "gone" })
    t.eq(plan.presets, { "friend.res: half, small", "friend.eff: flash" })
    t.eq(plan.effects, { { name = "flash", lines = { "duration 0.2", "video negate" } } })
    t.eq(share.preset_items(plan), { "friend.res: half, small", "friend.eff: flash", "flash", "  duration 0.2", "  video negate" })
    t.eq(share.taken("friend"), {})
    t.ok(share.write(plan), "written")
    t.eq(share.taken("friend"), { "friend.conf", "friend.res", "friend.eff" })
    t.eq(file_lines.read(dir .. "/friend.res"), { "half = friend/small", "small = 0.5x" })
    t.eq(file_lines.read(dir .. "/friend.eff"), { "effect flash", "    duration 0.2", "    video negate", "end" })
    t.eq(conf.file_options("friend"), { quality = "40", resolution = "friend/half", effects_presets = "friend/flash,tachytome/effects/fade" })
    reload()
    t.eq(resolution.build("friend/half").layers[1].layers[1].layers[1].size, "0.5x")
    t.ok(effects.preset("friend/flash"), "effect loads")
    t.eq(share.plan(data, "other").presets[1], "other.res: half, small")
end)

t.test("presets from a pack with a source are listed as the pack, local packs are bundled", function()
    os.execute("mkdir -p '" .. dir .. "/packs/gitpack/.git' '" .. dir .. "/packs/localpack'")
    write("packs/gitpack/.git/config", "[remote \"origin\"]\n\turl = https://github.com/someone/gitpack\n")
    write("packs/gitpack/tracks.trk", "voices = keep 2,3\n")
    write("packs/localpack/tracks.trk", "first = keep 1\n")
    write("pal.conf", "tracks=voices first\n")
    reload()
    local data = share.decode(share.encode("pal"))
    t.eq(data.set.tracks, "gitpack/tracks/voices localpack/tracks/first")
    t.eq(data.packs, { { name = "gitpack", url = "https://github.com/someone/gitpack" } })
    t.eq(data.trk, { { id = "localpack/tracks/first", name = "first", chain = "keep 1" } })
    local plan = share.plan(data, "friend")
    t.eq(plan.packs, {})
    t.eq(plan.values, { { key = "tracks", val = "gitpack/tracks/voices friend/first" } })
    data.packs[1].name = "missing"
    t.eq(share.plan(data, "friend").packs, { { name = "missing", url = "https://github.com/someone/gitpack" } })
end)

os.execute("rm -rf '" .. dir .. "/packs/gitpack' '" .. dir .. "/packs/localpack'")
for _, name in ipairs({ "mine.res", "mine.eff", "pal.conf", "friend.conf", "friend.res", "friend.eff" }) do os.remove(dir .. "/" .. name) end
reload()
conf.hold = held
