local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'

local M = {}

M.record = ".tachytome.sums"

local unix_hash = [[cd "$1" && shift && find . -name .git -prune -o -name ".tachytome*" -prune -o -type f -exec "$@" {} +]]

local windows_hash = [[
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
$root = (Resolve-Path -LiteralPath %s).ProviderPath.TrimEnd('\', '/')
Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object {
    $path = $_.FullName.Substring($root.Length + 1).Replace('\', '/')
    if ($path -notmatch '(^|/)(\.git|\.tachytome[^/]*)(/|$)') { (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLower() + '  ' + $path }
}]]

local function hash_args(dir)
    if platform.name == "windows" then return { "powershell", "-NoProfile", "-Command", windows_hash:format(platform.ps_quote(dir)) } end
    local args = { "sh", "-c", unix_hash, "sh", dir }
    for _, arg in ipairs(platform.name == "macos" and { "shasum", "-a", "256" } or { "sha256sum" }) do args[#args + 1] = arg end
    return args
end

local function parse(text)
    local out = {}
    for hash, path in ("\n" .. text):gmatch("\n(%x+) [ *]([^\r\n]+)") do
        if #hash == 64 then out[path:gsub("^%./", "")] = hash:lower() end
    end
    return next(out) and out or nil
end

local function hashes(dir, callback)
    mp.command_native_async({
        name           = "subprocess",
        args           = hash_args(dir),
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, result, err)
        if result and result.status == 0 then return callback(parse(result.stdout or "")) end
        mp.msg.warn("Couldn't hash " .. dir .. ": " .. tostring(result and result.stderr or err))
        callback(nil)
    end)
end

function M.read(dir)
    return parse(file_lines.read_text(utils.join_path(dir, M.record)) or "")
end

function M.save(dir, callback)
    hashes(dir, function(found)
        local lines = {}
        for path, hash in pairs(found or {}) do lines[#lines + 1] = hash .. "  " .. path end
        table.sort(lines, function(a, b) return a:sub(67) < b:sub(67) end)
        callback(#lines > 0 and file_lines.write(utils.join_path(dir, M.record), lines))
    end)
end

function M.losses(dir, incoming, callback)
    local known = M.read(dir)
    if not known then return callback(nil) end
    hashes(dir, function(now)
        if not now then return callback(nil) end
        local out = {}
        for path, hash in pairs(now) do
            if known[path] and known[path] ~= hash or not known[path] and incoming[path] then out[#out + 1] = path end
        end
        table.sort(out)
        callback(out)
    end)
end

return M
