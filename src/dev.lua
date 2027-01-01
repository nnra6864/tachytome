local lang   = require 'src.lang'
local notify = require 'src.notify'

local M = { enabled = false, key = "ctrl+h" }

function M.toggle(redraw)
    M.enabled = not M.enabled
    if redraw then redraw() end
    notify.show(lang.t(M.enabled and "dev_on" or "dev_off"), true)
end

return M
