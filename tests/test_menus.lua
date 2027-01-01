local t        = ...
local menus    = require 'src.menus'
local state    = require 'src.state'
local warnings = require 'src.warnings'
require 'src.menu'

local dir = t.stub.config_home .. "/script-opts/tachytome"

local function write(name, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function warning_keys()
    local out = {}
    for _, w in ipairs(warnings.list()) do out[#out + 1] = w.key end
    return out
end

local function shape(rows)
    local out = {}
    for _, row in ipairs(rows) do
        if row.separator then
            out[#out + 1] = "-"
        else
            local text = table.concat(row.keys, ",") .. " " .. row.action
            if row.hidden then text = text .. " hidden" end
            if row.show then text = text .. " [" .. table.concat(row.show, " ") .. "]" end
            out[#out + 1] = text
            if row.rows then out[#out + 1] = shape(row.rows) end
        end
    end
    return out
end

local function tree(name)
    warnings.clear("menu")
    state.opts.selected_menu = name
    return shape(menus.active())
end

local function remove(name)
    os.remove(dir .. "/" .. name)
end

t.test("the builtin menus come first and default opens video and audio", function()
    menus.load()
    t.eq(menus.names()[1], "default")
    t.ok(menus.is_builtin("simple"), "simple is builtin")
    local rows = tree("default")
    t.eq(rows[9], "v video [quality fps resolution]")
    t.eq(rows[10][1], "e encoder")
    t.eq(rows[11], "a audio [audio_encoder audio_bitrate]")
    t.eq(warning_keys(), {})
end)

t.test("simple is default with the marks' shift keys, tracks and presets hidden", function()
    menus.load()
    local shown  = {}
    local hidden = {}
    for _, row in ipairs(tree("simple")) do
        if type(row) == "string" and row:find(" hidden", 1, true) then
            hidden[row] = true
        elseif type(row) == "string" and row ~= "-" then
            shown[#shown + 1] = row
        end
    end
    t.eq(shown, {
        "g goto", "i mark_in", "o mark_out",
        "v video [quality fps resolution]", "a audio [audio_encoder audio_bitrate]", "e effects",
        "p path", "t trash_source",
        "ENTER render", "r-q render_queue", "r-p render_pause", "y screenshot", "d trash_source_now",
        "s-s config_manager"
    })
    t.ok(hidden["T tracks hidden"], "hidden keys stay bound")
    t.ok(hidden["_ space_replacement hidden"] and hidden["S stats hidden"], "so do the ones default hides")
    t.ok(hidden["ESC close hidden"], "Esc closes without a row")
    t.ok(hidden["BS close hidden"], "Backspace closes too")
    t.eq(warning_keys(), {})
end)

t.test("a menu file patches its base block by block", function()
    write("mine.menu", table.concat({
        "base default",
        "",
        "tachytome {",
        "    d none",
        "    x extras {",
        "        s stats",
        "    }",
        "}",
        "",
        "video {",
        "    Q quality",
        "    a none",
        "    show fps",
        "}",
        "",
        "quick {",
        "    q quality",
        "}",
        ""
    }, "\n"))
    menus.load()
    t.eq(menus.own(), { "mine" })
    local rows  = tree("mine")
    local video = rows[9]
    t.eq(rows[8], "v video [fps]")
    t.eq(video[2], "Q quality")
    for _, row in ipairs(video) do t.ok(row ~= "a accurate_cut", "a unbound") end
    t.eq(rows[#rows - 1], "x extras")
    t.eq(rows[#rows], { "s stats" })
    remove("mine.menu")
end)

t.test("menus open other menus, loops and missing roots warn", function()
    write("own.menu", table.concat({
        "tachytome {",
        "    v video",
        "    l loop",
        "    hide h video",
        "}",
        "video {",
        "    q quality",
        "    b back",
        "}",
        "back {",
        "    v video",
        "    r render",
        "}",
        "loop {",
        "    l loop",
        "}",
        "quality {",
        "}",
        ""
    }, "\n"))
    write("empty.menu", "video {\n    q quality\n}\n")
    write("default.menu", "tachytome {\n}\n")
    menus.load()
    t.eq(warning_keys(), { "warn_menu_builtin_name" })
    local rows = tree("own")
    t.eq(rows[1], "v video")
    t.eq(rows[2], { "q quality", "b back", { "r render" } })
    t.eq(rows[3], "h video hidden")
    t.eq(warning_keys(), { "warn_menu_builtin_name", "warn_menu_action_name", "warn_menu_loop", "warn_menu_loop", "warn_menu_loop" })
    rows = tree("empty")
    t.eq(rows[1], "g goto")
    t.eq(warning_keys(), { "warn_menu_builtin_name", "warn_menu_no_root" })
    tree("gone")
    t.eq(warning_keys(), { "warn_menu_builtin_name", "warn_menu_undefined" })
    remove("own.menu")
    remove("empty.menu")
    remove("default.menu")
    menus.load()
    state.opts.selected_menu = "default"
    warnings.clear("menu")
end)

t.test("menu lines split and join", function()
    t.eq(menus.split("add hide x mark_in My In"), { seq = "x", action = "mark_in", label = "My In", add = true, hide = true, unbind = false, hide_seq = false })
    t.eq(menus.join(menus.split("hide s-i set_mark_in @menu_x Set")), "hide s-i set_mark_in @menu_x Set")
    t.eq(menus.split("x none label"), nil)
    t.eq(menus.split("-x goto"), nil)
    t.eq(menus.split_submenu("hide v video Clips {").label, "Clips")
    t.eq(menus.show_names("show a b"), { "a", "b" })
    t.eq(menus.name_error("simple"), "menus_builtin_name")
    t.eq(menus.name_error("my menu"), "menus_bad_name")
    t.eq(menus.name_error("mine"), nil)
end)

t.test("the 3.0.0 migration moves menus out of the configs", function()
    local step = require 'src.migrations.3_0_0'
    local function read(name)
        local f = io.open(dir .. "/" .. name, "r")
        if not f then return nil end
        local text = f:read("*a")
        f:close()
        return text
    end
    write("tachytome.conf", "configs=work,user,!off\n")
    write("work.conf", "quality=30\nmenu R render\n")
    write("off.conf", "menu X render\nmenu default {\n    g goto\n}\n")
    write("user.conf", table.concat({
        "# My menu",
        "menu mine {",
        "    base default",
        "    Q quality",
        "    d none",
        "    v-v video {",
        "        x none",
        "    }",
        "    n extras {",
        "        s stats",
        "    }",
        "}",
        "selected_menu=mine",
        ""
    }, "\n"))
    t.eq(step.detect(), true)
    local plan  = step.plan()
    local moved = {}
    for _, line in ipairs(plan.lines) do moved[line.key] = line.list end
    t.eq(moved.migrate_menu_files, { "user.conf: mine -> mine.menu", "off.conf: default -> old_default.menu" })
    t.eq(moved.migrate_menus_rebinds, { "user.menu: R render" })
    t.eq(moved.migrate_menus_dropped, { "off.conf: menu X render" })
    step.apply(plan)
    t.eq(read("mine.menu"), table.concat({
        "# My menu",
        "",
        "base default",
        "",
        "tachytome {",
        "    d none",
        "    v-v video",
        "    n extras {",
        "        s stats",
        "    }",
        "}",
        "",
        "video {",
        "    Q quality",
        "    x none",
        "}",
        ""
    }, "\n"))
    t.eq(read("old_default.menu"), "tachytome {\n    g goto\n}\n")
    t.eq(read("user.menu"), "base mine\n\ntachytome {\n    R render\n}\n")
    t.eq(read("user.conf"), "selected_menu=user\n")
    t.eq(read("work.conf"), "quality=30\n")
    t.eq(read("off.conf"), "")
    t.eq(step.detect(), false)
    local rows = tree("user")
    t.eq(rows[9], "v-v video [quality fps resolution]")
    t.eq(rows[10][2], "Q quality")
    local rebound = false
    for _, row in ipairs(rows) do
        if row == "R render" then rebound = true end
    end
    t.ok(rebound, "R rebinds render")
    for _, name in ipairs({ "mine.menu", "old_default.menu", "user.menu", "work.conf", "off.conf" }) do remove(name) end
    write("tachytome.conf", "")
    write("user.conf", "")
    menus.load()
    state.opts.selected_menu = "default"
    warnings.clear("menu")
end)

t.test("the 3.0.0 migration takes menus from a 2.0.0 tachytome.conf", function()
    local step = require 'src.migrations.3_0_0'
    write("tachytome.conf", "configs=default\nquality=20\nmenu mine {\n    g goto\n}\n")
    write("default.conf", "")
    write("user.conf", "")
    local plan  = step.plan()
    local moved = {}
    for _, line in ipairs(plan.lines) do moved[line.key] = line.list end
    t.eq(moved.migrate_menu_files, { "user.conf: mine -> mine.menu" })
    step.apply(plan)
    local f    = assert(io.open(dir .. "/user.conf", "r"))
    local text = f:read("*a")
    f:close()
    t.eq(text, "quality=20\n")
    t.ok(io.open(dir .. "/mine.menu", "r"), "mine.menu written")
    remove("mine.menu")
    write("tachytome.conf", "")
    write("user.conf", "")
    menus.load()
end)

local function type_text(text)
    for c in text:gmatch(".") do t.stub.press(c) end
end

local function read_file(name)
    local f = io.open(dir .. "/" .. name, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

t.test("the menu manager copies a menu and the editor adds, moves and saves", function()
    local ui_menus = require 'src.ui_menus'
    local changes  = 0
    local closed   = false
    ui_menus.show({ on_change = function() changes = changes + 1 end, on_cancel = function() closed = true end })
    t.eq(state.ui_owner, "list")
    t.ok(t.stub.text():find("simple", 1, true), t.stub.text())
    t.stub.press("e")
    t.eq(state.ui_owner, "list")
    t.stub.press("n")
    t.eq(state.ui_owner, "input")
    type_text("mine")
    t.stub.press("ENTER")
    t.eq(state.ui_owner, "menu_edit")
    t.eq(changes, 1)
    t.ok(read_file("mine.menu"):find("^tachytome {"), "copied without the header")
    t.ok(t.stub.text():find("main menu", 1, true), t.stub.text())

    t.stub.press("DOWN")
    t.stub.press("ENTER")
    t.ok(t.stub.text():find("Goto", 1, true) or t.stub.text():find("Go To", 1, true), t.stub.text())
    t.stub.press("DOWN")
    t.stub.press("a")
    t.eq(state.ui_owner, "list")
    t.stub.press("/")
    type_text("language")
    t.stub.press("ENTER")
    t.eq(state.ui_owner, "menu_edit")
    t.ok(t.stub.text():find("l -> Language", 1, true) or t.stub.text():find("-> Language", 1, true), t.stub.text())
    t.stub.press("J")
    t.stub.press("ENTER")
    t.stub.press("ENTER")
    t.eq(state.ui_owner, "input")
    t.stub.press("ctrl+u")
    type_text("L")
    t.stub.press("ENTER")
    t.eq(state.ui_owner, "menu_edit")
    t.stub.press("ESC")
    t.stub.press("s")
    t.eq(state.ui_owner, "list")
    t.eq(changes, 2)
    local text = read_file("mine.menu")
    t.ok(text:find("\n    i     mark_in\n    L     language\n", 1, true), text)

    t.stub.press("d")
    t.eq(state.ui_owner, "list")
    t.stub.press("DOWN")
    t.stub.press("DOWN")
    t.stub.press("d")
    t.eq(state.ui_owner, "dialog")
    t.stub.press("y")
    t.eq(read_file("mine.menu"), nil)
    t.eq(state.ui_owner, "list")
    t.stub.press("ESC")
    t.ok(closed, "closed")
    for _, ov in ipairs(t.stub.overlays) do ov:remove() end
    menus.load()
end)

t.test("menu docs keep untouched lines, rename menus and pick free keys", function()
    local menu_doc = require 'src.menu_doc'
    local lines    = { "# mine", "tachytome {", "  v video  # clips", "", "    x extras {", "        s stats", "    }", "}", "video {", "    q quality", "}" }
    local doc      = menu_doc.parse(lines)
    t.eq(menu_doc.lines(doc), lines)
    menu_doc.rename(doc, "video", "clips")
    menu_doc.set_base(doc, "default")
    local out = menu_doc.lines(doc)
    t.eq(out[2], "base default")
    t.eq(out[3], "")
    t.eq(out[5], "    v clips")
    t.eq(out[11], "clips {")
    menu_doc.set_base(doc, nil)
    t.eq(menu_doc.lines(doc)[2], "tachytome {")
    local root = menu_doc.block(doc, "tachytome")
    t.eq(menu_doc.free_key(root.children, { "Video", "video" }), "i")
    t.eq(menu_doc.free_key(root.children, { "Extras" }), "e")
    t.eq(menu_doc.seq(menu_doc.taken_by(root.children, "x-y")), "x")
    local block = menu_doc.parse({ "a {", "    g     goto", "    s-i   set_mark_in", "    x stats", "}" }).children[1]
    t.eq(menu_doc.entry_line(block.children, { seq = "q", action = "quality" }), "q     quality")
    t.eq(menu_doc.entry_line(block.children, { seq = "q", action = "quality", hide = true }), "hide q quality")
    menu_doc.add_block(doc, "new")
    t.eq(menu_doc.block_names(doc), { "tachytome", "clips", "new" })
end)

t.test("the menu editor changes a base's menu in the file and leaves untouched ones out", function()
    local ui_menu_edit = require 'src.ui_menu_edit'
    write("based.menu", "base default\n")
    menus.load()
    local saved = 0
    ui_menu_edit.show({ name = "based", on_save = function() saved = saved + 1 end })
    t.ok(t.stub.text():find("from default", 1, true), t.stub.text())
    t.stub.press("DOWN")
    t.stub.press("DOWN")
    t.stub.press("ENTER")
    t.stub.press("ESC")
    t.stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.eq(read_file("based.menu"), "base default\n")
    ui_menu_edit.show({ name = "based", on_save = function() saved = saved + 1 end })
    t.stub.press("/")
    type_text("video")
    t.stub.press("ENTER")
    t.stub.press("ENTER")
    t.stub.press("a")
    t.stub.press("/")
    type_text("stats")
    t.stub.press("ENTER")
    t.stub.press("s")
    t.eq(saved, 1)
    t.eq(state.ui_owner, nil)
    t.eq(read_file("based.menu"), "base default\n\nvideo {\n    s stats\n}\n")
    remove("based.menu")
    menus.load()
end)
