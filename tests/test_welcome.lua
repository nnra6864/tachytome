local t        = ...
local stub     = t.stub
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local welcome  = require 'src.welcome'

local path = utils.join_path(platform.get_state_dir(), "welcomed")

local function clear_osd()
    for _, ov in ipairs(stub.overlays) do ov:remove() end
end

t.test("the first file shows the menu key once, the key mpv has bound", function()
    os.remove(path)
    stub.props["input-bindings"] = {
        { key = "t", cmd = "nonscalable script-binding tachytome/menu", priority = 0 },
        { key = "x", cmd = "script-binding tachytome/menu", priority = 10 },
        { key = "y", cmd = "script-binding other/menu", priority = 20 }
    }
    welcome.file_loaded()
    t.ok(stub.text():find("Press x for Tachytome", 1, true), stub.text())
    clear_osd()
    t.ok(platform.file_exists(path), "shown once")
    stub.props["input-bindings"] = nil
    os.remove(path)
end)

t.test("an unbound menu shows no hint and asks again later", function()
    os.remove(path)
    stub.props["input-bindings"] = {}
    welcome.file_loaded()
    t.ok(not platform.file_exists(path), "not marked")
    stub.props["input-bindings"] = nil
end)
