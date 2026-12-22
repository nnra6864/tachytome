local t       = ...
local stub    = t.stub
local state   = require 'src.state'
local updater = require 'src.updater'
local install = require 'src.daemon_install'

local repo = {
    { "rev-parse --show-prefix", "" },
    { "rev-list --max-parents=0 HEAD", "a1974fed6de20eb71163f9a423866a764e135054" },
    { "rev-parse --abbrev-ref HEAD", "HEAD" },
    { "remote get-url origin", "https://github.com/nnra6864/tachytome" }
}

local function with_replies(replies, fn)
    local was = stub.subprocess
    stub.subprocess = function(args)
        local line = table.concat(args, " ")
        for _, list in ipairs({ replies, repo }) do
            for _, r in ipairs(list) do
                if line:find(r[1], 1, true) then
                    if r[2] == false then return { status = 1, stdout = "", stderr = "" } end
                    return { status = 0, stdout = r[2], stderr = "" }
                end
            end
        end
    end
    local version = state.opts.version
    local ok, err = pcall(fn)
    stub.subprocess    = was
    state.opts.version = version
    assert(ok, err)
end

local function clear_osd()
    for _, ov in ipairs(stub.overlays) do ov:remove() end
end

local function check()
    local found = "unset"
    updater.check(function(name) found = name end)
    return found
end

t.test("the update check finds a newer release of the picked version", function()
    with_replies({
        { "ls-remote", "x\trefs/tags/3.0.0\nx\trefs/tags/3.1.0\nx\trefs/tags/4.0.0\n" },
        { "releases/latest", '{"tag_name":"4.0.0"}' }
    }, function()
        state.opts.version = "latest"
        t.eq(check(), "4.0.0")
        state.opts.version = "3"
        t.eq(check(), "3.1.0")
        state.opts.version = "3.0"
        t.eq(check(), nil)
    end)
end)

t.test("the update check on a branch looks for commits the install doesn't have", function()
    local sha = "0123456789abcdef0123456789abcdef01234567"
    with_replies({
        { "ls-remote origin refs/heads/master", sha .. "\trefs/heads/master" },
        { "cat-file", false }
    }, function()
        state.opts.version = "master"
        t.eq(check(), "master 0123456")
    end)
    with_replies({
        { "ls-remote origin refs/heads/master", sha .. "\trefs/heads/master" },
        { "cat-file", "" },
        { "merge-base --is-ancestor", "" }
    }, function()
        state.opts.version = "master"
        t.eq(check(), nil)
    end)
end)

t.test("a newer daemon is said too when Tachytome is the newest", function()
    local utils    = require 'mp.utils'
    local platform = require 'src.platform'
    local files    = require 'src.file_lines'
    local seen     = utils.join_path(platform.get_state_dir(), "update_seen")
    local was      = { check = install.check, path = install.path, checked = updater.check }
    local latest   = nil
    local asked    = 0
    install.path   = function() return "/bin/sh" end
    install.check  = function(_, _, callback)
        asked = asked + 1
        callback(function() end, nil, "0.0.6")
    end
    updater.check  = function(callback) callback(latest) end
    local function fresh()
        package.loaded["src.updater"] = nil
        local again = require 'src.updater'
        package.loaded["src.updater"] = updater
        again.check  = updater.check
        again.remote = function(callback) callback({}) end
        clear_osd()
        again.check_once()
        return again.available, stub.text()
    end
    os.remove(seen)
    state.opts.update_check = true
    local ok, err = pcall(function()
        local available, text = fresh()
        t.eq(available, "tachytome daemon 0.0.6")
        t.ok(text:find("tachytome daemon 0.0.6 is out", 1, true), text)
        available, text = fresh()
        t.eq(available, "tachytome daemon 0.0.6")
        t.ok(not text:find("is out", 1, true), text)
        latest          = "9.0.0"
        available, text = fresh()
        t.eq(available, "9.0.0")
        t.ok(text:find("Tachytome 9.0.0 is out", 1, true), text)
        t.eq(asked, 2)
    end)
    install.check, install.path, updater.check = was.check, was.path, was.checked
    state.opts.update_check                    = false
    clear_osd()
    os.remove(seen)
    assert(ok, err)
end)

t.test("the update check is opt in, runs once a session and says so once per version", function()
    local utils    = require 'mp.utils'
    local platform = require 'src.platform'
    local seen     = utils.join_path(platform.get_state_dir(), "update_seen")
    os.remove(seen)
    local calls = 0
    with_replies({
        { "ls-remote", "x\trefs/tags/9.0.0\n" },
        { "releases/latest", '{"tag_name":"9.0.0"}' }
    }, function()
        local was = stub.subprocess
        stub.subprocess = function(args)
            calls = calls + 1
            return was(args)
        end
        state.opts.version      = "latest"
        state.opts.update_check = false
        updater.check_once()
        t.eq(calls, 0)
        state.opts.update_check = true
        updater.check_once()
        t.eq(updater.available, "9.0.0")
        t.ok(stub.text():find("Tachytome 9.0.0 is out", 1, true), stub.text())
        clear_osd()
        local after = calls
        updater.check_once()
        t.eq(calls, after)
        stub.subprocess = was
    end)
    state.opts.update_check = false
    updater.available       = nil
    os.remove(seen)
end)

t.test("the version list puts master above latest", function()
    with_replies({
        { "ls-remote", "x\trefs/heads/dev\nx\trefs/heads/master\nx\trefs/tags/2.0.0\n" },
        { "releases/latest", '{"tag_name":"2.0.0"}' }
    }, function()
        local list
        updater.versions(function(l) list = l end)
        t.eq({ list[1], list[2], list[3] }, { "master", "latest", "dev" })
    end)
end)
