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
    t.eq(rows[7], "v video [quality fps resolution]")
    t.eq(rows[8][1], "e encoder")
    t.eq(rows[9], "a audio [audio_encoder audio_bitrate]")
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
    local video = rows[8]
    t.eq(rows[7], "v video [fps]")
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
    t.eq(rows[7], "v-v video [quality fps resolution]")
    t.eq(rows[8][2], "Q quality")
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
