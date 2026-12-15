local t     = ...
local stub  = t.stub
local state = require 'src.state'
local docs  = require 'src.docs'
local help  = require 'src.help'
local menu  = require 'src.menu'
local menus = require 'src.menus'

local sample = table.concat({
    "# Page",
    "",
    "Intro with a [link](other.md#x) and **bold**.<br>Second line.",
    "",
    "## Keys",
    "",
    "| Key   | Does                  |",
    "|-------|-----------------------|",
    "| `a`   | Adds<br>one more line |",
    "| `d`   |                       |",
    "",
    "```",
    "# not a heading",
    "```",
    "",
    "### Sub",
    "",
    "- In the section",
    "",
    "## Next",
    "",
    "Outside"
}, "\n")

t.test("a page reads as plain lines, an anchor picks its section", function()
    local lines, title = docs.lines(sample, "keys")
    t.eq(title, "Keys")
    t.eq(lines, { "Keys", "", "Key · Does", "a · Adds", "  one more line", "d", "", "  # not a heading", "", "Sub", "", "- In the section" })
    local all = docs.lines(sample, "nope")
    t.eq(all[1], "Page")
    t.eq(all[3], "Intro with a link and bold.")
    t.eq(all[4], "Second line.")
    t.eq(all[#all], "Outside")
    t.eq(docs.slug("Closed mpv mid render?"), "closed-mpv-mid-render")
end)

t.test("actions point at the first link of their row in the Actions table", function()
    local actions = docs.actions(table.concat({
        "## Actions",
        "| Action                | Does               |",
        "|-----------------------|--------------------|",
        "| `fps`, `quality`      | [Video](video.md). |",
        "| `combine_audio`       | [Mix](#combine).   |",
        "| `mark_in`             | Marks in.          |",
        "## Other",
        "| `close`               | [X](x.md)          |"
    }, "\n"))
    t.eq(actions, { fps = "video.md", quality = "video.md", combine_audio = "menus.md#combine", mark_in = "menus.md#actions" })
end)

t.test("every menu action has a row in the wiki's Actions table", function()
    local rows = docs.actions(docs.page("menus.md"))
    for _, name in ipairs(menus.action_list) do t.ok(rows[name], name) end
    t.eq(help.action("resolution"), "resolution.md")
    t.eq(help.action("help"), "interface.md#help")
    t.eq(help.submenu("audio"), "video-audio.md#audio")
    t.eq(help.submenu("mine"), "menu.md#mine")
end)

t.test("docs URLs follow the remote at the installed commit, the site at the version without git", function()
    local ver = require 'src.version'
    t.eq(help.url({ url = "https://git.nnstdios.com/nnra6864/tachytome", sha = "abc" }, "en", "tracks.md#chain"),
        "https://git.nnstdios.com/nnra6864/tachytome/src/commit/abc/wiki/en/tracks.md#chain")
    t.eq(help.url({ url = "git@github.com:me/tachytome.git", sha = "abc" }, "sr", "options.md"),
        "https://github.com/me/tachytome/blob/abc/wiki/sr/options.md")
    t.eq(help.url({ url = "https://gitlab.com/me/tachytome.git", sha = "abc" }, "en", "options.md"),
        "https://gitlab.com/me/tachytome/-/blob/abc/wiki/en/options.md")
    t.eq(help.url({ url = "https://github.com/nnra6864/tachytome.git", sha = "abc", ref = "3.0.0" }, "sr", "tracks.md#tracks-list"),
        "https://wiki.tachytome.nnstdios.com/3.0.0/sr/tracks/#tracks-list")
    t.eq(help.url({ url = "git@git.nnstdios.com:nnra6864/tachytome.git", sha = "abc", ref = "master" }, "en", "index.md"),
        "https://wiki.tachytome.nnstdios.com/master/en/")
    t.eq(help.url({ url = "https://github.com/nnra6864/tachytome", sha = "abc", ref = "dev" }, "en", "options.md"),
        "https://github.com/nnra6864/tachytome/blob/abc/wiki/en/options.md")
    t.eq(help.url({ url = "https://github.com/me/tachytome", sha = "abc", ref = "master" }, "en", "options.md"),
        "https://github.com/me/tachytome/blob/abc/wiki/en/options.md")
    t.eq(help.url(nil, "en", "go-to.md"), "https://wiki.tachytome.nnstdios.com/" .. ver.current .. "/en/go-to/")
end)

t.test("screens find their page, lists and dialogs use the screen under them", function()
    t.eq(help.screen({ { owner = "tracks" } }), "tracks.md#tracks-list")
    t.eq(help.screen({ { owner = "tracks" }, { owner = "list" } }), "tracks.md#tracks-list")
    t.eq(help.screen({ { owner = "tracks" }, { owner = "input" } }), nil)
    t.eq(help.screen({ { owner = "list" } }), nil)
    t.eq(help.screen({ { owner = "list", help = "packs.md" } }), "packs.md")
end)

local function last_line()
    local lines = {}
    for line in stub.text():gmatch("[^\n]+") do lines[#lines + 1] = line end
    return lines[#lines]
end

t.test("the ? help hint shows until ? is used, show and hide override it", function()
    local platform = require 'src.platform'
    local mode     = state.opts.help_hint
    local path     = platform.get_state_dir() .. "/help_used"
    os.remove(path)
    menu.open()
    t.eq(last_line(), "? help")
    stub.press("?")
    t.ok(platform.file_exists(path), "used is saved")
    stub.press("ESC")
    t.ok(last_line() ~= "? help", stub.text())
    state.opts.help_hint = "show"
    menu.refresh()
    t.eq(last_line(), "? help")
    state.opts.help_hint = "hide"
    menu.refresh()
    t.ok(last_line() ~= "? help", stub.text())
    state.opts.help_hint = mode
    menu.close()
end)

local function with_viewer(viewer, fn)
    local conf   = require 'src.conf'
    local was    = state.opts.help_viewer
    local hint   = state.opts.help_hint
    local origin = conf.origin
    conf.origin            = function() return "test" end
    state.opts.help_viewer = viewer
    local ok, err = pcall(fn)
    conf.origin            = origin
    state.opts.help_viewer = was
    state.opts.help_hint   = hint
    if menu then menu.close() end
    while state.ui_owner do stub.press("ESC") end
    assert(ok, err)
end

t.test("? then a key in the menu shows that item's docs, Esc cancels", function()
    with_viewer("mpv", function()
        menu.open()
        stub.press("?")
        t.ok(stub.text():find("Help: press a key", 1, true), stub.text())
        stub.press("ESC")
        t.eq(state.ui_owner, "menu")
        t.ok(not stub.text():find("Help: press a key", 1, true), stub.text())

        stub.press("?")
        stub.press("v")
        t.eq(state.ui_owner, "log")
        t.ok(stub.text():find("Quality", 1, true), stub.text())
        stub.press("ESC")
        t.eq(state.ui_owner, "menu")

        stub.press("v")
        stub.press("?")
        t.ok(stub.text():find("Help: press a key", 1, true), stub.text())
        stub.press("r")
        t.eq(state.ui_owner, "log")
        t.ok(stub.text():find("Resolution List", 1, true), stub.text())
        stub.press("ESC")
        t.eq(state.ui_owner, "menu")
        t.ok(stub.text():find("Video", 1, true), stub.text())
    end)
end)

t.test("? in a screen opens its page in the browser", function()
    local opened = nil
    stub.subprocess = function(args)
        if args[1] == "git" then return { status = 128, stdout = "", stderr = "" } end
        if args[1] == "xdg-open" then
            opened = args[2]
            return { status = 0, stdout = "", stderr = "" }
        end
    end
    with_viewer("browser", function()
        local ui_tracks = require 'src.ui_tracks'
        state.load()
        state.opts.help_hint = "show"
        ui_tracks.show(function() end)
        t.eq(last_line(), "? help")
        stub.press("?")
        t.ok(opened and opened:find("/en/tracks/#tracks-list", 1, true), tostring(opened))
        t.eq(state.ui_owner, "tracks")
    end)
    stub.subprocess = nil
end)

t.test("docs fall back to the next link when a page isn't there", function()
    local ver = require 'src.version'
    t.eq(help.urls(nil, "en", "go-to.md"), {
        "https://wiki.tachytome.nnstdios.com/" .. ver.current .. "/en/go-to/",
        "https://github.com/nnra6864/tachytome/blob/" .. ver.current .. "/wiki/en/go-to.md",
        "https://wiki.tachytome.nnstdios.com/master/en/go-to/"
    })
    t.eq(help.urls({ url = "https://git.example.com/me/tachytome", sha = "abc", ref = "dev" }, "en", "options.md"), {
        "https://git.example.com/me/tachytome/src/commit/abc/wiki/en/options.md",
        "https://git.example.com/me/tachytome/-/blob/abc/wiki/en/options.md",
        "https://git.example.com/me/tachytome/tree/wiki/en/options.md?id=abc",
        "https://git.example.com/me/tachytome/src/branch/dev/wiki/en/options.md",
        "https://git.example.com/me/tachytome/-/blob/dev/wiki/en/options.md",
        "https://git.example.com/me/tachytome/tree/wiki/en/options.md?h=dev",
        "https://wiki.tachytome.nnstdios.com/master/en/options/"
    })
    t.eq(help.urls({ url = "git@gitlab.com:me/tachytome.git", sha = "abc", ref = "1.2.3" }, "en", "tracks.md#chain"), {
        "https://gitlab.com/me/tachytome/-/blob/abc/wiki/en/tracks.md#chain",
        "https://gitlab.com/me/tachytome/-/blob/1.2.3/wiki/en/tracks.md#chain",
        "https://wiki.tachytome.nnstdios.com/master/en/tracks/#chain"
    })
    t.eq(help.urls({ url = "https://codeberg.org/me/tachytome", sha = "abc", ref = "1.2.3" }, "en", "index.md")[2],
        "https://codeberg.org/me/tachytome/src/tag/1.2.3/wiki/en/index.md")

    local opened, checked = nil, {}
    stub.subprocess = function(args)
        if args[1] == "git" then return { status = 128, stdout = "", stderr = "" } end
        if args[1] == "curl" then
            checked[#checked + 1] = args[#args]
            return { status = args[#args]:find("github.com", 1, true) and 0 or 22, stdout = "", stderr = "" }
        end
        if args[1] == "xdg-open" then
            opened = args[2]
            return { status = 0, stdout = "", stderr = "" }
        end
    end
    with_viewer("browser", function() help.open("go-to.md") end)
    stub.subprocess = nil
    t.eq(#checked, 2)
    t.eq(opened, "https://github.com/nnra6864/tachytome/blob/" .. ver.current .. "/wiki/en/go-to.md")
end)

t.test("in Serbian the mpv viewer opens the section by its English anchor", function()
    local lang = require 'src.lang'
    local was  = state.opts.language
    state.override("language", "sr-Latn")
    lang.load()
    with_viewer("mpv", function()
        help.open("tracks.md#tracks-list")
        t.eq(state.ui_owner, "log")
        t.ok(stub.text():find("Lista Trake", 1, true), stub.text())
        t.ok(not stub.text():find("<a id", 1, true), stub.text())
    end)
    state.override("language", was)
    lang.load()
end)

t.test("the first ? asks where to open the docs and saves the pick", function()
    local conf       = require 'src.conf'
    local file_lines = require 'src.file_lines'
    local path       = conf.main_path()
    local before     = file_lines.read_text(path) or ""
    state.load()
    t.ok(help.undecided(), "nothing picked yet")
    help.open("tracks.md#tracks-list")
    t.eq(state.ui_owner, "dialog")
    t.ok(stub.text():find("Open the docs in", 1, true), stub.text())
    stub.press("ESC")
    t.eq(state.ui_owner, nil)
    t.ok(help.undecided(), "cancel asks again")
    help.open("tracks.md#tracks-list")
    stub.press("2")
    t.eq(state.ui_owner, "log")
    t.eq(state.opts.help_viewer, "mpv")
    t.ok(not help.undecided(), "asked once")
    local text = file_lines.read_text(path) or ""
    t.ok(text:find("help_viewer=mpv", 1, true), text)
    stub.press("ESC")
    file_lines.write_text(path, before)
    state.load()
end)
