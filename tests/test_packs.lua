local t            = ...
local packs        = require 'src.packs'
local tracks       = require 'src.tracks'
local effects      = require 'src.effects'
local menus        = require 'src.menus'
local lang         = require 'src.lang'
local state        = require 'src.state'
local warnings     = require 'src.warnings'
local preset_files = require 'src.preset_files'

local dir = t.stub.config_home .. "/script-opts/tachytome"

local function write(name, text)
    local path = dir .. "/" .. name
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

local function in_language(code, fn)
    local was = state.opts.language
    state.override("language", code)
    lang.load()
    local ok, err = pcall(fn)
    state.override("language", was)
    lang.load()
    assert(ok, err)
end

local function has(list, val)
    for _, v in ipairs(list) do
        if v == val then return true end
    end
    return false
end

write("packs/nnra/voice.trk", "# @nnra_desc Voices only\nvoices = keep 2\nshared = keep 3\n")
write("packs/nnra/fx.eff", "effect flash\n    label @nnra_flash Flash\n    video negate\nend\n")
write("packs/nnra/mine.menu", "base simple\n")
write("packs/nnra/lang/sr.lua", 'return { nnra_flash = "Blesak", nnra_desc = "Samo glasovi" }\n')
write("packs/nnra/README.md", "not read\n")
write("packs/future/pack.conf", "min_version = 99.0.0\n")
write("packs/future/later.trk", "later = keep 1\n")
write("packs/.git/x.trk", "hidden = keep 1\n")
write("shared.trk", "shared = keep 4\n")

t.test("packs add their presets as pack/file/name, loose files win bare names", function()
    tracks.reload()
    t.eq(tracks.parse("voices").layers[1].chain, "keep 2")
    t.eq(tracks.parse("nnra/voice/voices").layers[1].chain, "keep 2")
    t.eq(tracks.parse("shared").layers[1].chain, "keep 4")
    t.eq(tracks.parse("nnra/voice/shared").layers[1].chain, "keep 3")
    t.ok(not tracks.parse("later"), "a pack needing a newer version is skipped")
    t.ok(not tracks.parse("hidden"), "dot dirs aren't packs")
end)

t.test("a pack needing a newer version warns", function()
    t.eq(packs.list(), { "nnra", "tachytome" })
    packs.check()
    local found = false
    for _, w in ipairs(warnings.list()) do
        if w.key == "warn_pack_version" and w.vars.name == "future" then found = true end
    end
    t.ok(found, "warned")
end)

t.test("pack effects, menus and language files load", function()
    effects.reload_presets()
    t.eq(effects.preset("nnra/fx/flash").file, "nnra/fx")
    menus.load()
    t.ok(has(menus.names(), "nnra/mine"), "pack menu listed")
    t.eq(menus.path("nnra/mine"), dir .. "/packs/nnra/mine.menu")
    in_language("sr", function()
        t.eq(effects.label("flash"), "Blesak")
        local descs = preset_files.descriptions({ { file = "nnra/voice", line = 2 } }, "trk")
        t.eq(select(2, next(descs)), { "Samo glasovi" })
    end)
    in_language("en", function()
        t.eq(effects.label("flash"), "Flash")
    end)
end)

os.execute("rm -rf '" .. dir .. "/packs/nnra' '" .. dir .. "/packs/future' '" .. dir .. "/packs/.git'")
os.remove(dir .. "/shared.trk")
tracks.reload()
effects.reload_presets()
menus.load()
packs.check()
