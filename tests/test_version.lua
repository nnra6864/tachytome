local t       = ...
local version = require 'src.version'

t.test("parse", function()
    t.eq(version.parse("v2.0.1"), { 2, 0, 1 })
    t.eq(version.parse("3"), { 3 })
    t.eq(version.parse("1..2"), nil)
    t.eq(version.parse("1.2."), nil)
    t.eq(version.parse("latest"), nil)
end)

t.test("compare", function()
    t.eq(version.compare("2.0.0", "1.9.9"), 1)
    t.eq(version.compare("v2.0", "2.0.0"), 0)
    t.eq(version.compare("2.0.0", "2.0.1"), -1)
    t.eq(version.compare("x", "2.0.0"), 0)
end)

t.test("newer", function()
    t.eq(version.newer({ 2, 1 }, { 2, 0, 9 }), true)
    t.eq(version.newer({ 2, 0, 0 }, { 2, 0 }), true)
    t.eq(version.newer({ 2 }, { 2, 0 }), false)
end)
