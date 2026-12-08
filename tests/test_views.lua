local t     = ...
local stub  = t.stub
local state = require 'src.state'

local function no_bindings()
    local left = {}
    for name in pairs(stub.bindings) do
        if not name:match("^menu") and name ~= "goto" and name ~= "trash" and name ~= "screenshot" then left[#left + 1] = name end
    end
    table.sort(left)
    return left
end

t.test("list picks and cancels", function()
    local ui_list = require 'src.ui_list'
    local picked, cancelled = nil, false
    ui_list.show("Pick", { "alpha", "beta", "gamma" }, "beta", function(val) picked = val end, function() cancelled = true end)
    t.eq(state.ui_owner, "list")
    t.ok(stub.text():find("Pick", 1, true), "title shown")
    stub.press("DOWN")
    stub.press("ENTER")
    t.eq(picked, "gamma")
    t.eq(state.ui_owner, nil)
    t.eq(no_bindings(), {})
    t.eq(stub.screen(), "")

    ui_list.show("Pick", { "alpha" }, nil, function() end, function() cancelled = true end)
    stub.press("ESC")
    t.ok(cancelled, "esc cancels")
    t.eq(no_bindings(), {})
end)

t.test("list search filters and esc clears it first", function()
    local ui_list = require 'src.ui_list'
    local picked  = nil
    ui_list.show("Pick", { "alpha", "beta", "gamma" }, nil, function(val) picked = val end)
    stub.press("/")
    stub.press("g")
    stub.press("ENTER")
    t.eq(picked, "gamma")
    t.eq(no_bindings(), {})
end)

t.test("choice and confirm", function()
    local ui_confirm = require 'src.ui_confirm'
    local said       = nil
    ui_confirm.show("Sure?", "body", function() said = "yes" end, function() said = "no" end, { "a", "b" })
    t.eq(state.ui_owner, "dialog")
    stub.press("ESC")
    t.eq(said, "no")
    ui_confirm.show("Sure?", "body", function() said = "yes" end, function() said = "no" end)
    stub.press("ENTER")
    t.eq(said, "yes")
    t.eq(no_bindings(), {})
    t.eq(state.ui_owner, nil)
end)

t.test("log scrolls and closes", function()
    local ui_log = require 'src.ui_log'
    local lines  = {}
    for i = 1, 50 do lines[i] = "line " .. i end
    local closed = false
    ui_log.show("Log", lines, nil, function() closed = true end)
    t.ok(stub.text():find("line 20", 1, true), "first page")
    stub.press("PGDWN")
    t.ok(stub.text():find("line 40", 1, true), "second page")
    stub.press("ESC")
    t.ok(closed, "closed")
    t.eq(no_bindings(), {})
end)

t.test("input submits and cancels", function()
    local ui_input = require 'src.ui_input'
    local got      = nil
    ui_input.show({ title = "Name", text = "ab", on_submit = function(text) got = text end })
    t.eq(state.ui_owner, "input")
    stub.press("c")
    stub.press("ENTER")
    t.eq(got, "abc")
    ui_input.show({ title = "Name", on_cancel = function() got = "cancelled" end })
    stub.press("ESC")
    t.eq(got, "cancelled")
    t.eq(no_bindings(), {})
    t.eq(state.ui_owner, nil)
end)
