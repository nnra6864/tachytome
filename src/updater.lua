local mp           = require 'mp'
local utils        = require 'mp.utils'
local queue        = require 'src.queue'
local state        = require 'src.state'
local notify       = require 'src.notify'
local ui_confirm   = require 'src.ui_confirm'
local ui_choice    = require 'src.ui_choice'
local lang         = require 'src.lang'
local ver          = require 'src.version'
local packs        = require 'src.packs'
local pack_install = require 'src.pack_install'
local install      = require 'src.daemon_install'
local archive_swap = require 'src.archive_swap'
local shipped      = require 'src.shipped'
local forge        = require 'src.forge'
local remote       = require 'src.remote'
local platform     = require 'src.platform'
local file_lines   = require 'src.file_lines'

local M = {}

local default_url = "https://github.com/nnra6864/tachytome"
local root_commit = "a1974fed6de20eb71163f9a423866a764e135054"
local busy        = false
local pending     = {}
local checked     = false

M.available = nil

local function version()
    if state.opts.version == "" then return "latest" end
    return state.opts.version
end

local function releases(tags)
    local list = {}
    for _, tag in ipairs(tags) do
        local nums = ver.parse(tag)
        if nums then list[#list + 1] = { tag = tag, nums = nums } end
    end
    table.sort(list, function(a, b) return ver.newer(a.nums, b.nums) end)
    return list
end

local function is_release(val)
    return val == "latest" or ver.parse(val) ~= nil
end

local function with_major(body, t)
    local to   = t.tag and ver.parse(t.name)
    local from = ver.parse(ver.current)
    if not to or not from then return body end
    if ver.newer(from, to) then return body .. "\n" .. lang.t("update_older") end
    if to[1] == from[1] then return body end
    return body .. "\n" .. lang.t("update_major", { from = ver.current, to = t.name })
end

local function target(val, tags)
    if not is_release(val) then return { name = val, ref = "refs/heads/" .. val } end
    local want = val ~= "latest" and ver.parse(val) or {}
    for _, r in ipairs(releases(tags or {})) do
        local match = true
        for i, n in ipairs(want) do
            if (r.nums[i] or 0) ~= n then
                match = false
                break
            end
        end
        if match then return { name = r.tag, ref = "refs/tags/" .. r.tag, tag = true } end
    end
    return nil
end

local function run(args, callback)
    mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(success, result, error)
        local ok  = success and result and result.status == 0
        local out = result and result.stdout and result.stdout:gsub("%s+$", "") or ""
        local err = result and result.stderr or error
        callback(ok, out, err, result)
    end)
end

