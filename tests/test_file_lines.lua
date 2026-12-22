local t          = ...
local stub       = t.stub
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'

local dir = stub.tmp

local function patched(tbl, key, fn, body)
    local was     = tbl[key]
    tbl[key]      = fn
    local ok, err = pcall(body, was)
    tbl[key]      = was
    assert(ok, err)
end

local function drives(body)
    os.execute("rm -rf '" .. dir .. "/a' '" .. dir .. "/b' && mkdir -p '" .. dir .. "/a' '" .. dir .. "/b'")
    local src, dst = dir .. "/a/temp.mkv", dir .. "/b/out.mkv"
    file_lines.write_text(src, "new")
    file_lines.write_text(dst, "old")
    local rename = os.rename
    patched(os, "rename", function(from, to)
        if from:match("^(.*)/") ~= to:match("^(.*)/") then return nil, "Invalid cross-device link", 18 end
        return rename(from, to)
    end, function() body(src, dst) end)
end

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

t.test("writing a linked file changes the file it points to and keeps the link", function()
    os.execute("mkdir -p '" .. dir .. "/dots' && ln -sf dots/user.conf '" .. dir .. "/user.conf'")
    file_lines.write_text(dir .. "/dots/user.conf", "quality=20\n")
    t.ok(file_lines.write(dir .. "/user.conf", { "quality=30" }))
    t.eq(file_lines.read_text(dir .. "/dots/user.conf"), "quality=30\n")
    t.eq(os.execute("test -L '" .. dir .. "/user.conf'") == os.execute("true"), true, "still a link")
    os.execute("rm -r '" .. dir .. "/dots' '" .. dir .. "/user.conf'")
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

t.test("a write that fails when the file closes keeps the old file", function()
    local path = dir .. "/full.conf"
    file_lines.write_text(path, "good\n")
    patched(io, "open", function(name)
        local f = assert(io.popen("cat > '" .. name .. "'", "w"))
        f:close()
        return {
            write = function(self) return self end,
            close = function() return nil, "No space left on device", 28 end
        }
    end, function() t.eq(file_lines.write_text(path, "new\n"), false) end)
    t.eq(file_lines.read_text(path), "good\n")
    t.eq(file_lines.read_text(path .. ".tmp"), nil)
end)

t.test("a failed replace keeps both files", function()
    drives(function(src, dst)
        t.ok(not file_lines.replace(src, dst))
        t.eq(file_lines.read_text(src), "new")
        t.eq(file_lines.read_text(dst), "old")
    end)
end)

t.test("a move to another drive copies next to the target, then replaces it", function()
    local was = stub.subprocess
    drives(function(src, dst)
        local during, result
        stub.subprocess = function(args)
            if args[1] ~= "cp" then return end
            during = file_lines.read_text(dst)
            file_lines.write_text(args[#args], file_lines.read_text(args[#args - 1]))
            return { status = 0, stdout = "", stderr = "" }
        end
        file_lines.move(src, dst, function(ok) result = ok end)
        t.eq({ result and true, during }, { true, "old" })
        t.eq(file_lines.read_text(dst), "new")
        t.eq(file_lines.read_text(src), nil)
        t.eq(file_lines.read_text(dir .. "/b/temp.mkv"), nil)
    end)
    stub.subprocess = was
end)

t.test("a move that fails inside one folder keeps the source", function()
    local src, dst = dir .. "/same_src", dir .. "/same_dst"
    file_lines.write_text(src, "new")
    local result
    patched(os, "rename", function() return nil, "Invalid cross-device link", 18 end, function()
        file_lines.move(src, dst, function(ok) result = { ok } end)
    end)
    t.eq(result, {})
    t.eq(file_lines.read_text(src), "new")
end)

t.test("a move that fills the other drive keeps the source and the old target", function()
    local was = stub.subprocess
    drives(function(src, dst)
        local result
        stub.subprocess = function(args)
            if args[1] ~= "cp" then return end
            file_lines.write_text(args[#args], "n")
            return { status = 1, stdout = "", stderr = "No space left on device" }
        end
        file_lines.move(src, dst, function(ok, err) result = { ok, err } end)
        t.eq(result, { false, "No space left on device" })
        t.eq(file_lines.read_text(src), "new")
        t.eq(file_lines.read_text(dst), "old")
        t.eq(file_lines.read_text(dir .. "/b/temp.mkv"), nil)
    end)
    stub.subprocess = was
end)

t.test("on Windows the old file steps aside and comes back when the new one can't be placed", function()
    local src, dst = dir .. "/win.new", dir .. "/win"
    local locked   = false
    patched(platform, "name", "windows", function()
        patched(os, "rename", nil, function(rename)
            os.rename = function(from, to)
                if platform.file_exists(to) then return nil, "File exists", 17 end
                if locked and from == src then return nil, "Permission denied", 13 end
                return rename(from, to)
            end
            file_lines.write_text(src, "1")
            t.ok(file_lines.replace(src, dst))
            file_lines.write_text(dst .. ".old", "mine")
            file_lines.write_text(src, "2")
            t.ok(file_lines.replace(src, dst))
            t.eq(file_lines.read_text(dst), "2")
            t.eq(file_lines.read_text(dst .. ".old"), "mine")
            t.eq(file_lines.read_text(dst .. ".old2"), nil)
            file_lines.write_text(src, "3")
            locked = true
            t.ok(not file_lines.replace(src, dst))
            t.eq(file_lines.read_text(dst), "2")
            t.eq(file_lines.read_text(src), "3")
        end)
    end)
end)
