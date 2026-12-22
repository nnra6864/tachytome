local t       = ...
local stub    = t.stub
local files   = require 'src.file_lines'
local state   = require 'src.state'
local updater = require 'src.updater'

local dir     = stub.tmp .. "/swap"
local install = dir .. "/real"
local release = dir .. "/release/tachytome-3.0.0"

local function sh(cmd)
    local rc = os.execute(cmd)
    return rc == 0 or rc == true
end

local function write(path, text)
    sh("mkdir -p '" .. path:match("^(.*)/") .. "'")
    assert(files.write_text(path, text))
end

local function tree()
    local out  = {}
    local pipe = io.popen("cd '" .. install .. "' && find . -type f ! -name '.tachytome*' -o -type l | LC_ALL=C sort")
    for line in pipe:lines() do out[#out + 1] = line:sub(3) .. "=" .. (files.read_text(install .. "/" .. line) or "") end
    pipe:close()
    return out
end

local function ship(list, text)
    sh("rm -rf '" .. dir .. "/release'")
    for _, path in ipairs(list) do write(release .. "/" .. path, text) end
    sh("tar -czf '" .. dir .. "/release.tar.gz' -C '" .. dir .. "/release' tachytome-3.0.0")
end

local shown = nil

local function update(archive, key)
    local root, was, version = stub.root, stub.subprocess, state.opts.version
    stub.root          = dir .. "/link"
    state.opts.version = "3.0.0"
    stub.subprocess    = function(args)
        if args[1] == "git" then return { status = 1, stdout = "", stderr = "" } end
        if args[1] == "curl" and args[3] == "-o" then
            return { status = sh("cp '" .. (archive or dir .. "/release.tar.gz") .. "' '" .. args[4] .. "'") and 0 or 1, stdout = "", stderr = "" }
        end
        if args[1] == "curl" then return { status = 0, stdout = '[{"name":"3.0.0"}]', stderr = "" } end
        if args[1] == "tar" or args[1] == "rm" or args[1] == "sh" and args[4] == "sh" then
            local quoted = {}
            for i, arg in ipairs(args) do quoted[i] = "'" .. arg .. "'" end
            local ok  = sh(table.concat(quoted, " ") .. " > '" .. dir .. "/out' 2>/dev/null")
            return { status = ok and 0 or 1, stdout = files.read_text(dir .. "/out"), stderr = "" }
        end
    end
    local ok, err = pcall(function()
        updater.run()
        shown = stub.text()
        if key ~= "none" then stub.press(key or "y") end
    end)
    stub.root, stub.subprocess, state.opts.version = root, was, version
    assert(ok, err)
end

local function reset()
    sh("rm -rf '" .. dir .. "' && mkdir -p '" .. install .. "' && ln -s real '" .. dir .. "/link'")
    write(install .. "/.tachytome.json", '{"url":"https://git.example.com/me/tachytome"}')
    for _, path in ipairs({ "main.lua", "tachytome.conf", "src/state.lua", "src/gone.lua", "old/a.lua", "old.txt" }) do write(install .. "/" .. path, "1") end
end

local base = { "main.lua", "tachytome.conf", "src/state.lua" }

t.test("an update from an archive drops what the last one shipped and keeps the user's files", function()
    reset()
    ship({ "main.lua", "tachytome.conf", "src/state.lua", "src/gone.lua", "old/a.lua", "old.txt", "lang/en.lua" }, "2")
    update()
    write(install .. "/bin/tachytome", "mine")
    write(install .. "/lang/de.lua", "mine")
    write(install .. "/old/b.lua", "mine")
    write(install .. "/src/deep/er/x.lua", "mine")
    write(dir .. "/outside/y.lua", "mine")
    sh("ln -s ../../outside '" .. install .. "/src/linked'")
    ship({ "main.lua", "tachytome.conf", "src/state.lua", "src/new.lua", "lang/en.lua" }, "3")
    update()
    t.eq(tree(), {
        "bin/tachytome=mine", "lang/de.lua=mine", "lang/en.lua=3", "main.lua=3", "old/b.lua=mine", "src/deep/er/x.lua=mine",
        "src/linked=", "src/new.lua=3", "src/state.lua=3", "tachytome.conf=3"
    })
    t.eq(files.read_text(dir .. "/outside/y.lua"), "mine")
    t.eq(files.read_json(install .. "/.tachytome.json").url, "https://git.example.com/me/tachytome")
    t.ok(sh("test -L '" .. dir .. "/link'"))
end)

t.test("changed files and ones in the way are listed before an update without git", function()
    reset()
    ship(base, "2")
    update()
    t.ok(shown:find("Can't tell which of its files you changed", 1, true), shown)
    update()
    t.ok(not shown:find("local changes", 1, true), shown)
    write(install .. "/main.lua", "edited")
    write(install .. "/lang/de.lua", "mine")
    write(install .. "/lang/fr.lua", "mine")
    ship({ "main.lua", "tachytome.conf", "src/state.lua", "lang/fr.lua" }, "3")
    local before = tree()
    update(nil, "n")
    t.eq(tree(), before, "cancelled")
    for _, text in ipairs({ "throws away the local changes", "main.lua", "lang/fr.lua" }) do t.ok(shown:find(text, 1, true), text .. " in " .. shown) end
    t.ok(not shown:find("lang/de.lua", 1, true) and not shown:find("tachytome.conf", 1, true), shown)
    update()
    t.eq(files.read_text(install .. "/main.lua"), "3")
    t.eq(files.read_text(install .. "/lang/de.lua"), "mine")
    update()
    t.ok(not shown:find("local changes", 1, true), shown)
end)

t.test("files are kept when nothing says they came with Tachytome", function()
    reset()
    ship(base, "2")
    update()
    t.eq(tree(), { "main.lua=2", "old.txt=1", "old/a.lua=1", "src/gone.lua=1", "src/state.lua=2", "tachytome.conf=2" })
end)

t.test("a cut off or incomplete archive changes nothing", function()
    reset()
    local before = tree()
    ship(base, string.rep("2", 5000))
    sh("head -c 150 '" .. dir .. "/release.tar.gz' > '" .. dir .. "/cut.tar.gz'")
    update(dir .. "/cut.tar.gz", "none")
    t.eq(tree(), before)
    ship({ "main.lua" }, "2")
    update()
    t.eq(tree(), before)
end)

t.test("a swap that fails at any step puts the old install back", function()
    local rename = os.rename
    local failed = 0
    for at = 1, 20 do
        reset()
        write(install .. "/src/mine.lua", "mine")
        ship(base, "2")
        local before = tree()
        local count  = 0
        os.rename = function(from, to)
            if not from:find("%.tmp$") and (from:find("tachytome-update", 1, true) or to:find("tachytome-update", 1, true)) then
                count = count + 1
                if count == at then return nil, "Permission denied", 13 end
            end
            return rename(from, to)
        end
        local ok, err = pcall(update)
        os.rename = rename
        assert(ok, err)
        if count < at then break end
        failed = failed + 1
        t.eq(tree(), before, "step " .. at)
    end
    t.ok(failed >= 6, "steps " .. failed)
end)
sh("rm -rf '" .. dir .. "'")
