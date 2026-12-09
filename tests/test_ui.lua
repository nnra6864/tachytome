local t     = ...
local ui    = require 'src.ui'
local state = require 'src.state'

t.test("header joins the parts of a title", function()
    local was = state.opts.menu_path_separator
    state.opts.menu_path_separator = "/"
    t.eq(ui.header("Video"), "Video")
    t.eq(ui.header({ "Video" }), "Video")
    t.eq(ui.header({ "Video", "Resolution", "Presets" }), "Video / Resolution / Presets")
    state.opts.menu_path_separator = ">"
    t.eq(ui.header({ "a", "b" }), "a > b")
    state.opts.menu_path_separator = was
end)

t.test("sub adds parts without changing the title", function()
    local title = { "a" }
    t.eq(ui.sub(title, "b", "c"), { "a", "b", "c" })
    t.eq(ui.sub("a", "b", nil), { "a", "b" })
    t.eq(title, { "a" })
end)
