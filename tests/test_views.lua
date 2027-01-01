local t     = ...
local stub  = t.stub
local state = require 'src.state'

local function no_bindings()
    local left = {}
    for name in pairs(stub.bindings) do
        if not name:match("^menu") and name ~= "goto" and name ~= "trash" and name ~= "screenshot" then left[#left + 1] = name end
    end
    table.sort(left)
    return left
end

t.test("list picks and cancels", function()
    local ui_list = require 'src.ui_list'
    local picked, cancelled = nil, false
    ui_list.show("Pick", { "alpha", "beta", "gamma" }, "beta", function(val) picked = val end, function() cancelled = true end)
    t.eq(state.ui_owner, "list")
    t.ok(stub.text():find("Pick", 1, true), "title shown")
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(picked, "gamma")
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    t.eq(stub.screen(), "")

    ui_list.show("Pick", { "alpha" }, nil, function() end, function() cancelled = true end)
    stub.press("ESC")
    t.ok(cancelled, "esc cancels")
    t.eq(no_bindings(), {})
end)

t.test("list search filters and esc clears it first", function()
    local ui_list = require 'src.ui_list'
    local picked  = nil
    ui_list.show("Pick", { "alpha", "beta", "gamma" }, nil, function(val) picked = val end)
    stub.press("/")
    stub.press("g")
    stub.press("ENTER")
    t.eq(picked, "gamma")
    t.eq(no_bindings(), {})
end)

t.test("list search enter with no matches clears it", function()
    local ui_list = require 'src.ui_list'
    local picked  = nil
    ui_list.show("Pick", { "alpha", "beta", "gamma" }, nil, function(val) picked = val end)
    stub.press("/")
    stub.press("x")
    stub.press("ENTER")
    t.eq(picked, nil)
    t.eq(state.ui_owner, "list")
    t.ok(stub.text():find("beta", 1, true), "whole list shown")
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(picked, "beta")
    t.eq(no_bindings(), {})
end)

t.test("shifted editing keys are taken by inputs", function()
    local ui_input = require 'src.ui_input'
    local sent     = nil
    ui_input.show({ title = "Name", text = "abc", on_submit = function(val) sent = val end })
    stub.press("shift+LEFT")
    stub.press("shift+BS")
    stub.press("shift+HOME")
    stub.press("shift+DEL")
    stub.press("ENTER")
    t.eq(sent, "c")
    t.eq(no_bindings(), {})
end)

t.test("ctrl+u clears the whole input wherever the cursor is", function()
    local ui_input = require 'src.ui_input'
    local sent     = nil
    ui_input.show({ title = "Name", text = "abc", on_submit = function(val) sent = val end })
    stub.press("LEFT")
    t.ok(stub.text():find("Ctrl+U", 1, true), stub.text())
    stub.press("ctrl+u")
    t.ok(not stub.text():find("Ctrl+U", 1, true), stub.text())
    stub.press("ENTER")
    t.eq(sent, "")
    t.eq(no_bindings(), {})
end)

t.test("choice and confirm", function()
    local ui_confirm = require 'src.ui_confirm'
    local said       = nil
    ui_confirm.show("Sure?", "body", function() said = "yes" end, function() said = "no" end, { "a", "b" })
    t.eq(state.ui_owner, "dialog")
    stub.press("ESC")
    t.eq(said, "no")
    ui_confirm.show("Sure?", "body", function() said = "yes" end, function() said = "no" end)
    stub.press("ENTER")
    t.eq(said, "yes")
    t.eq(no_bindings(), {})
    t.eq(state.ui_owner, nil)
end)

t.test("dialogs number their choices, y and Enter pick the first, n and Esc the cancel one", function()
    local ui_choice = require 'src.ui_choice'
    local picked    = nil
    local choices   = { { label = "Rename" }, { label = "Overwrite" }, { label = "Cancel" } }
    for _, case in ipairs({ { "1", 1 }, { "ENTER", 1 }, { "y", 1 }, { "2", 2 }, { "3", 3 }, { "n", 3 }, { "ESC", 3 } }) do
        ui_choice.show("Exists", "", choices, 3, function(idx) picked = idx end)
        local text = stub.text()
        t.ok(text:find("1 -> Rename", 1, true) and text:find("2 -> Overwrite", 1, true) and not text:find("Enter", 1, true), text)
        stub.press(case[1])
        t.eq(picked, case[2], case[1])
    end
    t.eq(no_bindings(), {})
end)

t.test("log scrolls and closes", function()
    local ui_log = require 'src.ui_log'
    local lines  = {}
    for i = 1, 50 do lines[i] = "line " .. i end
    local closed = false
    ui_log.show("Log", lines, nil, function() closed = true end)
    t.ok(stub.text():find("line 20", 1, true), "first page")
    stub.press("PGDWN")
    t.ok(stub.text():find("line 40", 1, true), "second page")
    stub.press("ESC")
    t.ok(closed, "closed")
    t.eq(no_bindings(), {})
end)

t.test("input submits and cancels", function()
    local ui_input = require 'src.ui_input'
    local got      = nil
    ui_input.show({ title = "Name", text = "ab", on_submit = function(text) got = text end })
    t.eq(state.ui_owner, "input")
    stub.press("c")
    stub.press("ENTER")
    t.eq(got, "abc")
    ui_input.show({ title = "Name", on_cancel = function() got = "cancelled" end })
    stub.press("ESC")
    t.eq(got, "cancelled")
    t.eq(no_bindings(), {})
    t.eq(state.ui_owner, nil)
end)

t.test("goto sets a mark, shows errors and options", function()
    local ui_goto = require 'src.ui_goto'
    stub.props.duration = 200
    state.mark_out      = 150
    local done          = 0
    ui_goto.show(function() done = done + 1 end, nil, 0)
    t.eq(state.ui_owner, "goto")
    stub.press("9")
    stub.press("0")
    stub.press("ENTER")
    t.eq(state.mark_in, 90)
    t.eq(done, 1)
    t.eq(no_bindings(), {})

    ui_goto.show(function() done = done + 1 end, nil, 1)
    stub.press("f")
    stub.press("ENTER")
    t.ok(stub.text():find(require('src.lang').t("goto_invalid"), 1, true), "error shown: " .. stub.text())
    stub.press("ESC")
    t.eq(done, 2)

    local ran = false
    stub.props.seekable = true
    ui_goto.show(nil, { { key = "i", label = "In", get_val = function() return "x" end, action = function() ran = true end } })
    stub.press("i")
    t.ok(ran, "option ran")
    t.eq(no_bindings(), {})
    t.eq(state.ui_owner, nil)
end)

t.test("render queue lists, deletes, dismisses and closes", function()
    local queue         = require 'src.queue'
    local queue_manager = require 'src.queue_manager'
    local function job(name)
        return { settings = { final_name = name, input_file = "/videos/" .. name, output_file = "/out/" .. name }, runtime = {} }
    end
    queue.jobs   = { job("one.mkv"), job("two.mkv") }
    queue.failed = { { settings = job("bad.mkv").settings, error = "boom", log = { "l1" } } }
    local closed = 0
    queue_manager.show(function() closed = closed + 1 end)
    t.eq(state.ui_owner, "queue")
    local text = stub.text()
    t.ok(text:find("one.mkv", 1, true) and text:find("two.mkv", 1, true) and text:find("bad.mkv", 1, true), text)

    stub.press("d")
    t.eq(#queue.jobs, 1)
    t.eq(queue.jobs[1].settings.final_name, "two.mkv")

    stub.press("DOWN")
    t.ok(stub.text():find("boom", 1, true), "failed render shows its error")
    stub.press("l")
    t.eq(state.ui_owner, "log")
    stub.press("ESC")
    t.eq(state.ui_owner, "queue")

    stub.press("d")
    t.eq(#queue.failed, 0)
    t.eq(state.ui_owner, "queue")

    stub.press("d")
    t.eq(#queue.jobs, 0)
    t.eq(state.ui_owner, "queue")
    t.ok(stub.text():find("Render queue is empty", 1, true), "empty queue stays open")

    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    queue.jobs = {}
end)

t.test("render queue shows the running render's progress and eta", function()
    local queue         = require 'src.queue'
    local queue_manager = require 'src.queue_manager'
    queue.active       = { settings = { final_name = "run.mkv", input_file = "/videos/run.mkv", output_file = "/out/run.mkv" }, runtime = {} }
    queue.is_rendering = true
    queue_manager.show()
    t.ok(stub.text():find(state.opts.on_text, 1, true), stub.text())
    stub.press("ESC")
    queue.active.runtime.percent = 42
    queue_manager.show()
    t.ok(stub.text():find("run.mkv 42%", 1, true), stub.text())
    stub.press("ESC")
    queue.active.runtime.eta = 83
    queue_manager.show()
    t.ok(stub.text():find("42%, 00:01:23 left", 1, true), stub.text())
    stub.press("ESC")
    queue.active       = nil
    queue.is_rendering = false
end)

t.test("render queue opens empty", function()
    local queue_manager = require 'src.queue_manager'
    queue_manager.show()
    t.eq(state.ui_owner, "queue")
    t.ok(stub.text():find("Render queue is empty", 1, true), stub.text())
    stub.press("d")
    t.eq(state.ui_owner, "queue")
    local notify = require 'src.notify'
    local show   = notify.show
    local said   = {}
    notify.show  = function(msg, osd) said[#said + 1] = { msg, osd } end
    stub.press("r")
    stub.press("l")
    local queue  = require 'src.queue'
    queue.jobs   = { { settings = { output_file = "/a/b.mkv", input_file = "/a/a.mkv", final_name = "b.mkv" }, runtime = {} } }
    stub.press("ESC")
    queue_manager.show()
    stub.press("r")
    stub.press("l")
    queue.jobs   = {}
    notify.show  = show
    local empty  = { "Render queue is empty", true }
    local failed = { "Only for failed renders", true }
    t.eq(said, { empty, empty, failed, failed })
    local paused = queue.queue_paused
    stub.press("P")
    t.eq(queue.queue_paused, not paused)
    stub.press("P")
    t.eq(queue.queue_paused, paused)
    t.eq(stub.bindings["qm-space"], nil)
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
end)

t.test("effects toggles with Tab or Enter and Esc keeps", function()
    local ui_effects = require 'src.ui_effects'
    state.restore({})
    state.effects = {}
    local closed  = 0
    ui_effects.show(function() closed = closed + 1 end)
    t.eq(state.ui_owner, "effects")
    stub.press("TAB")
    t.eq(state.opts.effects_enabled, true)
    stub.press("ENTER")
    t.eq(state.opts.effects_enabled, false)
    t.eq(state.ui_owner, "effects")
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(#state.effects, 1)
    stub.press("TAB")
    t.eq(#state.effects, 0)
    stub.press("TAB")
    stub.press("m")
    t.eq(state.ui_owner, "presets")
    stub.press("ESC")
    t.eq(state.ui_owner, "effects")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(#state.effects, 1)
    t.eq(no_bindings(), {})
    state.restore({})
    state.effects = {}
end)

t.test("preset manager turns a preset off and on", function()
    local ui_presets = require 'src.ui_presets'
    local effects    = require 'src.effects'
    local closed     = false
    local kind       = { ext = "eff", block = true, all = effects.all, reload = effects.reload_presets, label = effects.title }
    ui_presets.show({ title = "Presets", on_close = function() closed = true end, kind = kind })
    t.eq(state.ui_owner, "presets")
    local first = effects.list()[1].name
    stub.press("TAB")
    t.eq(effects.preset(first), nil)
    stub.press("TAB")
    t.ok(effects.preset(first), "back on")
    stub.press("ENTER")
    t.eq(effects.preset(first), nil)
    stub.press("ENTER")
    t.ok(effects.preset(first), "back on")
    stub.press("ESC")
    t.ok(closed, "closed")
    t.eq(no_bindings(), {})
end)

t.test("config editor edits, asks before discarding and closes", function()
    local ui_settings = require 'src.ui_settings'
    local conf        = require 'src.conf'
    local closed      = 0
    ui_settings.show("tachytome", true, {}, function() closed = closed + 1 end)
    t.eq(state.ui_owner, "settings")
    local key = conf.keys()[1]
    t.ok(stub.text():find(require('src.options').name(key), 1, true), stub.text())
    stub.press("/")
    stub.press("ESC")
    t.eq(state.ui_owner, "settings")
    stub.press("ENTER")
    t.ok(state.ui_owner == "list" or state.ui_owner == "input", "editor opened: " .. tostring(state.ui_owner))
    stub.press("ESC")
    t.eq(state.ui_owner, "settings")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
end)

t.test("config editor discards a change after asking", function()
    local ui_settings = require 'src.ui_settings'
    local closed      = 0
    state.load()
    ui_settings.show("tachytome", true, {}, function() closed = closed + 1 end)
    local before = state.opts.trash_source
    stub.press("/")
    for c in ("trash"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    stub.press("ENTER")
    t.eq(state.ui_owner, "settings")
    t.eq(state.opts.trash_source, not before)
    while state.ui_owner == "settings" do stub.press("ESC") end
    t.eq(state.ui_owner, "dialog")
    stub.press("2")
    t.eq(closed, 1)
    t.eq(state.opts.trash_source, before)
    t.eq(no_bindings(), {})
end)

t.test("config manager opens new, edits and closes", function()
    local ui_configs = require 'src.ui_configs'
    local conf       = require 'src.conf'
    local closed, edited, updated, opened = 0, nil, 0, 0
    ui_configs.show(conf.configs, function() closed = closed + 10 end, function() closed = closed + 1 end, function(_, row)
        edited = row.name
        require('src.ui_log').show("Edit", { row.name }, nil)
    end, nil, nil, function() updated = updated + 1 end, function() opened = opened + 1 end)
    t.eq(state.ui_owner, "configs")
    t.ok(stub.text():find("tachytome", 1, true), stub.text())
    t.ok(stub.text():find("Packs", 1, true), stub.text())
    stub.press("u")
    t.eq(updated, 1)
    stub.press("UP")
    t.ok(stub.text():find("Tab/Enter toggle", 1, true), stub.text())
    stub.press("ENTER")
    t.ok(require('src.dev').enabled)
    t.ok(stub.text():find("Dev Mode " .. state.opts.on_text, 1, true), stub.text())
    stub.press("ctrl+h")
    t.ok(not require('src.dev').enabled)
    t.ok(stub.text():find("Dev Mode " .. state.opts.off_text, 1, true), stub.text())
    stub.press("UP")
    stub.press("ENTER")
    t.ok(require('src.ui_translate').enabled)
    stub.press("TAB")
    t.ok(not require('src.ui_translate').enabled)
    stub.press("t")
    t.ok(require('src.ui_translate').enabled)
    t.ok(stub.text():find("Translation Mode " .. state.opts.on_text, 1, true), stub.text())
    stub.press("t")
    t.ok(not require('src.ui_translate').enabled)
    stub.press("UP")
    t.ok(stub.text():find("open", 1, true), stub.text())
    stub.press("ENTER")
    t.eq(updated, 2)
    stub.press("UP")
    stub.press("TAB")
    t.eq(opened, 1)
    stub.press("DOWN")
    stub.press("DOWN")
    stub.press("DOWN")
    stub.press("DOWN")
    stub.press("n")
    t.eq(state.ui_owner, "input")
    stub.press("ESC")
    t.eq(state.ui_owner, "configs")
    stub.press("ENTER")
    t.eq(edited, conf.configs[1].name)
    t.eq(state.ui_owner, "log")
    stub.press("ESC")
    t.eq(state.ui_owner, "configs")
    t.eq(closed, 0)
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
end)

t.test("s in Settings shows and hides the stats", function()
    local actions = require 'src.actions'
    actions.select_configs(function() end, function() end)
    t.ok(stub.text():find("Stats " .. state.opts.off_text, 1, true), stub.text())
    stub.press("s")
    t.eq(actions.stats_visible, true)
    t.ok(stub.text():find("Stats " .. state.opts.on_text, 1, true), stub.text())
    stub.press("s")
    t.eq(actions.stats_visible, false)
    stub.press("ESC")
end)

t.test("Language in Settings sits above Menus, picks a language and comes back translated", function()
    local actions = require 'src.actions'
    local conf    = require 'src.conf'
    local lang    = require 'src.lang'
    local was     = state.opts.language
    local closed  = 0
    actions.select_configs(function() end, function() closed = closed + 1 end)
    t.eq(state.ui_owner, "configs")
    local text = stub.text()
    t.ok(text:find("Language auto", 1, true) and text:find("Language", 1, true) < text:find("Menus", 1, true), text)
    stub.press("l")
    t.eq(state.ui_owner, "list")
    stub.press("ESC")
    t.eq(state.ui_owner, "configs")
    for _ = 1, 20 do
        if stub.text():find("Enter open", 1, true) then break end
        stub.press("DOWN")
    end
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("/")
    for c in ("sr"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    t.eq(state.ui_owner, "configs")
    t.eq(state.opts.language, "sr")
    t.ok(stub.text():find("Језик Српски", 1, true) and stub.text():find("Менији", 1, true), stub.text())
    stub.press("ESC")
    t.eq(closed, 1)
    state.set("language", was)
    conf.write_option("language", was)
    lang.load()
    t.eq(no_bindings(), {})
end)

t.test("resolution toggles, adds a layer and closes", function()
    local ui_resolution = require 'src.ui_resolution'
    state.load()
    local closed = 0
    ui_resolution.show(function() closed = closed + 1 end)
    t.eq(state.ui_owner, "resolution")
    local was = state.opts.resolution_enabled
    stub.press("TAB")
    t.eq(state.opts.resolution_enabled, not was)
    stub.press("ENTER")
    t.eq(state.opts.resolution_enabled, was)
    t.eq(state.ui_owner, "resolution")
    stub.press("a")
    t.eq(state.ui_owner, "input")
    for c in ("720p"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    t.eq(state.ui_owner, "resolution")
    t.ok(state.opts.resolution:find("720", 1, true), state.opts.resolution)
    stub.press("S")
    t.eq(state.ui_owner, "list")
    t.ok(stub.text():find("lanczos", 1, true), stub.text())
    stub.press("ESC")
    stub.press("p")
    t.eq(state.ui_owner, "list")
    stub.press("ESC")
    t.eq(state.ui_owner, "resolution")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    state.load()
end)

t.test("tracks adds a mix through the picker, moves and closes", function()
    local ui_tracks = require 'src.ui_tracks'
    stub.props["track-list"] = {
        { type = "audio", id = 1, ["ff-index"] = 1, title = "Game" },
        { type = "audio", id = 2, ["ff-index"] = 2, title = "Mic" },
        { type = "video", id = 1, ["ff-index"] = 0 }
    }
    state.load()
    local closed = 0
    ui_tracks.show(function() closed = closed + 1 end)
    t.eq(state.ui_owner, "tracks")
    t.ok(stub.text():find("Game", 1, true), stub.text())
    stub.press("a")
    t.eq(state.ui_owner, "list")
    stub.press("ENTER")
    t.eq(state.ui_owner, "tracks")
    t.ok(stub.text():find("All sources", 1, true), "picker shown: " .. stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, "tracks")
    t.eq(state.opts.tracks, state.config.tracks)
    stub.press("a")
    stub.press("ENTER")
    stub.press("ENTER")
    t.ok(state.opts.tracks ~= state.config.tracks, "mix added: " .. tostring(state.opts.tracks))
    stub.press("a")
    stub.press("4")
    t.ok(stub.text():find("move", 1, true), "mover shown: " .. stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, "tracks")
    stub.press("v")
    local before = state.opts.tracks
    stub.press("ENTER")
    t.eq(state.ui_owner, "tracks")
    t.ok(state.opts.tracks ~= before, "video toggled: " .. tostring(state.opts.tracks))
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    t.ok(not stub.text():find("Game", 1, true), "tracks screen gone")
    state.load()
end)

t.test("view stack reopens the screen under a closed one", function()
    local ui_list = require 'src.ui_list'
    local view    = require 'src.view'
    local picked  = {}
    local function inner()
        ui_list.show("Inner", { "x", "y" }, nil, function(val) picked[#picked + 1] = val end)
    end
    ui_list.show("Outer", { "a", "b" }, nil, function(val) picked[#picked + 1] = val end, nil, {
        keys = { { "s", "stay", inner, stay = true }, { "o", "open", inner } }
    })
    stub.press("s")
    t.ok(stub.text():find("Inner", 1, true) and not stub.text():find("Outer", 1, true), stub.text())
    stub.press("ESC")
    t.ok(stub.text():find("Outer", 1, true), "outer back: " .. stub.text())
    stub.press("s")
    stub.press("ENTER")
    t.eq(picked, { "x" })
    t.ok(stub.text():find("Outer", 1, true), "outer back after a pick: " .. stub.text())
    stub.press("o")
    t.ok(stub.text():find("Inner", 1, true), "inner opened: " .. stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.eq(view.top(), nil)
    t.eq(no_bindings(), {})

    local outer = view.new("outer")
    outer:on_open(function() outer:render("outer") end)
    view.push(outer)
    ui_list.show("Inner", { "x" }, nil, function()
        ui_list.show("Next", { "z" }, nil, nil)
    end)
    stub.press("ENTER")
    t.ok(stub.text():find("Next", 1, true) and not stub.text():find("outer", 1, true), "callback opened the next screen: " .. stub.text())
    view.back_to(outer)
    t.ok(stub.text():find("outer", 1, true) and not stub.text():find("Next", 1, true), "back to outer: " .. stub.text())
    t.eq(view.top(), outer)
    outer:close()
    t.eq(view.top(), nil)
    t.eq(no_bindings(), {})
end)

t.test("resolution returns through the preset list and on file change", function()
    local ui_resolution = require 'src.ui_resolution'
    state.load()
    local closed = 0
    ui_resolution.show(function() closed = closed + 1 end)
    stub.press("p")
    t.eq(state.ui_owner, "list")
    stub.press("m")
    t.eq(state.ui_owner, "presets")
    stub.press("ESC")
    t.eq(state.ui_owner, "list")
    require('src.ui').file_loaded()
    t.eq(state.ui_owner, "resolution")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
    state.load()
end)

t.test("tracks picker comes back after renaming its mix", function()
    local ui_tracks = require 'src.ui_tracks'
    stub.props["track-list"] = {
        { type = "audio", id = 1, ["ff-index"] = 1, title = "Game" },
        { type = "audio", id = 2, ["ff-index"] = 2, title = "Mic" },
        { type = "video", id = 1, ["ff-index"] = 0 }
    }
    state.load()
    local closed = 0
    ui_tracks.show(function() closed = closed + 1 end)
    stub.press("a")
    stub.press("ENTER")
    t.ok(stub.text():find("All sources", 1, true), "picker shown: " .. stub.text())
    stub.press("r")
    t.eq(state.ui_owner, "input")
    stub.press("ESC")
    t.ok(stub.text():find("All sources", 1, true), "picker back: " .. stub.text())
    stub.press("ENTER")
    t.ok(not stub.text():find("All sources", 1, true), "picker closed: " .. stub.text())
    t.ok(state.opts.tracks ~= state.config.tracks, "mix kept: " .. tostring(state.opts.tracks))
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
    state.load()
end)

t.test("config editor comes back from a picker", function()
    local ui_settings = require 'src.ui_settings'
    local actions     = require 'src.actions'
    local closed      = 0
    state.load()
    ui_settings.show("tachytome", true, { video_encoder = actions.select_encoder }, function() closed = closed + 1 end)
    stub.press("/")
    for c in ("video_encoder"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("ESC")
    t.eq(state.ui_owner, "settings")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
end)

local preset_dir = stub.config_home .. "/script-opts/tachytome"

local function write_preset(name, text)
    os.execute("mkdir -p '" .. preset_dir .. "'")
    local f = assert(io.open(preset_dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function read_preset(name)
    local f = io.open(preset_dir .. "/" .. name)
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function type_text(text)
    for c in text:gmatch(".") do stub.press(c) end
end

local function to_preset(all, id)
    for _, p in ipairs(all()) do
        if p.id == id then return end
        stub.press("DOWN")
    end
end

t.test("resolution preset saves in place, renames from its row and makes a new one", function()
    local ui_resolution = require 'src.ui_resolution'
    local resolution    = require 'src.resolution'
    write_preset("mine.res", "# Half\nhalf = 0.5x  # small\n")
    resolution.reload()
    state.load()
    local closed = 0
    ui_resolution.show(function() closed = closed + 1 end)
    stub.press("p")
    stub.press("m")
    t.eq(state.ui_owner, "presets")
    to_preset(resolution.all, "mine/half")
    stub.press("e")
    t.eq(state.ui_owner, "resolution")
    t.ok(stub.text():find("Edit mine/half", 1, true) and stub.text():find("Half", 1, true), "editing: " .. stub.text())
    t.eq(state.opts.resolution, "0.5x")
    stub.press("a")
    type_text("720p")
    stub.press("ENTER")
    t.eq(state.opts.resolution, "0.5x 720p")
    stub.press("s")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("mine.res"), "# Half\nhalf = 0.5x 720p  # small\n")
    t.eq(state.opts.resolution, state.config.resolution)

    stub.press("e")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    stub.press("ctrl+u")
    type_text("smaller")
    stub.press("ENTER")
    stub.press("ESC")
    t.eq(state.ui_owner, "dialog")
    stub.press("3")
    t.eq(state.ui_owner, "resolution")
    stub.press("ESC")
    stub.press("ENTER")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("mine.res"), "# Half\nsmaller = 0.5x 720p  # small\n")

    stub.press("n")
    t.eq(state.ui_owner, "resolution")
    t.eq(state.opts.resolution, "")
    stub.press("s")
    t.eq(state.ui_owner, "resolution")
    stub.press("a")
    type_text("1080p")
    stub.press("ENTER")
    stub.press("s")
    t.eq(state.ui_owner, "input")
    type_text("big")
    stub.press("ENTER")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("user.res"), "big = 1080p\n")
    t.eq(state.opts.resolution, state.config.resolution)

    stub.press("ESC")
    stub.press("ESC")
    t.eq(state.ui_owner, "resolution")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.res")
    os.remove(preset_dir .. "/user.res")
    resolution.reload()
    state.load()
end)

t.test("resolution save as asks only for the name", function()
    local ui_resolution = require 'src.ui_resolution'
    local resolution    = require 'src.resolution'
    state.load()
    ui_resolution.show()
    stub.press("a")
    type_text("0.5x")
    stub.press("ENTER")
    stub.press("s")
    t.eq(state.ui_owner, "input")
    type_text("mine_half")
    stub.press("ENTER")
    t.eq(state.ui_owner, "resolution")
    t.eq(read_preset("user.res"), "mine_half = 0.5x\n")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/user.res")
    resolution.reload()
    state.load()
end)

t.test("resolution presets add after the selected layer", function()
    local ui_resolution = require 'src.ui_resolution'
    local resolution    = require 'src.resolution'
    write_preset("mine.res", "half = 0.5x\n")
    resolution.reload()
    state.load()
    state.set("resolution", "720p 4:3")
    ui_resolution.show()
    stub.press("/")
    type_text("720p")
    stub.press("ENTER")
    stub.press("p")
    stub.press("/")
    type_text("half")
    stub.press("ENTER")
    t.eq(state.ui_owner, "resolution")
    t.eq(state.opts.resolution, "720p half 4:3")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.res")
    resolution.reload()
    state.load()
end)

t.test("resolution search moves to a match and esc clears it first", function()
    local ui_resolution = require 'src.ui_resolution'
    state.load()
    state.set("resolution", "720p 0.5x 4:3")
    ui_resolution.show()
    stub.press("/")
    type_text("0.5x")
    stub.press("ENTER")
    stub.press("d")
    t.eq(state.opts.resolution, "720p 4:3")
    stub.press("/")
    type_text("4")
    t.ok(not stub.text():find("720p  ", 1, true), "720p layer hidden: " .. stub.text())
    stub.press("ENTER")
    stub.press("K")
    t.eq(state.opts.resolution, "720p 4:3")
    stub.press("ESC")
    t.eq(state.ui_owner, "resolution")
    t.ok(stub.text():find("720p", 1, true), "whole list back: " .. stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    state.load()
end)

t.test("tracks presets add to the chain", function()
    local ui_tracks = require 'src.ui_tracks'
    local tracks    = require 'src.tracks'
    stub.props["track-list"] = {
        { type = "audio", id = 1, ["ff-index"] = 1, title = "Game" },
        { type = "audio", id = 2, ["ff-index"] = 2, title = "Mic" }
    }
    write_preset("mine.trk", "solo = keep 1\n")
    tracks.reload()
    state.load()
    state.set("tracks", "drop 2")
    ui_tracks.show()
    stub.press("p")
    stub.press("/")
    type_text("solo")
    stub.press("ENTER")
    t.eq(state.ui_owner, "tracks")
    t.eq(state.opts.tracks, "drop 2 solo")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.trk")
    tracks.reload()
    state.load()
end)

t.test("tracks search moves to a track and esc clears it first", function()
    local ui_tracks = require 'src.ui_tracks'
    stub.props["track-list"] = {
        { type = "audio", id = 1, ["ff-index"] = 1, title = "Game" },
        { type = "audio", id = 2, ["ff-index"] = 2, title = "Mic" },
        { type = "video", id = 1, ["ff-index"] = 0 }
    }
    state.load()
    ui_tracks.show()
    stub.press("/")
    type_text("mic")
    t.ok(not stub.text():find("Game", 1, true), "Game hidden: " .. stub.text())
    stub.press("ENTER")
    stub.press("TAB")
    t.ok(state.opts.tracks:find("drop 2", 1, true), "Mic dropped: " .. state.opts.tracks)
    stub.press("/")
    type_text("x")
    stub.press("ESC")
    t.eq(state.ui_owner, "tracks")
    t.ok(stub.text():find("Game", 1, true), "whole list back: " .. stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    state.load()
end)

t.test("tracks preset edit discards after asking", function()
    local ui_tracks = require 'src.ui_tracks'
    local tracks    = require 'src.tracks'
    stub.props["track-list"] = {
        { type = "audio", id = 1, ["ff-index"] = 1, title = "Game" },
        { type = "audio", id = 2, ["ff-index"] = 2, title = "Mic" },
        { type = "video", id = 1, ["ff-index"] = 0 }
    }
    write_preset("mine.trk", "second = keep 2\n")
    tracks.reload()
    state.load()
    local closed = 0
    ui_tracks.show(function() closed = closed + 1 end)
    stub.press("p")
    stub.press("m")
    to_preset(tracks.all, "mine/second")
    stub.press("e")
    t.eq(state.ui_owner, "tracks")
    t.eq(state.opts.tracks, "keep 2")
    stub.press("ESC")
    t.eq(state.ui_owner, "presets")
    stub.press("e")
    stub.press("v")
    stub.press("TAB")
    t.ok(state.opts.tracks ~= "keep 2", "changed: " .. state.opts.tracks)
    stub.press("ESC")
    t.eq(state.ui_owner, "dialog")
    stub.press("2")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("mine.trk"), "second = keep 2\n")
    t.eq(state.opts.tracks, state.config.tracks)
    stub.press("ESC")
    stub.press("ESC")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.trk")
    tracks.reload()
    state.load()
end)

t.test("effect editor adds atoms with defaults, edits one value and saves in place", function()
    local ui_presets = require 'src.ui_presets'
    local effects    = require 'src.effects'
    write_preset("mine.eff", "# Flash\neffect flash  # bright\n    duration 0.2\n    # keep me\n    video negate\nend\n")
    effects.reload_presets()
    local kind = {
        ext    = "eff",
        block  = true,
        all    = effects.all,
        reload = effects.reload_presets,
        label  = effects.title,
        edit   = function(p) require('src.ui_effect_edit').show({ preset = p, title = "Manage > " .. (p and p.id or "New") }) end
    }
    ui_presets.show({ title = "Manage", kind = kind })
    to_preset(effects.all, "mine/flash")
    stub.press("e")
    t.eq(state.ui_owner, "effect_edit")
    t.ok(stub.text():find("keep me", 1, true), "comment shown: " .. stub.text())
    stub.press("DOWN")
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    stub.press("ctrl+u")
    type_text("0.5")
    stub.press("ENTER")
    stub.press("DOWN")
    stub.press("DOWN")
    stub.press("a")
    stub.press("/")
    type_text("tmix")
    stub.press("ENTER")
    t.eq(state.ui_owner, "effect_edit")
    t.ok(stub.text():find("tmix 3", 1, true), "added with its default: " .. stub.text())
    stub.press("ENTER")
    stub.press("ctrl+u")
    type_text("1")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    stub.press("ctrl+u")
    type_text("4")
    stub.press("ENTER")
    stub.press("s")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("mine.eff"), "# Flash\neffect flash  # bright\n    duration 0.5\n    # keep me\n    video negate\n    tmix 4\nend\n")
    t.eq(effects.preset("mine/flash").d, 0.5)

    stub.press("n")
    t.eq(state.ui_owner, "effect_edit")
    stub.press("ESC")
    t.eq(state.ui_owner, "presets")
    stub.press("n")
    stub.press("s")
    t.eq(state.ui_owner, "effect_edit")
    stub.press("a")
    stub.press("/")
    type_text("fade")
    stub.press("ENTER")
    t.eq(state.ui_owner, "effect_edit")
    t.ok(stub.text():find("1@-0.5", 1, true), "fade with its keyframes: " .. stub.text())
    t.ok(not stub.text():find("duration", 1, true), "no duration row for keyframes")
    stub.press("a")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    type_text("hflip")
    stub.press("ENTER")
    stub.press("a")
    stub.press("/")
    type_text("ramp")
    stub.press("ENTER")
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("DOWN")
    stub.press("ENTER")
    stub.press("ctrl+u")
    type_text("30")
    stub.press("ENTER")
    stub.press("ESC")
    t.eq(state.ui_owner, "dialog")
    stub.press("ENTER")
    type_text("mirror")
    stub.press("ENTER")
    t.eq(state.ui_owner, "presets")
    t.eq(read_preset("user.eff"), "effect mirror\n    fade 0@start 1@0.5 1@-0.5 0@end\n    video hflip\n    ramp 20@start 0@0.5 30\nend\n")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.eff")
    os.remove(preset_dir .. "/user.eff")
    effects.reload_presets()
end)

t.test("effects edit a session copy that Esc keeps", function()
    local ui_effects = require 'src.ui_effects'
    local effects    = require 'src.effects'
    local function add_tmix()
        stub.press("a")
        stub.press("/")
        type_text("tmix")
        stub.press("ENTER")
    end
    state.restore({})
    state.effects = {}
    ui_effects.show(function() end)
    stub.press("DOWN")
    stub.press("e")
    t.eq(state.ui_owner, "effect_edit")
    t.ok(not stub.text():find(require('src.lang').t("field_name"), 1, true), "no name row: " .. stub.text())
    add_tmix()
    stub.press("ESC")
    t.eq(state.ui_owner, "effects")
    t.eq(#state.effects, 1)
    t.eq(state.effects[1].lines[1], "tmix 3")
    stub.press("ESC")
    t.ok(table.concat(effects.build_filters(effects.snapshot(), 10, 0, { fps = 25 }), ","):find("tmix=frames=3", 1, true), "renders the copy")

    ui_effects.show(function() end)
    stub.press("DOWN")
    stub.press("e")
    add_tmix()
    stub.press("/")
    type_text("tmix")
    stub.press("ENTER")
    stub.press("d")
    stub.press("ESC")
    t.eq(state.ui_owner, "effect_edit")
    stub.press("ESC")
    t.eq(#state.effects[1].lines, #effects.body(effects.preset("fade")) + 1)
    stub.press("ESC")
    t.eq(no_bindings(), {})
    state.effects = {}
end)

t.test("a tweak shows its tracks, all until set", function()
    local ui_effects = require 'src.ui_effects'
    local lang       = require 'src.lang'
    state.restore({})
    state.effects = {}
    ui_effects.show(function() end)
    stub.press("DOWN")
    stub.press("e")
    t.ok(stub.text():find(lang.t("effects_edit_tracks_unset"), 1, true), "tracks row: " .. stub.text())
    stub.press("d")
    t.ok(stub.text():find(lang.t("effects_edit_tracks_unset"), 1, true), "still there")
    stub.press("ENTER")
    type_text("\"Mic\", 2")
    stub.press("ENTER")
    t.ok(not stub.text():find(lang.t("effects_edit_tracks_unset"), 1, true), "set: " .. stub.text())
    stub.press("ESC")
    t.eq(state.effects[1].lines[1], "tracks \"Mic\", 2")
    t.eq(require('src.effects').resolve(state.effects[1]).tracks, { { name = "Mic" }, { n = 2 } })
    stub.press("ESC")
    t.eq(no_bindings(), {})
    state.effects = {}
end)

t.test("keyframes are added, retimed, curved and deleted", function()
    local ui_keyframes = require 'src.ui_keyframes'
    local got          = nil
    ui_keyframes.show({
        title        = "Fx",
        text         = "0@start ease_in_quad 1@{in}",
        params       = { ["in"] = true, curve = true },
        curve_params = { "curve" },
        on_done      = function(text) got = text end
    })
    t.eq(state.ui_owner, "keyframes")
    t.ok(stub.text():find("ease_in_quad", 1, true), "curve row: " .. stub.text())
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("1")
    t.eq(state.ui_owner, "keyframes")
    stub.press("DOWN")
    stub.press("a")
    t.eq(state.ui_owner, "input")
    type_text("later")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    stub.press("ctrl+u")
    type_text("{in}@-{out}")
    stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    stub.press("ctrl+u")
    type_text("{in}@-0.5")
    stub.press("ENTER")
    t.eq(state.ui_owner, "keyframes")
    stub.press("UP")
    stub.press("UP")
    stub.press("ENTER")
    stub.press("DOWN")
    stub.press("ENTER")
    stub.press("ctrl+u")
    type_text("2")
    stub.press("ENTER")
    stub.press("ESC")
    t.eq(got, "0@start {curve} 1@2 {in}@-0.5")

    got = nil
    ui_keyframes.show({ title = "Fx", text = "0@start ease_in_quad 1@end", on_done = function(text) got = text end })
    stub.press("/")
    type_text("ease")
    stub.press("ENTER")
    stub.press("d")
    stub.press("DOWN")
    stub.press("d")
    stub.press("d")
    t.ok(stub.text():find("one keyframe", 1, true), "keeps the last one: " .. stub.text())
    stub.press("ESC")
    t.eq(got, "0@start")
    t.eq(no_bindings(), {})
end)

t.test("preset manager asks before deleting, the description row edits and clears it", function()
    local ui_resolution = require 'src.ui_resolution'
    local resolution    = require 'src.resolution'
    write_preset("mine.res", "# Half\nhalf = 0.5x\n\nquarter = 0.25x\n")
    resolution.reload()
    state.load()
    ui_resolution.show()
    stub.press("p")
    stub.press("m")
    to_preset(resolution.all, "mine/half")
    stub.press("d")
    t.eq(state.ui_owner, "dialog")
    t.ok(stub.text():find("half = 0.5x", 1, true), "lines shown: " .. stub.text())
    stub.press("ESC")
    t.eq(read_preset("mine.res"), "# Half\nhalf = 0.5x\n\nquarter = 0.25x\n")
    stub.press("e")
    stub.press("DOWN")
    stub.press("ENTER")
    t.ok(stub.text():find("Half", 1, true), "description prefilled: " .. stub.text())
    stub.press("ctrl+u")
    stub.press("ENTER")
    stub.press("s")
    t.eq(read_preset("mine.res"), "half = 0.5x\n\nquarter = 0.25x\n")
    stub.press("DOWN")
    stub.press("d")
    stub.press("ENTER")
    t.eq(read_preset("mine.res"), "half = 0.5x\n")
    stub.press("ESC")
    stub.press("ESC")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    os.remove(preset_dir .. "/mine.res")
    resolution.reload()
    state.load()
end)

t.test("editing a queued render loads its settings and gives yours back", function()
    local queue         = require 'src.queue'
    local queue_edit    = require 'src.queue_edit'
    local queue_manager = require 'src.queue_manager'
    local menu          = require 'src.menu'
    local style         = state.opts.menu_path_display
    local source        = stub.tmp .. "/clip.mp4"
    local f             = assert(io.open(source, "w"))
    f:write("x")
    f:close()
    state.restore({})
    stub.props.path                = source
    stub.props["playlist-pos"]     = 0
    state.opts.menu_path_display   = "full"
    state.mark_in                  = 0

    local settings = { input_file = source, output_file = stub.tmp .. "/clip.mkv", final_name = "clip.mkv", mark_in = 2, mark_out = 5, quality = 20, video_encoder = "av1", preset = "6", tracks = "" }
    local job          = { settings = settings, runtime = {} }
    queue.jobs         = { job }
    queue.queue_paused = true

    queue_manager.show()
    stub.press("e")
    t.eq(state.ui_owner, "menu")
    t.eq(queue.editing, job)
    t.eq(state.opts.quality, 20)
    t.eq(state.mark_in, 2)
    t.eq(state.custom_output_name, stub.tmp .. "/clip.mkv")
    local text = stub.text()
    t.ok(text:find("Tachytome/Render Queue/clip.mkv", 1, true), text)
    t.ok(text:find("Save Changes", 1, true), text)

    queue_edit.cancel()
    t.eq(state.ui_owner, "queue")
    t.eq(queue.editing, nil)
    t.eq(state.opts.quality, 35)
    t.eq(state.mark_in, 0)

    stub.press("e")
    state.set("quality", 25)
    local copy   = require('src.build').copy_settings(settings)
    copy.quality = 25
    local edited = { settings = copy, runtime = {} }
    queue_edit.place(edited)
    t.eq(queue.jobs[1], edited)
    t.eq(state.opts.quality, 35)
    t.eq(state.ui_owner, "queue")

    stub.press("ESC")
    t.eq(no_bindings(), {})
    queue.jobs                   = {}
    queue.queue_paused           = false
    stub.props.path              = nil
    state.opts.menu_path_display = style
    menu.close()
    os.remove(source)
end)

t.test("key repeat is tachytome's while a view is open and mpv's after", function()
    local ui_input = require 'src.ui_input'
    stub.props["input-ar-delay"] = 200
    stub.props["input-ar-rate"]  = 40
    ui_input.show({ title = "Name" })
    t.eq(stub.props["input-ar-delay"], state.opts.key_repeat_delay)
    t.eq(stub.props["input-ar-rate"], state.opts.key_repeat_rate)
    stub.press("ESC")
    t.eq(stub.props["input-ar-delay"], 200)
    t.eq(stub.props["input-ar-rate"], 40)
end)

t.test("tracks picker takes typed tracks with no file loaded", function()
    local ui_tracks = require 'src.ui_tracks'
    stub.props["track-list"] = {}
    state.set("tracks", "keep none")
    ui_tracks.show()
    stub.press("ENTER")
    t.ok(stub.text():find("All mixes", 1, true), stub.text())
    stub.press("a")
    for c in ("1,2,5"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    t.eq(state.opts.tracks, "keep 1,2,5")
    t.ok(stub.text():find("not in file", 1, true), stub.text())
    stub.press("TAB")
    t.eq(state.opts.tracks, "keep 1,2")
    t.ok(stub.text():find("5", 1, true), stub.text())
    stub.press("TAB")
    t.eq(state.opts.tracks, "keep 1,2,5")
    stub.press("ENTER")
    stub.press("ESC")
    t.eq(no_bindings(), {})
    state.set("tracks", "")
end)

t.test("pack manager lists packs, updates on Enter and adds from a URL", function()
    local ui_packs = require 'src.ui_packs'
    local changed, closed = 0, 0
    ui_packs.show(function() changed = changed + 1 end, function() closed = closed + 1 end)
    t.ok(stub.text():find("tachytome", 1, true) and stub.text():find("comes with Tachytome", 1, true), stub.text())
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    t.eq(changed, 0)
    stub.press("a")
    t.eq(state.ui_owner, "input")
    type_text("nope")
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("ESC")
    t.eq(closed, 1)
    t.eq(no_bindings(), {})
end)

t.test("pack manager lists the missing tachytome pack and Enter installs it", function()
    local ui_packs = require 'src.ui_packs'
    local packs    = require 'src.packs'
    local pack     = packs.pack_dir(packs.bundled)
    os.execute("mv '" .. pack .. "' '" .. pack .. ".keep'")
    local ok, err = pcall(function()
        local changed = 0
        ui_packs.show(function() changed = changed + 1 end, function() end)
        t.ok(stub.text():find("not installed", 1, true), stub.text())
        stub.press("d")
        t.eq(state.ui_owner, "list")
        stub.press("ENTER")
        t.ok(packs.has_bundled(), "installed")
        t.eq(changed, 1)
        t.ok(stub.text():find("comes with Tachytome", 1, true), stub.text())
        stub.press("ESC")
    end)
    os.execute("rm -rf '" .. pack .. "' && mv '" .. pack .. ".keep' '" .. pack .. "'")
    assert(ok, err)
end)

t.test("update lists packs with updates and updates them when tachytome is up to date", function()
    local updater = require 'src.updater'
    local pack    = stub.config_home .. "/script-opts/tachytome/packs/tachytome"
    os.execute("cp -r '" .. pack .. "' '" .. pack .. ".keep'")
    local f = assert(io.open(pack .. "/tracks.trk", "w"))
    f:write("mine = keep 9\n")
    f:close()
    local replies = {
        { "rev-parse --show-prefix", "" },
        { "rev-list --max-parents=0 HEAD", "a1974fed6de20eb71163f9a423866a764e135054" },
        { "rev-parse --abbrev-ref HEAD", "HEAD" },
        { "remote get-url origin", "https://github.com/nnra6864/tachytome" },
        { "ls-remote", "x\trefs/tags/3.0.0\n" },
        { "releases/latest", '{"tag_name":"3.0.0"}' },
        { "fetch", "" },
        { "describe --tags", "3.0.0" },
        { "rev-list --count", "0" },
        { "show -s", "abc\nabc" }
    }
    local was = stub.subprocess
    stub.subprocess = function(args)
        local line = table.concat(args, " ")
        for _, r in ipairs(replies) do
            if line:find(r[1], 1, true) then return { status = 0, stdout = r[2], stderr = "" } end
        end
    end
    local reloaded, completed = 0, 0
    updater.on_packs = function() reloaded = reloaded + 1 end
    local ok, err = pcall(function()
        updater.run(function() completed = completed + 1 end)
        t.ok(stub.text():find("tracks.trk", 1, true), stub.text())
        stub.press("y")
        t.eq(completed, 1)
        t.eq(reloaded, 1)
        local g = assert(io.open(pack .. "/tracks.trk"))
        t.ok(not g:read("*a"):find("mine = keep 9", 1, true), "pack file updated")
        g:close()
    end)
    stub.subprocess = was
    updater.on_packs = nil
    os.execute("rm -rf '" .. pack .. "' && mv '" .. pack .. ".keep' '" .. pack .. "'")
    assert(ok, err)
end)

t.test("backspace works like esc outside inputs", function()
    local ui_list   = require 'src.ui_list'
    local ui_input  = require 'src.ui_input'
    local cancelled = false
    ui_list.show("Pick", { "alpha", "beta" }, nil, function() end, function() cancelled = true end)
    stub.press("/")
    stub.press("x")
    stub.press("BS")
    t.eq(state.ui_owner, "list")
    stub.press("ESC")
    stub.press("BS")
    t.ok(cancelled, "backspace cancels the list")
    t.eq(no_bindings(), {})

    local sent = nil
    ui_input.show({ title = "Name", text = "abc", on_submit = function(val) sent = val end })
    stub.press("BS")
    t.eq(state.ui_owner, "input")
    stub.press("ENTER")
    t.eq(sent, "ab")
    t.eq(no_bindings(), {})
end)

t.test("backspace goes back in the menu and closes it at the root", function()
    local menu = require 'src.menu'
    menu.open()
    stub.press("v")
    t.ok(stub.text():find("Lossless Cut", 1, true), stub.text())
    stub.press("BS")
    t.ok(stub.text():find("Mark In", 1, true), stub.text())
    stub.press("?")
    stub.press("BS")
    t.eq(state.ui_owner, "menu")
    t.ok(not stub.text():find("Help: press a key", 1, true), stub.text())
    stub.press("BS")
    t.eq(state.ui_owner, nil)
end)

t.test("Version in Settings and the Config Editor is a list, the editor sets it without updating", function()
    local ui_settings = require 'src.ui_settings'
    local actions     = require 'src.actions'
    local updater     = require 'src.updater'
    local was         = updater.versions
    updater.versions  = function(cb) cb({ "master", "latest", "2.0.0" }, nil, {}) end
    state.load()
    actions.select_configs(function() end, function() end)
    t.ok(stub.text():find("Version latest", 1, true), stub.text())
    stub.press("v")
    t.eq(state.ui_owner, "list")
    t.ok(stub.text():find("master", 1, true) < stub.text():find("latest", 1, true), stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, "configs")
    stub.press("ESC")
    local closed = 0
    ui_settings.show("tachytome", true, { version = actions.set_version }, function() closed = closed + 1 end)
    stub.press("/")
    for c in ("version"):gmatch(".") do stub.press(c) end
    stub.press("ENTER")
    t.eq(state.ui_owner, "list")
    stub.press("1")
    t.eq(state.ui_owner, "settings")
    t.ok(stub.text():find("master", 1, true), stub.text())
    stub.press("r")
    stub.press("ESC")
    t.eq(closed, 1)
    updater.versions = was
    state.load()
    t.eq(no_bindings(), {})
end)
