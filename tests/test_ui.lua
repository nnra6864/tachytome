local t     = ...
local ui    = require 'src.ui'
local state = require 'src.state'

t.test("header joins the parts of a title, all but the last cut short", function()
    local was    = state.opts.menu_path_separator
    local length = state.opts.menu_path_dir_length
    state.opts.menu_path_separator  = "/"
    state.opts.menu_path_dir_length = 3
    t.eq(ui.header("Resolution"), "Resolution")
    t.eq(ui.header({ "Resolution" }), "Resolution")
    t.eq(ui.header({ "Video", "Resolution", "Presets" }), "Vid/Res/Presets")
    t.eq(ui.header({ "Ćuprija", ".hidden", "b" }), "Ćup/.hid/b")
    state.opts.menu_path_dir_length = 0
    state.opts.menu_path_separator  = " > "
    t.eq(ui.header({ "Video", "Presets" }), "Video > Presets")
    state.opts.menu_path_separator  = was
    state.opts.menu_path_dir_length = length
end)

t.test("sub adds parts without changing the title", function()
    local title = { "a" }
    t.eq(ui.sub(title, "b", "c"), { "a", "b", "c" })
    t.eq(ui.sub("a", "b", nil), { "a", "b" })
    t.eq(title, { "a" })
end)
