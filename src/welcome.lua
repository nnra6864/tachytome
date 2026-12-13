local mp         = require 'mp'
local utils      = require 'mp.utils'
local state      = require 'src.state'
local lang       = require 'src.lang'
local notify     = require 'src.notify'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'

local M = {}

local path = utils.join_path(platform.get_state_dir(), "welcomed")

function M.menu_key()
    local cmd  = mp.get_script_name() .. "/menu"
    local best = nil
    for _, b in ipairs(mp.get_property_native("input-bindings") or {}) do
        if (b.cmd or ""):match("script%-binding%s+(%S+)%s*$") == cmd and (not best or (b.priority or 0) > (best.priority or 0)) then best = b end
    end
    return best and best.key
end

function M.file_loaded()
    if state.ui_owner or platform.file_exists(path) then return end
    local key = M.menu_key()
    if not key then return end
    notify.show(lang.t("welcome", { key = key }), true)
    file_lines.write_text(path, "")
end

return M
