local t          = ...
local file_lines = require 'src.file_lines'

local dir = t.stub.tmp

t.test("read and write keep line endings", function()
    local path = dir .. "/crlf.txt"
    t.ok(file_lines.write_text(path, "a\r\nb\r\n\r\n"))
    local lines, eol = file_lines.read(path)
    t.eq(lines, { "a", "b", "" })
    t.eq(eol, "\r\n")
    lines[#lines + 1] = "c"
    t.ok(file_lines.write(path, lines, eol))
    t.eq(file_lines.read_text(path), "a\r\nb\r\n\r\nc\r\n")
    t.eq(file_lines.read_text(path .. ".tmp"), nil)
end)

t.test("edge cases", function()
    t.eq(file_lines.read(dir .. "/missing"), nil)
    file_lines.write(dir .. "/empty", {})
    t.eq(file_lines.read_text(dir .. "/empty"), "")
    t.eq(file_lines.read(dir .. "/empty"), {})
    file_lines.write_text(dir .. "/noeol", "a\nb")
    t.eq(file_lines.read(dir .. "/noeol"), { "a", "b" })
    t.eq(file_lines.write_text(dir .. "/no/such/dir/x", "x"), false)
end)

t.test("json", function()
    local path = dir .. "/data.json"
    t.ok(file_lines.write_json(path, { a = 1, list = { "x", "y" } }))
    t.eq(file_lines.read_json(path), { a = 1, list = { "x", "y" } })
    t.ok(file_lines.write_json(path, { a = 2 }))
    t.eq(file_lines.read_json(path), { a = 2 })
end)