local function git(dir, args, callback)
    local full = {"git", "-C", dir}
    for _, arg in ipairs(args) do full[#full + 1] = arg end
    run(full, callback)
end

local function own_repo(dir, callback)
    git(dir, {"rev-list", "--max-parents=0", "HEAD"}, function(ok, roots)
        if ok and roots:find(root_commit, 1, true) then return callback(true) end
        git(dir, {"rev-parse", "--is-shallow-repository"}, function(ok_shallow, shallow)
            if not ok_shallow or shallow ~= "true" then return callback(false) end
            git(dir, {"remote", "-v"}, function(ok_remote, remotes)
                callback(ok_remote and remotes:lower():find("tachytome", 1, true) ~= nil)
            end)
        end)
    end)
end

local function in_repo(dir, callback)
    git(dir, {"rev-parse", "--show-prefix"}, function(ok, prefix, _, result)
        if ok and prefix == "" then
            return own_repo(dir, function(own)
                if own then return callback(true) end
                callback(false, lang.t("update_other_repo"))
            end)
        end
        local reason = lang.t("update_no_repo")
        if result and result.error_string == "init" then reason = lang.t("update_no_git") end
        callback(false, reason)
    end)
end

local function lines_of(out)
    local list = {}
    for line in out:gmatch("[^\n]+") do list[#list + 1] = line end
    return list
end

local function local_losses(dir, t, callback)
    git(dir, {"status", "--porcelain", "--untracked-files=no"}, function(ok, status, err)
        if not ok then return callback(nil, nil, err) end
        local files = {}
        for _, line in ipairs(lines_of(status)) do files[#files + 1] = line:sub(4) end

        local function commits(branch)
            local args = {"rev-list", "--oneline", "HEAD"}
            if branch then args[#args + 1] = "refs/heads/" .. t.name end
            for _, arg in ipairs({"--not", "FETCH_HEAD", "--remotes", "--tags"}) do args[#args + 1] = arg end
            if branch then args[#args + 1] = "--exclude=" .. t.name end
            args[#args + 1] = "--branches"
            git(dir, args, function(ok_rev, out, err_rev)
                if not ok_rev then return callback(nil, nil, err_rev) end
                callback(files, lines_of(out))
            end)
        end

        if t.tag then return commits(false) end
        git(dir, {"rev-parse", "--verify", "--quiet", "refs/heads/" .. t.name}, commits)
    end)
end

local function latest_apis(url)
    local r = remote.parse(url)
    if not r then return nil end
    return forge.list(r, function(kind) return forge.latest(kind, r) end)
end

local function saved_source()
    local info = file_lines.read_json(utils.join_path(mp.get_script_directory() or "", ".tachytome.json"))
    local url  = type(info) == "table" and type(info.url) == "string" and info.url or default_url
    local r    = remote.parse(url) or remote.parse(default_url)
    return { repo = r, apis = latest_apis(r.web) }
end

local function git_source(dir, callback)
    local function from(remote)
        if remote == "" or remote == "." then remote = "origin" end
        git(dir, {"remote", "get-url", remote}, function(ok, url)
            callback({ remote = remote, url = ok and url or nil, apis = ok and latest_apis(url) or nil })
        end)
    end
    git(dir, {"rev-parse", "--abbrev-ref", "HEAD"}, function(ok, branch)
        if not ok or branch == "HEAD" then return from("origin") end
        git(dir, {"config", "--get", "branch." .. branch .. ".remote"}, function(ok_remote, remote)
            from(ok_remote and remote or "origin")
        end)
    end)
end

local function git_refs(dir, src, callback)
    git(dir, {"ls-remote", "--heads", "--tags", src.remote}, function(ok, out, err)
        if not ok then return callback(nil, err) end
        local refs = { branches = {}, tags = {} }
        for kind, name in out:gmatch("refs/(%a+)/(%S+)") do
            if kind == "heads" then
                refs.branches[#refs.branches + 1] = name
            elseif kind == "tags" and not name:find("%^{}$") then
                refs.tags[#refs.tags + 1] = name
            end
        end
        callback(refs)
    end)
end

local function saved_refs(callback)
    local r = saved_source().repo
    forge.names(r, "branches", run, function(branches, err)
        if not branches then return callback(nil, err) end
        forge.names(r, "tags", run, function(tags, err_tags)
            if not tags then return callback(nil, err_tags) end
            callback({ branches = branches, tags = tags })
        end)
    end)
end

local function resolve(val, tags, src, callback, i)
    i = i or 1
    local api = val == "latest" and src.apis and src.apis[i]
    if not api then return callback(target(val, tags)) end
    run({"curl", "-fsSL", api}, function(ok, out)
        local data = ok and utils.parse_json(out)
        if type(data) == "table" and type(data.tag_name) == "string" then
            return callback({ name = data.tag_name, ref = "refs/tags/" .. data.tag_name, tag = true })
        end
        resolve(val, tags, src, callback, i + 1)
    end)
end

local function done(on_complete)
    for _, p in ipairs(pending) do p.info.finish() end
    pending = {}
    busy    = false
    if on_complete then on_complete() end
end

local function pack_lines(lines)
    lines = lines or {}
    local titled = false
    for _, p in ipairs(pending) do
        if p.daemon then
            lines[#lines + 1] = lang.t("update_daemon")
        else
            if not titled then lines[#lines + 1] = lang.t("update_packs") end
            titled            = true
            lines[#lines + 1] = "  " .. p.name
            for _, file in ipairs(p.info.changed) do lines[#lines + 1] = "    " .. lang.t("update_pack_changed", { file = file }) end
        end
    end
    return lines
end

local function apply_packs(on_complete)
    local i = 0
    local function step()
        i = i + 1
        local p = pending[i]
        if not p then
            if #pending > 0 and M.on_packs then M.on_packs() end
            return done(on_complete)
        end
        p.info.apply(function(ok, err)
            if ok then
                notify.show(lang.t("packs_updated", { name = p.name }), true)
            else
                notify.show(lang.t("packs_failed", { name = p.name }), true, "error")
                if err and err ~= "" then mp.msg.error(err) end
            end
            step()
        end)
    end
    step()
end

local function check_packs(callback)
    local names = {}
    for _, name in ipairs(packs.all()) do
        if pack_install.kind(name) ~= "local" then names[#names + 1] = name end
    end
    local i = 0
    local function step()
        i = i + 1
        local name = names[i]
        if not name then return callback() end
        pack_install.check(name, function(info)
            if info.update then
                pending[#pending + 1] = { name = name, info = info }
            else
                if info.err then mp.msg.warn("Couldn't check pack " .. name .. ": " .. tostring(info.err)) end
                if info.finish then info.finish() end
            end
            step()
        end)
    end
    if #names > 0 then notify.show(lang.t("update_checking_packs"), true) end
    step()
end

local function newer_daemon(major, callback)
    if not platform.file_exists(install.path()) then return callback() end
    M.remote(function(from)
        install.check(from, major, function(apply, err, tag)
            if err then mp.msg.warn("Couldn't check the tachytome daemon: " .. tostring(err)) end
            callback(apply, tag)
        end)
    end)
end

local function check_daemon(t, callback)
    local nums = t.tag and ver.parse(t.name) or ver.parse(ver.current)
    newer_daemon(nums[1], function(apply)
        if apply then
            table.insert(pending, 1, { name = lang.t("dep_daemon_name"), daemon = true, info = { changed = {}, apply = apply, finish = function() end } })
        end
        callback()
    end)
end

local function only_packs_title()
    if #pending == 1 and pending[1].daemon then return lang.t("packs_update_title", { name = pending[1].name }) end
    return lang.t("update_packs_title")
end

local function fail(msg, err, on_complete)
    notify.show(msg, true, "error")
    if err and err ~= "" then mp.msg.error(err) end
    done(on_complete)
end

local function failed(step)
    return lang.t("update_failed", { step = step })
end

local function no_release(on_complete)
    fail(lang.t("update_no_release", { version = version() }), nil, on_complete)
end

local function current_name(dir, callback)
    git(dir, {"rev-parse", "--abbrev-ref", "HEAD"}, function(ok, name, err)
        if not ok then return callback(nil, err) end
        if name ~= "HEAD" then return callback(name) end
        git(dir, {"describe", "--tags", "--exact-match", "HEAD"}, function(ok_tag, tag)
            callback(ok_tag and tag or name)
        end)
    end)
end

local function apply_git(dir, t, old, new, on_complete)
    notify.show(lang.t("update_updating"), true)
    local args = {"checkout", "-f", "-B", t.name, "FETCH_HEAD"}
    if t.tag then args = {"checkout", "-f", "--detach", "FETCH_HEAD"} end
    git(dir, args, function(ok, _, err)
        if not ok then return fail(failed("git checkout"), err, on_complete) end
        notify.show(lang.t("update_done_git", { old = old, new = new }), true)
        apply_packs(on_complete)
    end)
end

local function confirm_git(dir, t, on_complete)
    current_name(dir, function(current, err)
        if not current then return fail(failed("git rev-parse"), err, on_complete) end
        git(dir, {"rev-list", "--count", "HEAD..FETCH_HEAD"}, function(ok_count, count, err_count)
            if not ok_count then return fail(failed("git rev-list"), err_count, on_complete) end
            git(dir, {"show", "-s", "--format=%h", "HEAD", "FETCH_HEAD^{commit}"}, function(ok_rev, revs, err_rev)
                if not ok_rev then return fail(failed("git show"), err_rev, on_complete) end
                local old, new = revs:match("^(%S+)%s+(%S+)$")
                old = old or "?"
                new = new or "?"
                local same = current == t.name
                if same and (old == new or (not t.tag and tonumber(count) == 0)) then
                    if #pending > 0 then
                        return ui_confirm.show(only_packs_title(), lang.t("update_up_to_date"), function()
                            apply_packs(on_complete)
                        end, function()
                            done(on_complete)
                        end, pack_lines())
                    end
                    notify.show(lang.t("update_up_to_date"), true)
                    return done(on_complete)
                end
                local body = lang.t("update_method_git", { count = count, old = old, new = new })
                if not same then
                    body = lang.t("update_method_git_switch", { from = current, to = t.name, old = old, new = new })
                end
                body = with_major(body, t)
                local_losses(dir, t, function(files, commits, err_losses)
                    if not files then return fail(failed("git status"), err_losses, on_complete) end
                    if #files == 0 and #commits == 0 then
                        return ui_confirm.show(lang.t("update_title"), body, function()
                            apply_git(dir, t, old, new, on_complete)
                        end, function()
                            done(on_complete)
                        end, pack_lines())
                    end
                    local lines = {}
                    if #files > 0 then lines[#lines + 1] = lang.t("update_lose_changes") end
                    for _, file in ipairs(files) do lines[#lines + 1] = "  " .. file end
                    if #commits > 0 then lines[#lines + 1] = lang.t("update_lose_commits") end
                    for _, commit in ipairs(commits) do lines[#lines + 1] = "  " .. commit end
                    pack_lines(lines)
                    ui_choice.show(lang.t("update_title_lose"), body, {
                        { label = lang.t("choice_update") },
                        { label = lang.t("choice_cancel") }
                    }, 2, function(idx)
                        if idx == 1 then return apply_git(dir, t, old, new, on_complete) end
                        done(on_complete)
                    end, lines)
                end)
            end)
        end)
    end)
end

local function update_git(dir, on_complete)
    notify.show(lang.t("update_checking"), true)
    git_source(dir, function(src)
        git_refs(dir, src, function(refs, err)
            if not refs then return fail(failed("git ls-remote"), err, on_complete) end
            resolve(version(), refs.tags, src, function(t)
                if not t then return no_release(on_complete) end
                local spec = t.name
                if t.tag then spec = "+" .. t.ref .. ":" .. t.ref end
                git(dir, {"fetch", src.remote, spec}, function(ok, _, err_fetch)
                    if not ok then return fail(failed("git fetch"), err_fetch, on_complete) end
                    check_daemon(t, function() confirm_git(dir, t, on_complete) end)
                end)
            end)
        end)
    end)
end

local function apply_archive(dir, archive, on_complete)
    notify.show(lang.t("update_updating"), true)
    local stage = archive_swap.prepare(dir)
    local new   = utils.join_path(stage, "new")
    run({"tar", "-xzf", archive, "--strip-components=1", "-C", new}, function(ok_tar, _, err_tar)
        os.remove(archive)
        if not ok_tar or not archive_swap.complete(stage) then
            return pack_install.remove_dir(stage, function() fail(failed("tar"), err_tar, on_complete) end)
        end
        shipped.save(new, function()
            local swapped, err_swap, clean = archive_swap.apply(dir, stage)
            if not clean then return fail(failed("rename"), tostring(err_swap) .. ", old files are in " .. stage, on_complete) end
            pack_install.remove_dir(stage, function()
                if not swapped then return fail(failed("rename"), err_swap, on_complete) end
                notify.show(lang.t("update_done_archive"), true)
                apply_packs(on_complete)
            end)
        end)
    end)
end

local function archive_losses(dir, archive, callback)
    run({"tar", "-tzf", archive}, function(ok, out, err)
        if not ok then return callback(nil, err) end
        local incoming = {}
        for _, path in ipairs(lines_of(out)) do incoming[path:gsub("\r$", ""):gsub("^[^/]*/", "")] = true end
        shipped.losses(dir, incoming, function(files)
            local lines = {}
            if not files then lines[1] = lang.t("update_lose_unsure") end
            if files and #files > 0 then lines[1] = lang.t("packs_update_changed") end
            for _, file in ipairs(files or {}) do lines[#lines + 1] = "  " .. file end
            callback(lines)
        end)
    end)
end

local function confirm_archive(dir, t, archive, reason, on_complete)
    archive_losses(dir, archive, function(lines, err)
        if not lines then
            os.remove(archive)
            return fail(failed("tar"), err, on_complete)
        end
        local body = with_major(lang.t("update_method_archive", { version = t.name, reason = reason }), t)
        local function pick(yes)
            if yes then return apply_archive(dir, archive, on_complete) end
            os.remove(archive)
            done(on_complete)
        end
        if #lines == 0 then
            return ui_confirm.show(lang.t("update_title"), body, function() pick(true) end, function() pick(false) end, pack_lines())
        end
        ui_choice.show(lang.t("update_title_lose"), body, {
            { label = lang.t("choice_update") },
            { label = lang.t("choice_cancel") }
        }, 2, function(idx) pick(idx == 1) end, pack_lines(lines))
    end)
end

local function download_archive(dir, t, reason, on_complete)
    notify.show(lang.t("update_downloading"), true)
    local temp_dir = os.getenv("TEMP") or os.getenv("TMP") or "/tmp"
    local archive  = utils.join_path(temp_dir, "tachytome_update_" .. tostring(math.floor(mp.get_time() * 1000)) .. ".tar.gz")
    local r        = saved_source().repo
    local urls     = forge.list(r, function(kind) return forge.ref_archive(kind, r, t) end)
    local function get(i, last_err)
        if not urls[i] then
            os.remove(archive)
            return fail(failed("curl"), last_err, on_complete)
        end
        run({"curl", "-fsSL", "-o", archive, urls[i]}, function(ok, _, err)
            if not ok then return get(i + 1, last_err or err) end
            check_daemon(t, function() confirm_archive(dir, t, archive, reason, on_complete) end)
        end)
    end
    get(1)
end

local function update_archive(dir, reason, on_complete)
    if not is_release(version()) then return download_archive(dir, target(version()), reason, on_complete) end
    notify.show(lang.t("update_checking"), true)
    local src = saved_source()
    forge.names(src.repo, "tags", run, function(tags, err)
        if not tags then return fail(failed("curl"), err, on_complete) end
        resolve(version(), tags, src, function(t)
            if not t then return no_release(on_complete) end
            download_archive(dir, t, reason, on_complete)
        end)
    end)
end

function M.source(callback)
    local dir = mp.get_script_directory()
    in_repo(dir, function(ok)
        if not ok then return callback(nil) end
        git_source(dir, function(src)
            git(dir, {"rev-parse", "HEAD"}, function(ok_head, sha)
                if not (src.url and ok_head) then return callback(nil) end
                current_name(dir, function(name)
                    callback({ url = src.url, sha = sha, ref = name })
                end)
            end)
        end)
    end)
end

function M.remote(callback)
    local dir   = mp.get_script_directory()
    local saved = saved_source().repo
    in_repo(dir, function(ok)
        if not ok then return callback(saved) end
        git_source(dir, function(src) callback(src.url and remote.parse(src.url) or saved) end)
    end)
end

function M.versions(callback)
    local function collect(refs, err)
        if not refs then return callback(nil, err) end
        local list    = {}
        local details = {}
        local seen    = {}
        local rels    = releases(refs.tags)
        local function add(name, detail)
            if seen[name] then return end
            seen[name]      = true
            list[#list + 1] = name
            details[name]   = detail
        end
        for _, b in ipairs(refs.branches) do
            if b == "master" then add(b, lang.t("version_branch")) end
        end
        add("latest", lang.t("version_latest"))
        for _, b in ipairs(refs.branches) do add(b, lang.t("version_branch")) end
        for _, r in ipairs(rels) do
            for i = 1, #r.nums - 1 do
                local pin = table.concat(r.nums, ".", 1, i)
                add(pin, lang.t("version_pin", { pin = pin .. string.rep(".x", #r.nums - i), version = r.tag }))
            end
            add(table.concat(r.nums, "."))
        end
        callback(list, nil, details)
    end

    local dir = mp.get_script_directory()
    if not dir then return saved_refs(collect) end
    in_repo(dir, function(is_repo)
        if not is_repo then return saved_refs(collect) end
        git_source(dir, function(src) git_refs(dir, src, collect) end)
    end)
end

function M.follow_latest()
    local dir = mp.get_script_directory()
    if not dir or busy then return end
    in_repo(dir, function(is_repo)
        if not is_repo then return end
        git(dir, {"rev-parse", "--abbrev-ref", "HEAD"}, function(ok, current)
            if not ok or current ~= "master" then return end
            git_source(dir, function(src)
                git_refs(dir, src, function(refs)
                    if not refs then return end
                    resolve("latest", refs.tags, src, function(t)
                        if not t then return end
                        git(dir, {"fetch", src.remote, "+" .. t.ref .. ":" .. t.ref}, function(ok_fetch)
                            if not ok_fetch then return end
                            git(dir, {"rev-parse", "HEAD", "FETCH_HEAD^{commit}"}, function(ok_rev, revs)
                                local head, tag = revs:match("^(%S+)%s+(%S+)$")
                                if not ok_rev or not head or head ~= tag then return end
                                git(dir, {"checkout", "-q", "--detach", "FETCH_HEAD"}, function(ok_checkout, _, err)
                                    if ok_checkout then
                                        mp.msg.info("Switched from master to " .. t.name)
                                    else
                                        mp.msg.warn("Failed to switch from master to " .. t.name .. ": " .. tostring(err))
                                    end
                                end)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)
end

local function newer_release(t)
    if t and t.tag and ver.compare(t.name, ver.current) > 0 then return t.name end
    return nil
end

local function check_branch(dir, src, name, callback)
    git(dir, {"ls-remote", src.remote, "refs/heads/" .. name}, function(ok, out)
        local sha = ok and out:match("^(%x+)")
        if not sha then return callback(nil) end
        local found = name .. " " .. sha:sub(1, 7)
        git(dir, {"cat-file", "-e", sha .. "^{commit}"}, function(known)
            if not known then return callback(found) end
            git(dir, {"merge-base", "--is-ancestor", sha, "HEAD"}, function(contains)
                callback(not contains and found or nil)
            end)
        end)
    end)
end

local function check_git(dir, callback)
    git_source(dir, function(src)
        if not is_release(version()) then return check_branch(dir, src, version(), callback) end
        git_refs(dir, src, function(refs)
            if not refs then return callback(nil) end
            resolve(version(), refs.tags, src, function(t) callback(newer_release(t)) end)
        end)
    end)
end

local function check_archive(callback)
    if not is_release(version()) then return callback(nil) end
    local src = saved_source()
    forge.names(src.repo, "tags", run, function(tags)
        if not tags then return callback(nil) end
        resolve(version(), tags, src, function(t) callback(newer_release(t)) end)
    end)
end

function M.check(callback)
    local dir = mp.get_script_directory()
    if not dir then return callback(nil) end
    in_repo(dir, function(is_repo)
        if is_repo then return check_git(dir, callback) end
        check_archive(callback)
    end)
end

local function announce(available, name)
    M.available = available
    local seen  = utils.join_path(platform.get_state_dir(), "update_seen")
    if file_lines.read_text(seen) == available then return end
    file_lines.write_text(seen, available)
    notify.show(lang.t("update_available", { name = name }), true)
end

function M.check_once()
    if checked or not state.opts.update_check then return end
    checked = true
    M.check(function(name)
        if name then return announce(name, "Tachytome " .. name) end
        newer_daemon(ver.parse(ver.current)[1], function(apply, tag)
            if not apply then return end
            local daemon = lang.t("dep_daemon_name") .. " " .. tag
            announce(daemon, daemon)
        end)
    end)
end

function M.run(on_complete)
    if busy then
        notify.show(lang.t("update_busy"), true, "warn")
        return
    end
    if queue.is_rendering or #queue.jobs > 0 then
        notify.show(lang.t("update_blocked"), true, "warn")
        if on_complete then on_complete() end
        return
    end

    local dir = mp.get_script_directory()
    if not dir then
        notify.show(lang.t("update_no_dir"), true, "error")
        if on_complete then on_complete() end
        return
    end

    busy = true
    check_packs(function()
        in_repo(dir, function(is_repo, reason)
            if is_repo then return update_git(dir, on_complete) end
            update_archive(dir, reason, on_complete)
        end)
    end)
end

return M
