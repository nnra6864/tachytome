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

t.test("display_path", function()
    t.eq(paths.display_path("/videos/a/b.mkv", "/videos/My Clip.mp4"), "./a/b.mkv")
    t.eq(paths.display_path(home .. "/x.mkv"), "~/x.mkv")
    t.eq(paths.display_path("/elsewhere/x.mkv"), "/elsewhere/x.mkv")
end)

t.test("formatting", function()
    t.eq(fmt.format_bytes(0), "0B")
    t.eq(fmt.format_bytes(1536), "1.50KB")
    t.eq(fmt.format_bytes(-1048576), "-1.00MB")
    t.eq(fmt.format_time(3725.5), "01:02:05.500")
    t.eq(fmt.format_duration(3725.5), "01:02:05")
    t.eq(fmt.text_len("ćevap"), 5)
end)
