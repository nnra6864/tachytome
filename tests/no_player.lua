local stub = require 'tests.mp_stub'

local M = {}

local shared = { "get_script_directory", "get_time", "command_native", "command_native_async" }

function M.bare()
    local mp = { msg = stub.mp.msg }
    for _, name in ipairs(shared) do mp[name] = stub.mp[name] end
    for _, name in ipairs({ "get_property", "get_property_number", "get_property_native" }) do mp[name] = function(_, def) return def end end
    return setmetatable(mp, { __index = function(_, name) error("mp." .. name .. " needs a player", 2) end })
end

function M.daemon()
    local mp, props = { msg = stub.mp.msg }, {}
    for _, name in ipairs(shared) do mp[name] = stub.mp[name] end
    local function native(name, def)
        if props[name] == nil then return def end
        return props[name]
    end
    mp.get_property_native = native
    mp.get_property        = function(name, def) return props[name] == nil and def or tostring(props[name]) end
    mp.get_property_number = function(name, def) return tonumber(props[name]) or def end
    mp.set_property_native = function(name, val) props[name] = val end
    mp.create_osd_overlay  = function() return {} end
    return setmetatable(mp, { __index = function(_, name) error("the daemon has no mp." .. name, 2) end })
end

function M.run(subprocess, fn, mp)
    local kept, process = {}, stub.subprocess
    for name, mod in pairs(package.loaded) do
        if name == "mp" or name:match("^src%.") then kept[name] = mod end
    end
    for name in pairs(kept) do package.loaded[name] = nil end
    package.loaded["mp"] = mp or M.bare()
    stub.subprocess      = subprocess
    local ok, err        = xpcall(fn, debug.traceback)
    for name in pairs(package.loaded) do
        if name:match("^src%.") then package.loaded[name] = nil end
    end
    for name, mod in pairs(kept) do package.loaded[name] = mod end
    stub.subprocess = process
    if not ok then error(err, 0) end
end

return M
