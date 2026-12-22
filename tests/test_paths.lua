local t      = ...
local paths = require 'src.paths'
local fmt   = require 'src.fmt'
local state = require 'src.state'

local home = os.getenv("HOME")

t.test("resolve_absolute_path", function()
    t.stub.props.path = "/videos/My Clip.mp4"
    local o = {}
    for k, v in pairs(state.opts) do o[k] = v end
    o.output_dir        = ""
    o.container         = "mkv"
    o.suffix            = " Remuxed"
    o.space_replacement = "_"
    t.eq(paths.resolve_absolute_path("", o), "/videos/My_Clip_Remuxed.mkv")
    t.eq(paths.resolve_absolute_path("", o, "mka"), "/videos/My_Clip_Remuxed.mka")
    t.eq(paths.resolve_absolute_path("out", o), "/videos/out.mkv")
    t.eq(paths.resolve_absolute_path("out.webm", o), "/videos/out.webm")
    t.eq(paths.resolve_absolute_path("name.notext", o), "/videos/name.notext.mkv")
    t.eq(paths.resolve_absolute_path("./rel", o), "/videos/rel.mkv")
    t.eq(paths.resolve_absolute_path("/abs/x.mkv", o), "/abs/x.mkv")
    t.eq(paths.resolve_absolute_path("~/x", o), home .. "/x.mkv")

    o.output_dir = "/renders"
    t.eq(paths.resolve_absolute_path("", o), "/renders/My_Clip.mkv")
    t.eq(paths.resolve_absolute_path("sub/name", o), "/renders/sub/name.mkv")
    t.eq(paths.resolve_absolute_path("dir/", o), "/renders/dir/My_Clip.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "/other/a b.mov", "mp4"), "/renders/a_b.mp4")
end)

t.test("URL sources", function()
    local o = {}
    for k, v in pairs(state.opts) do o[k] = v end
    o.output_dir        = ""
    o.container         = ""
    o.suffix            = " Remuxed"
    o.space_replacement = "_"
    local cwd = t.stub.root
    local url = "https://host/dav/My%20Clip.webm?token=a#t"
    t.ok(paths.is_url(url))
    t.ok(not paths.is_url("/videos/a.mkv"))
    t.ok(not paths.is_url("C:\\videos\\a.mkv"))
    t.eq(paths.resolve_absolute_path_for("", o, url), cwd .. "/My_Clip.webm")
    t.eq(paths.resolve_absolute_path_for("", o, url, nil, "My Clip.webm"), cwd .. "/My_Clip.webm")
    t.eq(paths.resolve_absolute_path_for("", o, url, "mkv", "Vol. 2: A/B"), cwd .. "/Vol._2_AB.mkv")
    t.eq(paths.resolve_absolute_path_for("./x", o, url), cwd .. "/x.webm")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/watch?v=1", nil, "Talk"), cwd .. "/Talk.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/a%2F..%2F..%2Fb%3A.mkv"), cwd .. "/a....b.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/v/%2F"), cwd .. "/v.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/%2F/"), cwd .. "/host.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/con.mp4"), cwd .. "/_con.mp4")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/x", "mkv", "LPT1 . Talk"), cwd .. "/_LPT1_._Talk.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "https://host/x", "mkv", "Console"), cwd .. "/Console.mkv")
    t.eq(paths.resolve_absolute_path_for("", o, "appending:///cache/1a2b-x.mp4.part", "mkv", "My Talk.mp4"), cwd .. "/My_Talk.mkv")
    o.output_dir = "/renders"
    t.eq(paths.resolve_absolute_path_for("", o, url), "/renders/My_Clip.webm")
    t.eq(paths.resolve_absolute_path_for("", o, "/cache/204aafd5-talk.mp4", nil, "talk.mp4"), "/renders/talk.mp4")
    t.stub.props.path                 = "/cache/204aafd5-talk.mp4"
    t.stub.props["force-media-title"] = "talk.mp4"
    t.eq(paths.resolve_absolute_path("", o, "mkv"), "/renders/talk.mkv")
    t.stub.props["force-media-title"] = ""
    t.eq(paths.resolve_absolute_path("", o, "mkv"), "/renders/204aafd5-talk.mkv")
    t.stub.props["force-media-title"] = nil
    t.eq(paths.display_path(cwd .. "/a.mkv", url, true), "./a.mkv")
end)

t.test("display_path", function()
    t.eq(paths.display_path("/videos/a/b.mkv", "/videos/My Clip.mp4"), "./a/b.mkv")
    t.eq(paths.display_path(home .. "/x.mkv"), "~/x.mkv")
    t.eq(paths.display_path("/elsewhere/x.mkv"), "/els/x.mkv")
end)

t.test("shorten_dirs", function()
    t.eq(paths.shorten_dirs("~/Videos/tachytome/test.mkv", 0), "~/Videos/tachytome/test.mkv")
    t.eq(paths.shorten_dirs("~/Videos/tachytome/test.mkv", 2), "~/Vi/ta/test.mkv")
    t.eq(paths.shorten_dirs("~/Videos/tachytome/test.mkv", 1), "~/V/t/test.mkv")
    t.eq(paths.shorten_dirs("./Repo/Funny/test.mkv", 1), "./R/F/test.mkv")
    t.eq(paths.shorten_dirs("/home/.config/mpv/test.mkv", 2), "/ho/.co/mp/test.mkv")
    t.eq(paths.shorten_dirs("../Čačak/ćevap/test.mkv", 2), "../Ča/će/test.mkv")
    t.eq(paths.shorten_dirs("test.mkv", 1), "test.mkv")
    t.eq(paths.shorten_dirs("~/Videos/tachytome/", 1), "~/V/tachytome/")
    t.eq(paths.shorten_dirs("/a\\bcd/test.mkv", 1), "/a/test.mkv")
    t.eq(paths.shorten_dirs("C:\\Users\\Videos\\test.mkv", 1, true), "C:\\U\\V\\test.mkv")
end)

