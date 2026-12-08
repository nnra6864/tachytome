local mp    = require 'mp'
local state = require 'src.state'
local ui    = require 'src.ui'

local M = {}

local View = {}
View.__index = View

function M.new(owner, on_close)
    return setmetatable({
        owner    = owner,
        on_close = on_close,
        ov       = mp.create_osd_overlay("ass-events"),
        names    = {},
        hooks    = {},
        active   = false
    }, View)
end

function View:open()
    ui.clear_osd()
    self.active    = true
    state.ui_owner = self.owner
end

function View:bind(key, name, fn, opts)
    self.names[#self.names + 1] = name
    mp.add_forced_key_binding(key, name, fn, opts)
end

function View:on_hide(fn)
    self.hooks[#self.hooks + 1] = fn
end

function View:render(data)
    self.ov.data = data
    self.ov:update()
end

function View:hide()
    if not self.active then return false end
    self.active    = false
    state.ui_owner = nil
    for _, fn in ipairs(self.hooks) do fn() end
    self.ov:remove()
    for _, name in ipairs(self.names) do mp.remove_key_binding(name) end
    self.names = {}
    return true
end

function View:close()
    if self:hide() and self.on_close then self.on_close() end
end

return M
