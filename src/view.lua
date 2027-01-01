local mp         = require 'mp'
local state      = require 'src.state'
local ui         = require 'src.ui'
local lang       = require 'src.lang'
local dev        = require 'src.dev'
local key_repeat = require 'src.key_repeat'

local M = {}

M.help = nil

local stack = {}

local View = {}
View.__index = View

local function index_of(v)
    for i, entry in ipairs(stack) do
        if entry == v then return i end
    end
    return nil
end

function M.root()
    return { lang.t("menu_title") }
end

function M.new(owner, on_close)
    return setmetatable({
        owner    = owner,
        on_close = on_close,
        ov       = mp.create_osd_overlay("ass-events"),
        names    = {},
        opens    = {},
        hooks    = {},
        active   = false
    }, View)
end

function M.push(v)
    local top = stack[#stack]
    if top == v then return v:open() end
    if top and top.active then top:hide() end
    stack[#stack + 1] = v
    v:open()
end

function M.top()
    return stack[#stack]
end

function M.back_to(v)
    if not index_of(v) then return end
    while stack[#stack] ~= v do table.remove(stack):hide() end
    if not v.active then v:open() end
end

function View:open()
    ui.clear_osd()
    self.active    = true
    state.ui_owner = self.owner
    key_repeat.sync()
    local target   = M.help and M.help.screen(stack)
    self.help_hint = target ~= nil
    if target then self:bind("?", "view-help", function() M.help.open(target) end) end
    if not self.typing then self:bind(dev.key, "view-dev", function() dev.toggle(function() self:reopen() end) end) end
    for _, fn in ipairs(self.opens) do
        if not self.active then return end
        fn()
    end
end

function View:on_open(fn)
    self.opens[#self.opens + 1] = fn
end

function View:bind(key, name, fn, opts)
    self.names[#self.names + 1] = name
    mp.add_forced_key_binding(key, name, fn, opts)
    if key == "ESC" and not self.typing then self:bind("BS", name .. "-bs", fn, opts) end
end

function View:on_hide(fn)
    self.hooks[#self.hooks + 1] = fn
end

function View:path(title)
    self.parts = type(title) == "table" and title or { title }
    local out  = M.root()
    local function add(parts)
        for _, part in ipairs(parts or {}) do out[#out + 1] = part end
    end
    for _, entry in ipairs(stack) do
        if entry == self then break end
        add(entry.parts)
    end
    add(self.parts)
    return out
end

function View:render(data)
    if not self.active then return end
    lang.drawn()
    self.ov.data = self.help_hint and M.help.hint() and data .. ui.help_hint() or data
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
    key_repeat.sync()
    return true
end

function View:reopen()
    if self:hide() then self:open() end
end

function View:close(fn)
    local at    = index_of(self)
    local shown = self:hide()
    if not (at or shown) then return end
    if at then table.remove(stack, at) end
    fn = fn or self.on_close
    if fn then fn() end
    local top = stack[#stack]
    if top and not top.active then top:open() end
end

return M