t.test("display_path follows file_path_display unless full", function()
    local path   = home .. "/Videos/x.mkv"
    local style  = state.opts.file_path_display
    local length = state.opts.file_path_dir_length
    t.eq(paths.display_path(path), "~/Vid/x.mkv")
    state.opts.file_path_display    = "short"
    state.opts.file_path_dir_length = 1
    t.eq(paths.display_path(path), "~/V/x.mkv")
    state.opts.file_path_dir_length = 2
    t.eq(paths.display_path(path), "~/Vi/x.mkv")
    state.opts.file_path_dir_length = 1
    t.eq(paths.display_path(path, nil, true), "~/Videos/x.mkv")
    state.opts.file_path_display = "absolute"
    t.eq(paths.display_path(path), path)
    t.eq(paths.display_path(path, path), path)
    state.opts.file_path_display = "last"
    t.eq(paths.display_path(path), "x.mkv")
    t.eq(paths.display_path(home .. "/Videos/"), "Videos")
    state.opts.file_path_display = "full"
    t.eq(paths.display_path(path), "~/Videos/x.mkv")
    state.opts.file_path_display    = style
    state.opts.file_path_dir_length = length
end)

t.test("the path displays take their words, the lengths a number", function()
    local options = require 'src.options'
    for _, val in ipairs({ "absolute", "full", "short", "last" }) do t.ok(options.valid("file_path_display", val), val) end
    t.ok(not options.valid("file_path_display", "3"), "a number is the length's")
    t.ok(not options.valid("menu_path_display", "absolute"), "menus have no absolute")
    t.ok(options.valid("menu_path_dir_length", "3"), "length")
    t.ok(not options.valid("file_path_dir_length", "0"), "no empty folders")
end)

t.test("formatting", function()
    t.eq(fmt.format_bytes(0), "0B")
    t.eq(fmt.format_bytes(1536), "1.50KB")
    t.eq(fmt.format_bytes(-1048576), "-1.00MB")
    t.eq(fmt.format_time(3725.5), "01:02:05.500")
    t.eq(fmt.format_duration(3725.5), "01:02:05")
    t.eq(fmt.text_len("ćevap"), 5)
end)

t.test("same_path compares absolute normalized paths", function()
    local cwd = (require 'mp.utils').getcwd()
    t.ok(paths.same_path("clip.mkv", cwd .. "/clip.mkv"))
    t.ok(paths.same_path("./clip.mkv", cwd .. "/clip.mkv"))
    t.ok(paths.same_path("./clip.mkv", "clip.mkv"))
    t.ok(paths.same_path("sub/../clip.mkv", cwd .. "/clip.mkv"))
    t.ok(paths.same_path("/a/b/../c.mkv", "/a/./c.mkv"))
    t.ok(paths.same_path("/a//c.mkv", "/a/c.mkv"))
    t.ok(not paths.same_path("clip.mkv", "other.mkv"))
    t.ok(not paths.same_path("/a/b/c.mkv", "/a/c.mkv"))
    t.ok(not paths.same_path(nil, "a"))
    t.ok(paths.same_path("https://h/a//b", "https://h/a/b"))
    t.ok(not paths.same_path("https://h/a/../b", "https://h/b"))
end)

t.test("relative paths become absolute, URLs and absolute paths stay", function()
    local cwd = (require 'mp.utils').getcwd()
    t.eq(paths.absolute("v.mkv"), cwd .. "/v.mkv")
    t.eq(paths.absolute("./sub/v.mkv"), cwd .. "/sub/v.mkv")
    t.eq(paths.absolute(".\\v.mkv"), cwd .. "/v.mkv")
    for _, path in ipairs({ "/a/v.mkv", "C:\\v.mkv", "d:/v.mkv", "\\\\nas\\share\\v.mkv", "https://h/v.mkv", "appending://v.mkv", "-", "" }) do
        t.eq(paths.absolute(path), path)
    end
    t.eq(paths.absolute(nil), nil)
    t.stub.props["working-directory"] = "/videos"
    local got                         = paths.absolute("v.mkv")
    t.stub.props["working-directory"] = nil
    t.eq(got, "/videos/v.mkv")
end)

t.test("a relative file renders with absolute input and output and shows short", function()
    local actions = require 'src.actions'
    local render  = require 'src.render'
    local state   = require 'src.state'
    local was     = { start = render.start, path = t.stub.props.path, dir = state.opts.output_dir }
    local got
    render.start                      = function(settings) got = settings end
    t.stub.props["working-directory"] = "/videos"
    t.stub.props.path                 = "sub/v.mkv"
    state.opts.output_dir             = ""
    local ok, err                     = pcall(function()
        actions.start_render()
        t.eq(got.input_file, "/videos/sub/v.mkv")
        t.eq(got.output_file:match("^/videos/sub/v[^/]*%.mkv$") and true, true, got.output_file)
        t.eq(paths.display_path("/videos/sub/out.mkv", "sub/v.mkv"), "./out.mkv")
        state.opts.output_dir = "out"
        t.eq(paths.resolve_absolute_path("", state.opts), "/videos/out/v.mkv")
    end)
    render.start, t.stub.props.path, state.opts.output_dir = was.start, was.path, was.dir
    t.stub.props["working-directory"] = nil
    assert(ok, err)
end)
