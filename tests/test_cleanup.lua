local t          = ...
local stub       = t.stub
local conf       = require 'src.conf'
local cleanup    = require 'src.cleanup'
local file_lines = require 'src.file_lines'
local menu       = require 'src.menu'
local platform   = require 'src.platform'
local state      = require 'src.state'

local dir = platform.get_conf_dir()

local function with_configs(files, fn)
    platform.ensure_dir(dir)
    os.execute("rm -f '" .. dir .. "'/*.conf")
    for name, text in pairs(files) do file_lines.write_text(dir .. "/" .. name, text) end
    state.load()
    local ok, err = pcall(fn)
    while state.ui_owner do stub.press("ESC") end
    os.execute("rm -f '" .. dir .. "'/*.conf")
    os.remove(cleanup.record)
    state.load()
    assert(ok, err)
end

local function read(name)
    return file_lines.read_text(dir .. "/" .. name)
end

t.test("the menu offers to remove config lines that do nothing, and only those go", function()
    with_configs({
        ["tachytome.conf"] = "configs=gone,work,user\nfps=30\n",
        ["work.conf"]      = "# mine\nquality=30\n\nnope=1\n\nsuffix= x\nwhat is this\n",
        ["user.conf"]      = "video_encoder=h264\nquality=60\nlossless_cut=maybe\nmenu a {\n    r render\n    menu b {\n    }\n}\ntips=no\n"
    }, function()
        menu.open()
        t.eq(state.ui_owner, "dialog")
        for _, text in ipairs({ "nope", "what is this", "lossless_cut", "'gone'", "lines 4-8", "'60'" }) do t.ok(stub.text():find(text, 1, true), text .. " in " .. stub.text()) end
        stub.press("1")
        t.eq(state.ui_owner, "menu")
        t.eq(conf.fixes(), {})
        t.eq(read("tachytome.conf"), "configs=work,user\n")
        t.eq(read("work.conf"), "# mine\nquality=30\n\nsuffix= x\n")
        t.eq(read("user.conf"), "video_encoder=h264\ntips=no\n")
        t.eq(state.opts.tips, false)
    end)
end)

t.test("a missing config's path is shortened like the others", function()
    local getenv = os.getenv
    os.getenv    = function(name)
        if name == "HOME" or name == "USERPROFILE" then return stub.config_home end
        return getenv(name)
    end
    local ok, err = pcall(with_configs, { ["tachytome.conf"] = "configs=absent,user\n", ["user.conf"] = "" }, function()
        menu.open()
        t.ok(stub.text():find("not found at ~/[^\n]*absent%.conf"), stub.text())
    end)
    os.getenv = getenv
    assert(ok, err)
end)

t.test("keeping the lines asks once per mpv, new ones ask again", function()
    with_configs({ ["user.conf"] = "keep_me=1\n" }, function()
        menu.open()
        stub.press("n")
        t.eq(state.ui_owner, "menu")
        menu.close()
        menu.open()
        t.eq(state.ui_owner, "menu")
        menu.close()
        t.eq(read("user.conf"), "keep_me=1\n")
        file_lines.write_text(dir .. "/user.conf", "keep_me=1\nother=1\n")
        state.load()
        menu.open()
        t.eq(state.ui_owner, "dialog")
        stub.press("3")
        t.ok(file_lines.read_text(cleanup.record):find("other=1", 1, true), "remembered")
    end)
end)

t.test("a file that changed since it was read is left alone", function()
    with_configs({ ["user.conf"] = "stale=1\nfps=30\n" }, function()
        local list = conf.fixes()
        file_lines.write_text(dir .. "/user.conf", "fps=30\nstale=1\n")
        t.eq(conf.remove_invalid(list), false)
        t.eq(read("user.conf"), "fps=30\nstale=1\n")
    end)
end)

t.test("a menu block that never closes isn't offered, script-opts neither", function()
    with_configs({ ["user.conf"] = "menu a {\n    r render\nfps=30\n" }, function()
        t.eq(conf.fixes(), {})
    end)
end)
