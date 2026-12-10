local mp    = require 'mp'
local state = require 'src.state'

local M = {}

local saved = nil

function M.sync()
    if state.ui_owner then
        saved = saved or { delay = mp.get_property_number("input-ar-delay"), rate = mp.get_property_number("input-ar-rate") }
        mp.set_property_number("input-ar-delay", state.opts.key_repeat_delay)
        mp.set_property_number("input-ar-rate", state.opts.key_repeat_rate)
    elseif saved then
        if saved.delay then mp.set_property_number("input-ar-delay", saved.delay) end
        if saved.rate then mp.set_property_number("input-ar-rate", saved.rate) end
        saved = nil
    end
end

return M
