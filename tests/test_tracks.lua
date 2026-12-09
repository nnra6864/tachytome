local t      = ...
local state  = require 'src.state'
local tracks = require 'src.tracks'

t.stub.props["track-list"] = {
    { id = 1, type = "video", codec = "h264" },
    { id = 1, type = "audio", codec = "aac", title = "Game" },
    { id = 2, type = "audio", codec = "opus", title = "Mic" },
    { id = 3, type = "audio", codec = "aac", title = "Discord" }
}

local function labels(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = tracks.entry_label(e) end
    return out
end

t.test("parse and format round-trip", function()
    for _, text in ipairs({ "keep 1", "drop 2", "keep -2", "mix 1,2 \"Both\" at 1", "combined", "rename 2 \"Voice\"", "move 3 at 1", "keep 1 video none", "drop 2 video 1" }) do
        local chain, err = tracks.parse(text)
        t.ok(chain, err)
        t.eq(tracks.format(chain), text, text)
    end
end)

t.test("parse errors", function()
    local chain, err = tracks.parse("bogus")
    t.eq(chain, nil)
    t.eq(err, "Tracks: unknown 'bogus'")
end)

t.test("run", function()
    local function run(text)
        return labels(tracks.run(tracks.parse(text).layers, 3))
    end
    t.eq(run(""), { "1", "2", "3" })
    t.eq(run("keep 1"), { "1" })
    t.eq(run("drop 2"), { "1", "3" })
    t.eq(run("keep -2"), { "1", "3" })
    t.eq(run("mix 1,2 \"Both\" at 1"), { "Both", "1", "2", "3" })
    t.eq(run("move 3 at 1"), { "3", "1", "2" })
    t.eq(run("rename 2 \"Voice\""), { "1", "Voice", "3" })
end)

t.test("build", function()
    local result = tracks.build("keep 1 video none", 3, 1)
    t.eq(#result.audio, 1)
    t.eq(result.video, {})
    local mixed = tracks.build("mix 1,2 \"Both\" at 1", 3, 1)
    t.eq(mixed.audio[1].kind, "mix")
    t.eq(#mixed.audio[1].inputs, 2)
end)

t.test("toggle", function()
    state.set("tracks", "")
    t.eq(tracks.toggle("audio", tracks.rows("audio")[2].entry), false)
    t.eq(state.opts.tracks, "drop 2")
    t.eq(tracks.toggle("video", { kind = "source", n = 1 }), false)
    t.eq(state.opts.tracks, "drop 2 video none")
    t.eq(tracks.toggle("audio", tracks.rows("audio")[2].entry), true)
    t.eq(state.opts.tracks, "video none")
end)

t.test("rename_text and move_text", function()
    state.set("tracks", "drop 2")
    t.eq(tracks.rename_text(tracks.rows("audio")[1].entry, "Voice"), "rename 1 \"Voice\" drop 2")
    t.eq(tracks.move_text(tracks.rows("audio")[3].entry, "1"), "move 3 at 1 drop 3")
    state.set("tracks", "")
end)

local function presets(ext, text)
    local dir  = t.stub.config_home .. "/script-opts/tachytome"
    local path = dir .. "/expand." .. ext
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

t.test("expand keeps the preset's video, one level", function()
    local path = presets("trk", "nest = keep 1\nquiet = drop 2 nest video none\nother = video 1\n")
    tracks.reload()
    local function expand(text, i)
        local chain = tracks.parse(text)
        t.ok(tracks.expand(chain, i), text)
        return tracks.format(chain)
    end
    t.eq(expand("quiet", 1), "drop 2 nest video none")
    t.eq(expand("keep 1 quiet video 1", 2), "keep 1 drop 2 nest video 1")
    t.eq(expand("quiet other", 1), "drop 2 nest other")
    t.eq(expand("other quiet", 2), "other drop 2 nest video none")
    t.eq(tracks.expand(tracks.parse("keep 1"), 1), false)
    os.remove(path)
    tracks.reload()
end)
