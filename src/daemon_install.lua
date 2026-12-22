local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local forge      = require 'src.forge'
local remote     = require 'src.remote'
local ver        = require 'src.version'

local M = {}

local repo  = "tachytome-cli"
local archs = {
    x64     = "x86_64",
    x86_64  = "x86_64",
    amd64   = "x86_64",
    arm64   = "aarch64",
    aarch64 = "aarch64"
}

local function run(args, callback)
    mp.command_native_async({ name = "subprocess", args = args, playback_only = false, capture_stdout = true, capture_stderr = true }, function(ok, result, err)
        callback(ok and result and result.status == 0, result and result.stdout or "", result and result.stderr or err)
    end)
end

function M.path()
    if platform.name == "windows" then return utils.join_path(os.getenv("LOCALAPPDATA") or "", "Programs\\tachytome\\tachytome.exe") end
    return utils.join_path(os.getenv("HOME") or "", ".local/bin/tachytome")
end

local function system_path()
    if platform.name == "windows" then return utils.join_path(os.getenv("ProgramFiles") or "", "tachytome\\tachytome.exe") end
    return "/usr/local/bin/tachytome"
end

function M.find()
    for _, path in ipairs({ M.path(), system_path() }) do
        if platform.file_exists(path) then return path end
    end
    return nil
end

function M.arch()
    local name = type(jit) == "table" and jit.arch or os.getenv("PROCESSOR_ARCHITECTURE") or ""
    return archs[name:lower()]
end

function M.asset(os_name, arch)
    return string.format("tachytome-%s-%s%s", os_name, arch, os_name == "windows" and ".exe" or "")
end

function M.pick(tags, major)
    local best = nil
    for _, tag in ipairs(tags) do
        local nums = ver.parse(tag)
        if nums and (nums[1] == major or nums[1] == 0) and (not best or ver.newer(nums, best.nums)) then best = { tag = tag, nums = nums } end
    end
    return best and best.tag
end

function M.hash_of(sums, name)
    for hash, file in sums:gmatch("(%x+)%s+%*?([^\r\n]+)") do
        if #hash == 64 and file == name then return hash:lower() end
    end
    return nil
end

function M.repo_of(r)
    return remote.parse(r.web:gsub("[^/]+$", repo))
end

local function hash_args(path)
    if platform.name == "windows" then return { "certutil", "-hashfile", path, "SHA256" } end
    if platform.name == "macos" then return { "shasum", "-a", "256", path } end
    return { "sha256sum", path }
end

local function place(temp, callback)
    local path = M.path()
    if platform.name == "windows" then
        os.remove(path .. ".old")
        if platform.file_exists(path) then os.rename(path, path .. ".old") end
        return callback(file_lines.replace(temp, path))
    end
    run({ "chmod", "+x", temp }, function(ok, _, err)
        if not ok then return callback(false, err) end
        callback(file_lines.replace(temp, path))
    end)
end

local function download(r, kind, tag, callback)
    local name = M.asset(platform.name, M.arch())
    local temp = M.path() .. ".new"
    platform.ensure_dir((utils.split_path(temp)))
    local function fail(err)
        os.remove(temp)
        callback(false, err)
    end
    run({ "curl", "-fsSL", forge.release_file(kind, r, tag, "SHA256SUMS") }, function(ok, sums, err)
        local want = ok and M.hash_of(sums, name)
        if not want then return fail(ok and "SHA256SUMS has no " .. name or err) end
        run({ "curl", "-fsSL", "-o", temp, forge.release_file(kind, r, tag, name) }, function(ok_file, _, err_file)
            if not ok_file then return fail(err_file) end
            run(hash_args(temp), function(ok_hash, out, err_hash)
                if not ok_hash then return fail(err_hash) end
                if not out:lower():find(want, 1, true) then return fail(name .. " doesn't match SHA256SUMS") end
                place(temp, function(placed, err_place)
                    if not placed then return fail(err_place) end
                    callback(true)
                end)
            end)
        end)
    end)
end

function M.install(from, callback)
    if not M.arch() then return callback(false, "no build for this CPU") end
    local r = M.repo_of(from)
    forge.names(r, "tags", run, function(tags, err, kind)
        if not tags then return callback(false, err) end
        local tag = M.pick(tags, ver.parse(ver.current)[1])
        if not tag then return callback(false, "no release at " .. r.web) end
        download(r, kind, tag, callback)
    end)
end

return M
