local t     = ...
local ui    = require 'src.ui'
local state = require 'src.state'

t.test("header joins the parts of a title in the menu path display", function()
    local was    = state.opts.menu_path_separator
    local style  = state.opts.menu_path_display
    local length = state.opts.menu_path_dir_length
    state.opts.menu_path_separator  = "/"
    state.opts.menu_path_display    = "short"
    state.opts.menu_path_dir_length = 3
    t.eq(ui.header("Resolution"), "Resolution")
    t.eq(ui.header({ "Resolution" }), "Resolution")
    t.eq(ui.header({ "Video", "Resolution", "Presets" }), "Vid/Res/Presets")
    t.eq(ui.header({ "Ćuprija", ".hidden", "b" }), "Ćup/.hid/b")
    state.opts.menu_path_dir_length = 1
    t.eq(ui.header({ "Video", "Presets" }), "V/Presets")
    state.opts.menu_path_display = "last"
    t.eq(ui.header({ "Video", "Resolution" }), "Resolution")
    state.opts.menu_path_display   = "full"
    state.opts.menu_path_separator = " > "
    t.eq(ui.header({ "Video", "Presets" }), "Video > Presets")
    state.opts.menu_path_separator  = was
    state.opts.menu_path_display    = style
    state.opts.menu_path_dir_length = length
end)

t.test("the migration dialog lists every item on its own line", function()
    local ui_migrate = require 'src.ui_migrate'
    local list       = {}
    for i = 1, 9 do list[i] = "opt" .. i end
    local lines = ui_migrate.describe({ lines = { { key = "migrate_intro" }, { key = "migrate_options", list = list } } })
    t.eq(#lines, 11)
    t.eq(lines[2], "Options kept:")
    t.eq(lines[3], "  opt1")
    t.eq(lines[11], "  opt9")
end)

t.test("a view's path is the menu it came from and the views under it", function()
    local view = require 'src.view'
    local root = view.root
    view.root  = function() return { "Tachytome", "Video" } end
    local first, second = view.new("a"), view.new("b")
    view.push(first)
    t.eq(first:path("Resolution"), { "Tachytome", "Video", "Resolution" })
    view.push(second)
    t.eq(second:path({ "Presets", "Manage" }), { "Tachytome", "Video", "Resolution", "Presets", "Manage" })
    second:close()
    t.eq(first:path("Resolution"), { "Tachytome", "Video", "Resolution" })
    first:close()
    view.root = root
end)

t.test("headers show the way through the menu", function()
    local menu  = require 'src.menu'
    local stub  = t.stub
    local style = state.opts.menu_path_display
    state.opts.menu_path_display = "full"

    local function header(...)
        menu.open()
        for _, key in ipairs({ ... }) do stub.press(key) end
        local text = stub.text()
        while state.ui_owner and state.ui_owner ~= "menu" do stub.press("ESC") end
        menu.close()
        return text
    end

    t.ok(header("v"):find("< Tachytome/Video >", 1, true), "submenu")
    t.ok(header("v", "r"):find("Tachytome/Video/Resolution", 1, true), "a list from a submenu")
    t.ok(header("v", "r", "p"):find("Tachytome/Video/Resolution/Presets", 1, true), "a list from a list")
    t.ok(header("v", "r", "p", "m"):find("Tachytome/Video/Resolution/Presets/Manage", 1, true), "three deep")
    t.ok(header("v", "q"):find("Tachytome/Video/Quality > ", 1, true), "an input")
    t.ok(header("p"):find("Tachytome/Path > ", 1, true), "back at the root")
    t.eq(state.ui_owner, nil)
    state.opts.menu_path_display = style
end)

t.test("key hints group moving, main keys, changes, sharing and other screens on their own lines", function()
    local text  = ui.tooltip({ { "Shift+Up/Down", "move" }, { "t", "translate" }, { "p", "packs" }, { "l", "language" }, { "d", "delete" }, { "i", "import" }, { "Enter", "edit" }, { "e", "export" }, { "n", "new" }, { "/", "search" }, { "Esc", "cancel" } })
    local lines = {}
    for line in (text:gsub("{[^}]*}", ""):gsub("\\h\\h", ", ") .. "\\N"):gmatch("(.-)\\N") do
        if line:find(" ", 1, true) then lines[#lines + 1] = line end
    end
    t.eq(lines, { "Shift+Up/Down move, / search", "Enter edit, Esc cancel", "n new, d delete", "e export, i import", "l language, p packs, t translate" })
end)
