local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local packs      = require 'src.packs'
local remote     = require 'src.remote'
local forge      = require 'src.forge'

local M = {}

local function record_path(name)
    return utils.join_path(packs.pack_dir(name), ".tachytome.json")
end

local function record(name)
    local data = file_lines.read_json(record_path(name))
    return type(data) == "table" and data or nil
end

local function save_record(name, rec)
    file_lines.write_json(record_path(name), rec)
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
        callback(ok, out, err)
    end)
end

local function git(dir, args, callback)
    local full = { "git", "-C", dir }
    for _, arg in ipairs(args) do full[#full + 1] = arg end
    run(full, callback)
end

function M.hash(text)
    local h = 0
    for i = 1, #text do h = (h * 31 + text:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end

local function walk(dir, prefix, out)
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do out[#out + 1] = prefix .. name end
    for _, name in ipairs(utils.readdir(dir, "dirs") or {}) do
        if name:sub(1, 1) ~= "." then walk(utils.join_path(dir, name), prefix .. name .. "/", out) end
    end
    return out
end

function M.files(dir)
    local out = walk(dir, "", {})
    table.sort(out)
    return out
end

function M.repo(url)
    url = url:match("^%s*(.-)%s*$")
    local _, host, path = url:match("^(%a[%w+.-]*)://([^/]+)/(.+)$")
    if not host then host, path = url:match("^[^@/]+@([^:/]+):(.+)$") end
    if not host then return nil end
    host = host:gsub("^.*@", ""):gsub(":%d+$", "")
    path = path:gsub("/+$", ""):gsub("%.git$", "")
    local name = path:match("^[^/]+/([^/]+)$")
    if not name or name:find("[%s\\=#\"]") or name:sub(1, 1) == "." then return nil end
    return { url = url, host = host, path = path, name = name }
end

local function fetch_json(url, callback)
    run({ "curl", "-fsSL", url }, function(ok, out, err)
        if not ok then return callback(nil, err) end
        callback(utils.parse_json(out))
    end)
end

local function try_kinds(kinds, i, fn, callback, last_err)
    local kind = kinds[i]
    if not kind then return callback(nil, last_err) end
    fn(kind, function(value, err)
        if value then return callback(value, nil, kind) end
        try_kinds(kinds, i + 1, fn, callback, err or last_err)
    end)
end

function M.latest_ref(repo, callback)
    local r = remote.parse(repo.url)
    if not r then return callback(nil, repo.url) end
    try_kinds(forge.kinds(r), 1, function(kind, done)
        local api = forge.api(kind, r)
        if not api then return done(nil) end
        fetch_json(forge.latest(kind, r), function(rel)
            if type(rel) == "table" and type(rel.tag_name) == "string" then return done(rel.tag_name) end
            fetch_json(api, function(info, err)
                if type(info) == "table" and type(info.default_branch) == "string" then return done(info.default_branch) end
                done(nil, err)
            end)
        end)
    end, callback)
end

function M.remove_dir(path, callback)
    if platform.get_platform() == "windows" then
        return run({ "cmd", "/d", "/c", "rmdir", "/s", "/q", (path:gsub("/", "\\")) }, callback)
    end
    run({ "rm", "-rf", path }, callback)
end

local function temp_dir()
    local base = os.getenv("TEMP") or os.getenv("TMP") or "/tmp"
    return utils.join_path(base, "tachytome_pack_" .. tostring(math.floor(mp.get_time() * 1000)))
end

local function download(repo, ref, kind, callback)
    local dir     = temp_dir()
    local archive = dir .. ".tar.gz"
    local url     = forge.archive(kind, remote.parse(repo.url), ref)
    run({ "curl", "-fsSL", "-o", archive, url }, function(ok, _, err)
        if not ok then
            os.remove(archive)
            return callback(nil, err)
        end
        platform.ensure_dir(dir)
        run({ "tar", "-xzf", archive, "--strip-components=1", "-C", dir }, function(ok_tar, _, err_tar)
            os.remove(archive)
            if ok_tar then return callback(dir) end
            M.remove_dir(dir, function() callback(nil, err_tar) end)
        end)
    end)
end

local function read(path)
    return file_lines.read_text(path)
end

local function hashes(dir)
    local out = {}
    for _, file in ipairs(M.files(dir)) do out[file] = M.hash(read(utils.join_path(dir, file)) or "") end
    return out
end

local function compare(from, to, rec)
    local files   = {}
    local changed = {}
    for _, file in ipairs(M.files(from)) do
        local new = read(utils.join_path(from, file))
        local cur = read(utils.join_path(to, file))
        local known = rec.files and rec.files[file]
        if cur ~= new and (not known or known ~= M.hash(new)) then
            files[#files + 1] = file
            if cur and known ~= M.hash(cur) then changed[#changed + 1] = file end
        end
    end
    return files, changed
end

local function copy_files(from, to, files)
    for _, file in ipairs(files) do
        local dir = utils.split_path(utils.join_path(to, file))
        platform.ensure_dir(dir)
        local text = read(utils.join_path(from, file))
        if not text or not file_lines.write_text(utils.join_path(to, file), text) then return false end
    end
    return true
end

function M.has_git(callback)
    run({ "git", "--version" }, function(ok) callback(ok) end)
end

function M.kind(name)
    local dir = packs.pack_dir(name)
    if utils.file_info(utils.join_path(dir, ".git")) then return "git" end
    local rec = record(name)
    if rec and rec.url then return "archive" end
    if name == packs.bundled then return "bundled" end
    return "local"
end

local function git_url(name)
    local lines     = file_lines.read(utils.join_path(packs.pack_dir(name), ".git/config")) or {}
    local in_origin = false
    for _, line in ipairs(lines) do
        local section = line:match("^%s*%[(.-)%]")
        if section then in_origin = section == 'remote "origin"' end
        local url = in_origin and line:match("^%s*url%s*=%s*(%S+)")
        if url then return url end
    end
    return nil
end

function M.source(name)
    local kind = M.kind(name)
    if kind == "git" then return git_url(name) or "git", kind end
    if kind == "archive" then return record(name).url, kind end
    return nil, kind
end

function M.install(url, callback)
    local repo = M.repo(url)
    if not repo then return callback(false, "packs_bad_url", { url = url }) end
    local dest = packs.pack_dir(repo.name)
    if utils.file_info(dest) then return callback(false, "name_taken", { name = repo.name }) end
    platform.ensure_dir(packs.dir())
    M.has_git(function(has)
        if has then
            return run({ "git", "clone", "-q", repo.url, dest }, function(ok, _, err)
                if not ok then return callback(false, "packs_failed", { name = repo.name }, err) end
                callback(true, repo.name)
            end)
        end
        M.latest_ref(repo, function(ref, err, kind)
            if not ref then return callback(false, "packs_failed", { name = repo.name }, err) end
            download(repo, ref, kind, function(dir, err_dl)
                if not dir then return callback(false, "packs_failed", { name = repo.name }, err_dl) end
                local ok = packs.copy_dir(dir, dest)
                if ok then save_record(repo.name, { url = repo.url, ref = ref, files = hashes(dir) }) end
                M.remove_dir(dir, function()
                    if not ok then return callback(false, "packs_failed", { name = repo.name }) end
                    callback(true, repo.name)
                end)
            end)
        end)
    end)
end

local function check_git(name, callback)
    local dir = packs.pack_dir(name)
    git(dir, { "fetch", "-q" }, function(ok, _, err)
        if not ok then return callback({ err = err }) end
        git(dir, { "rev-list", "--count", "HEAD..@{u}" }, function(ok_count, behind, err_count)
            if not ok_count then return callback({ err = err_count }) end
            git(dir, { "status", "--porcelain" }, function(_, status)
                local changed = {}
                for line in status:gmatch("[^\n]+") do
                    if line:sub(1, 2) ~= "??" then changed[#changed + 1] = line:sub(4) end
                end
                callback({
                    update  = tonumber(behind) ~= 0,
                    changed = changed,
                    apply   = function(done)
                        local args = #changed > 0 and { "reset", "-q", "--hard", "@{u}" } or { "merge", "-q", "--ff-only", "@{u}" }
                        git(dir, args, function(ok_apply, _, err_apply) done(ok_apply, err_apply) end)
                    end,
                    finish  = function() end
                })
            end)
        end)
    end)
end

local function check_copy(name, from, rec, finish, callback)
    local to            = packs.pack_dir(name)
    local files, changed = compare(from, to, rec)
    callback({
        update  = #files > 0,
        changed = changed,
        apply   = function(done)
            local ok = copy_files(from, to, files)
            if ok then
                rec.files = hashes(from)
                save_record(name, rec)
            end
            done(ok)
        end,
        finish  = finish
    })
end

function M.check(name, callback)
    local kind = M.kind(name)
    if kind == "git" then return check_git(name, callback) end
    if kind == "bundled" then
        return check_copy(name, packs.bundled_dir(), record(name) or {}, function() end, callback)
    end
    if kind ~= "archive" then return callback({ none = true }) end
    local rec  = record(name)
    local repo = M.repo(rec.url)
    if not repo then return callback({ err = rec.url }) end
    M.latest_ref(repo, function(ref, err, kind)
        if not ref then return callback({ err = err }) end
        download(repo, ref, kind, function(dir, err_dl)
            if not dir then return callback({ err = err_dl }) end
            rec.ref = ref
            check_copy(name, dir, rec, function() M.remove_dir(dir, function() end) end, callback)
        end)
    end)
end

function M.remove(name, callback)
    M.remove_dir(packs.pack_dir(name), function(ok, _, err) callback(ok, err) end)
end

return M
