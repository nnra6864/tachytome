local t        = ...
local stub     = t.stub
local mp       = require 'mp'
local utils    = require 'mp.utils'
local install  = require 'src.daemon_install'
local forge    = require 'src.forge'
local remote   = require 'src.remote'
local updater  = require 'src.updater'
local state    = require 'src.state'
local files    = require 'src.file_lines'
local platform = require 'src.platform'

local sum    = string.rep("ab", 32)
local source = utils.join_path(platform.get_state_dir(), "daemon/source.json")

local function with_script_dir(fn)
    local was = mp.get_script_directory
    local dir = stub.tmp .. "/script"
    os.execute("mkdir -p '" .. dir .. "'")
    mp.get_script_directory = function() return dir end
    local ok, err = pcall(fn, utils.join_path(dir, ".tachytome.json"))
    mp.get_script_directory = was
    os.execute("rm -rf '" .. dir .. "'")
    assert(ok, err)
end

local function with_web(web, fn)
    local ran = {}
    local was = { sub = stub.subprocess, path = install.path }
    install.path    = function() return stub.tmp .. "/daemon/tachytome" end
    stub.subprocess = function(args)
        local line = table.concat(args, " ")
        ran[#ran + 1] = line
        if args[1] == "git" then return { status = 1, stdout = "", stderr = "" } end
        if args[1] == "chmod" then return { status = 0, stdout = "", stderr = "" } end
        if args[1] == "sha256sum" then return { status = 0, stdout = (web.sum or sum) .. "  file\n", stderr = "" } end
        if args[1] == "curl" then
            local body = web[args[#args]]
            if not body then return { status = 22, stdout = "", stderr = "404" } end
            if args[3] == "-o" then files.write_text(args[4], body) end
            return { status = 0, stdout = body, stderr = "" }
        end
    end
    local ok, err = pcall(fn, ran)
    stub.subprocess, install.path = was.sub, was.path
    os.execute("rm -rf '" .. stub.tmp .. "/daemon'")
    assert(ok, err)
end

t.test("the daemon release has tachytome's major, 0.0.x until there is one", function()
    t.eq(install.pick({ "0.0.1", "0.0.2", "x" }, 3), "0.0.2")
    t.eq(install.pick({ "0.0.2", "3.0.0", "3.1.0", "4.0.0" }, 3), "3.1.0")
    t.eq(install.pick({ "4.0.0" }, 3), nil)
end)

t.test("the daemon is tachytome-cli of the same server and user", function()
    t.eq(install.repo_of(remote.parse("https://git.example.com/me/tachytome.git")).web, "https://git.example.com/me/tachytome-cli")
    t.eq(install.repo_of(remote.parse("git@github.com:nnra6864/tachytome")).web, "https://github.com/nnra6864/tachytome-cli")
    t.eq(install.asset("windows", "aarch64"), "tachytome-windows-aarch64.exe")
end)

t.test("release files, names and archives follow each forge's layout", function()
    local gl = remote.parse("https://gitlab.com/me/fx")
    local fj = remote.parse("https://git.example.com/me/fx")
    t.eq(forge.release_file("gitlab", gl, "1.0", "a"), "https://gitlab.com/me/fx/-/releases/1.0/downloads/a")
    t.eq(forge.release_file("forgejo", fj, "1.0", "a"), "https://git.example.com/me/fx/releases/download/1.0/a")
    t.eq(forge.names_url("gitlab", gl, "tags"), "https://gitlab.com/api/v4/projects/me%2Ffx/repository/tags?per_page=100")
    t.eq(forge.names_url("cgit", fj, "tags"), nil)
    local ref = { name = "1.0", ref = "refs/tags/1.0" }
    t.eq(forge.ref_archive("gitlab", gl, ref), "https://gitlab.com/me/fx/-/archive/1.0/fx-1.0.tar.gz")
    t.eq(forge.ref_archive("forgejo", fj, ref), "https://git.example.com/me/fx/archive/refs/tags/1.0.tar.gz")
end)

t.test("without LuaJIT the CPU comes from uname -m, or from the environment on Windows", function()
    local was      = { jit = jit, sub = stub.subprocess, name = platform.name, getenv = os.getenv }
    local machine
    jit             = nil
    stub.subprocess = function(args)
        if args[1] == "uname" and args[2] == "-m" then return { status = machine and 0 or 1, stdout = (machine or "") .. "\n", stderr = "" } end
    end
    local ok, err = pcall(function()
        for name, arch in pairs({ x86_64 = "x86_64", amd64 = "x86_64", aarch64 = "aarch64", arm64 = "aarch64" }) do
            machine = name
            t.eq(install.arch(), arch, name)
        end
        machine = "riscv64"
        t.eq(install.arch(), nil)
        machine = nil
        t.eq(install.arch(), nil)
        platform.name = "windows"
        os.getenv     = function(name) return name == "PROCESSOR_ARCHITECTURE" and "AMD64" or was.getenv(name) end
        t.eq(install.arch(), "x86_64")
    end)
    jit, stub.subprocess, platform.name, os.getenv = was.jit, was.sub, was.name, was.getenv
    assert(ok, err)
end)

t.test("the daemon installs from the picked server once its checksum matches", function()
    local base = "https://git.example.com/me/tachytome-cli/releases/download/0.0.2/"
    local name = install.asset("linux", install.arch())
    local web  = {
        ["https://git.example.com/api/v1/repos/me/tachytome-cli/tags?limit=100"] = '[{"name":"0.0.1"},{"name":"0.0.2"}]',
        [base .. "SHA256SUMS"] = sum .. "  " .. name .. "\n",
        [base .. name]         = "binary"
    }
    local from = remote.parse("https://git.example.com/me/tachytome")
    with_web(web, function()
        local done
        install.install(from, function(ok, err) done = { ok, err } end)
        t.eq(done, { true })
        t.eq(files.read_text(install.path()), "binary")
        t.eq(utils.parse_json(files.read_text(source)), { version = 1, url = "https://git.example.com/me/tachytome-cli" })
    end)
    web.sum = string.rep("cd", 32)
    with_web(web, function()
        local done
        install.install(from, function(ok) done = ok end)
        t.eq(done, false)
        t.ok(not utils.file_info(install.path()), "not placed")
        t.ok(not utils.file_info(install.path() .. ".new"), "cleaned up")
    end)
end)

t.test("the daemon is checked where it was downloaded from, else at Tachytome's server", function()
    local name = install.asset("linux", install.arch())
    local from = remote.parse("https://git.example.com/me/tachytome")
    local web  = { sum = string.rep("cd", 32) }
    for host, tag in pairs({ ["git.example.com"] = "3.1.0", ["mirror.example.com"] = "3.2.0" }) do
        web["https://" .. host .. "/api/v1/repos/me/tachytome-cli/tags?limit=100"]                         = '[{"name":"' .. tag .. '"}]'
        web["https://" .. host .. "/me/tachytome-cli/releases/download/" .. tag .. "/SHA256SUMS"] = sum .. "  " .. name .. "\n"
    end
    local function found()
        local out
        with_web(web, function() install.check(from, 3, function(_, _, tag) out = tag end) end)
        return out
    end
    os.remove(source)
    t.eq(found(), "3.1.0")
    platform.ensure_dir((utils.split_path(source)))
    files.write_text(source, '{"version":1,"url":"https://mirror.example.com/me/tachytome-cli"}')
    t.eq(found(), "3.2.0")
    files.write_text(source, "broken")
    t.eq(found(), "3.1.0")
    os.remove(source)
end)

t.test("an install without git updates from the server it saved", function()
    with_script_dir(function(saved)
        local was          = state.opts.version
        state.opts.version = "latest"
        local ok, err = pcall(function()
            files.write_text(saved, '{"url":"https://git.example.com/me/tachytome"}')
            with_web({
                ["https://git.example.com/api/v1/repos/me/tachytome/tags?limit=100"]     = '[{"name":"9.0.0"}]',
                ["https://git.example.com/api/v1/repos/me/tachytome/releases/latest"] = '{"tag_name":"9.0.0"}'
            }, function(ran)
                local found
                updater.check(function(name) found = name end)
                t.eq(found, "9.0.0")
                for _, line in ipairs(ran) do t.ok(not line:find("github", 1, true), line) end
            end)
        end)
        os.remove(saved)
        state.opts.version = was
        assert(ok, err)
    end)
end)

t.test("update replaces an older daemon and leaves the newest and a missing one alone", function()
    with_script_dir(function(saved)
        local base = "https://git.example.com/me/tachytome-cli/releases/download/3.1.0/"
        local name = install.asset("linux", install.arch())
        local was  = state.opts.version
        local web  = {
            ["https://git.example.com/api/v1/repos/me/tachytome-cli/tags?limit=100"] = '[{"name":"3.1.0"},{"name":"9.0.0"}]',
            [base .. "SHA256SUMS"] = sum .. "  " .. name .. "\n",
            [base .. name]         = "new"
        }
        state.opts.version = "3.0.0"
        local function run(have, hash, answer)
            web.sum = nil
            local text, after
            with_web(web, function()
                local sub = stub.subprocess
                stub.subprocess = function(args)
                    if args[1] == "sha256sum" then return { status = 0, stdout = (args[2]:find("%.new$") and sum or hash) .. "  file\n", stderr = "" } end
                    if args[1] == "rm" then return { status = os.execute("rm -rf '" .. args[#args] .. "'") and 0 or 1, stdout = "", stderr = "" } end
                    if args[1] == "tar" and args[2] == "-tzf" then return { status = 0, stdout = "", stderr = "" } end
                    if args[1] == "tar" then
                        os.execute("mkdir -p '" .. args[#args] .. "/src'")
                        for _, file in ipairs({ "main.lua", "tachytome.conf", "src/state.lua" }) do files.write_text(args[#args] .. "/" .. file, "x") end
                        return { status = 0, stdout = "", stderr = "" }
                    end
                    if args[1] == "curl" and args[#args]:find("/archive/", 1, true) then return { status = 0, stdout = "", stderr = "" } end
                    return sub(args)
                end
                if have then
                    os.execute("mkdir -p '" .. stub.tmp .. "/daemon'")
                    files.write_text(install.path(), "old")
                end
                updater.run()
                text = stub.text()
                stub.press(answer)
                after = files.read_text(install.path())
            end)
            return text, after
        end
        web["https://git.example.com/api/v1/repos/me/tachytome/tags?limit=100"] = '[{"name":"3.0.0"}]'
        local ok, err = pcall(function()
            files.write_text(saved, '{"url":"https://git.example.com/me/tachytome"}')
            local text, after = run(true, string.rep("cd", 32), "y")
            t.ok(text:find("tachytome daemon, updated too", 1, true), text)
            t.eq(after, "new")
            text, after = run(true, string.rep("cd", 32), "n")
            t.eq(after, "old")
            text, after = run(true, sum, "y")
            t.ok(not text:find("updated too", 1, true), text)
            t.eq(after, "old")
            text, after = run(false, sum, "y")
            t.ok(not text:find("updated too", 1, true), text)
            t.eq(after, nil)
        end)
        os.remove(saved)
        state.opts.version = was
        assert(ok, err)
    end)
end)

t.test("an upgrade offers the daemon once, before the other startup questions", function()
    local daemon     = require 'src.daemon'
    local conf       = require 'src.conf'
    local held       = conf.hold
    local migrate    = require 'src.migrate'
    local ui_migrate = require 'src.ui_migrate'
    local was        = { ran = migrate.ran, pending = migrate.pending, binary = daemon.binary, install = install.install }
    local missing    = true
    local result     = true
    daemon.binary    = function() return not missing and "/x/tachytome" or nil end
    install.install  = function(_, done) done(result, "nope") end
    migrate.pending  = {}
    local function run(ran, key)
        local finished = 0
        migrate.ran    = ran
        ui_migrate.run(function() end, function() finished = finished + 1 end)
        local owner = state.ui_owner
        if key then stub.press(key) end
        t.eq(finished, 1)
        t.eq(state.ui_owner, nil)
        return owner
    end
    local ok, err = pcall(function()
        t.eq(run({}), nil)
        t.eq(run({ {} }, "y"), "dialog")
        t.eq(run({ {} }, "n"), "dialog")
        result = false
        t.eq(run({ {} }, "y"), "dialog")
        missing = false
        t.eq(run({ {} }), nil)
    end)
    migrate.ran, migrate.pending, daemon.binary, install.install = was.ran, was.pending, was.binary, was.install
    conf.hold = held
    assert(ok, err)
end)
