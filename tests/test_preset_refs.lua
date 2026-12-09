local t           = ...
local resolution  = require 'src.resolution'
local tracks      = require 'src.tracks'
local effects     = require 'src.effects'
local preset_refs = require 'src.preset_refs'
local conf        = require 'src.conf'
local state       = require 'src.state'

local dir = t.stub.config_home .. "/script-opts/tachytome"

local function write(name, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function read(name)
    local f    = assert(io.open(dir .. "/" .. name, "r"))
    local text = f:read("*a")
    f:close()
    return text
end

local function reload()
    resolution.reload()
    tracks.reload()
    effects.reload_presets()
    state.load()
end

local held = conf.hold
conf.hold  = false

local forms = { ["old"] = "new", ["mine/old"] = "mine/new" }

t.test("resolution refs keep the rest of the text", function()
    t.eq(resolution.rename_refs("  Old cover  MINE/OLD older 720p ", forms), "  new cover  mine/new older 720p ")
end)

t.test("tracks refs skip new names and positions", function()
    local path = "x.trk"
    write(path, "old = keep 1\n")
    tracks.reload()
    t.eq(tracks.rename_refs("keep 1  old mine/old", forms), "keep 1  new mine/new")
    t.eq(tracks.rename_refs("rename 1 old", forms), "rename 1 old")
    t.eq(tracks.rename_refs("rename 1 \"old\" old", forms), "rename 1 \"old\" new")
    t.eq(tracks.rename_refs("mix 1,2 \"old\" at 1 old", forms), "mix 1,2 \"old\" at 1 new")
    t.eq(tracks.rename_refs("move 1 at 2 old", forms), "move 1 at 2 new")
    t.eq(tracks.rename_refs("keep \"old\"", forms), "keep \"old\"")
    os.remove(dir .. "/" .. path)
    tracks.reload()
end)

t.test("list entries and file lines", function()
    t.eq(preset_refs.rename_list("fade, old ,mine/old,older", forms), "fade, new ,mine/new,older")
    local function rewrite(text) return resolution.rename_refs(text, forms) end
    t.eq(preset_refs.rename_line("  disabled combo =  old fit # old", rewrite), "  disabled combo =  new fit # old")
    t.eq(preset_refs.rename_line("old = 0.5x", rewrite), "old = 0.5x")
end)

t.test("a bare name only counts when it picks this preset", function()
    write("a.res", "old = 0.5x\n")
    write("b.res", "old = 0.25x\nnew = 720p\n")
    resolution.reload()
    local all = resolution.all()
    local function by_id(id)
        for _, p in ipairs(all) do
            if p.id == id then return p end
        end
    end
    t.eq(preset_refs.forms(all, by_id("a/old"), "other"), { ["a/old"] = "a/other" })
    t.eq(preset_refs.forms(all, by_id("b/old"), "other"), { ["b/old"] = "b/other", ["old"] = "other" })
    t.eq(preset_refs.forms(all, by_id("b/old"), "halfres"), { ["b/old"] = "b/halfres", ["old"] = "halfres" })
    os.remove(dir .. "/a.res")
    os.remove(dir .. "/b.res")
    resolution.reload()
end)

t.test("collect lists presets, configs and the session, apply updates them", function()
    write("mine.res", "old = 0.5x\ncombo = old cover # note\n")
    write("user.conf", "resolution=old 480p\n")
    reload()
    local kind = { ext = "res", all = resolution.all, reload = resolution.reload }
    local p    = resolution.all()[#resolution.all() - 1]
    t.eq(p.id, "mine/old")
    local refs  = preset_refs.collect(kind, p, "new")
    local where = {}
    for i, ref in ipairs(refs) do where[i] = ref.where end
    t.eq(where, { "mine.res: combo", "user.conf: resolution", "Session: resolution" })
    local snap = state.snapshot()
    write("mine.res", "new = 0.5x\ncombo = old cover # note\n")
    resolution.reload()
    for _, ref in ipairs(refs) do t.ok(ref.apply(), ref.where) end
    t.eq(read("mine.res"), "new = 0.5x\ncombo = new cover # note\n")
    t.eq(conf.file_options("user"), { resolution = "new 480p" })
    t.eq(state.opts.resolution, "new 480p")
    state.restore(snap)
    t.eq(state.opts.resolution, "new 480p")
    os.remove(dir .. "/mine.res")
    os.remove(dir .. "/user.conf")
    reload()
end)

t.test("renaming an effect keeps it in the session", function()
    write("mine.eff", "effect old\n    video negate\nend\n")
    write("user.conf", "effects_presets=old\n")
    reload()
    effects.seed()
    local kind = { ext = "eff", all = effects.all, reload = effects.reload_presets }
    local p    = effects.preset("mine/old")
    local refs = preset_refs.collect(kind, p, "new")
    t.eq(#refs, 2)
    write("mine.eff", "effect new\n    video negate\nend\n")
    effects.reload_presets()
    for _, ref in ipairs(refs) do t.ok(ref.apply(), ref.where) end
    t.eq(state.effects[1].name, "mine/new")
    t.eq(conf.file_options("user"), { effects_presets = "new" })
    os.remove(dir .. "/mine.eff")
    os.remove(dir .. "/user.conf")
    reload()
    effects.seed()
end)

conf.hold = held
