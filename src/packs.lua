local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local version    = require 'src.version'
local warnings   = require 'src.warnings'

local M = {
    conf    = "pack.conf",
    bundled = "tachytome"
}

function M.dir()
    return utils.join_path(platform.get_conf_dir(), "packs")
end

function M.pack_dir(pack)
    return utils.join_path(M.dir(), pack)
end

function M.min_version(pack)
    for _, line in ipairs(file_lines.read(utils.join_path(M.pack_dir(pack), M.conf)) or {}) do
        local val = line:match("^%s*min_version%s*=%s*(%S+)%s*$")
        if val then return val end
    end
    return nil
end

local function too_new(pack)
    local min = M.min_version(pack)
    return min ~= nil and version.compare(min, version.current) > 0
end

function M.all()
    local out = {}
    for _, name in ipairs(utils.readdir(M.dir(), "dirs") or {}) do
        if name:sub(1, 1) ~= "." and not name:find("[%s/\\=#\"]") then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

function M.list()
    local out = {}
    for _, name in ipairs(M.all()) do
        if not too_new(name) then out[#out + 1] = name end
    end
    return out
end

function M.check()
    local notify = require 'src.notify'
    warnings.clear("packs")
    for _, name in ipairs(utils.readdir(M.dir(), "dirs") or {}) do
        if name:sub(1, 1) ~= "." and too_new(name) then
            notify.config("packs", "warn_pack_version", { name = name, version = M.min_version(name) })
        end
    end
end

function M.split(id)
    return id:match("^([^/]+)/([^/]+)$")
end

function M.path(id, ext)
    local pack, file = M.split(id)
    if not pack then return nil end
    return utils.join_path(M.pack_dir(pack), file .. "." .. ext)
end

function M.files(ext)
    local out = {}
    for _, pack in ipairs(M.list()) do
        local names = {}
        for _, name in ipairs(utils.readdir(M.pack_dir(pack), "files") or {}) do
            local file = name:match("^(.+)%." .. ext .. "$")
            if file and not file:find("/") then names[#names + 1] = file end
        end
        table.sort(names)
        for _, file in ipairs(names) do
            local id      = pack .. "/" .. file
            out[#out + 1] = { file = id, path = M.path(id, ext) }
        end
    end
    return out
end

function M.bundled_dir()
    return utils.join_path(utils.join_path(mp.get_script_directory() or "", "packs"), M.bundled)
end

function M.bundled_path(ext)
    for _, name in ipairs(utils.readdir(M.bundled_dir(), "files") or {}) do
        if name:match("%." .. ext .. "$") then return utils.join_path(M.bundled_dir(), name) end
    end
    return nil
end

function M.copy_dir(from, to)
    platform.ensure_dir(to)
    for _, name in ipairs(utils.readdir(from, "files") or {}) do
        local data = file_lines.read_text(utils.join_path(from, name))
        if not data or not file_lines.write_text(utils.join_path(to, name), data) then return false end
    end
    for _, name in ipairs(utils.readdir(from, "dirs") or {}) do
        if not M.copy_dir(utils.join_path(from, name), utils.join_path(to, name)) then return false end
    end
    return true
end

function M.has_bundled()
    return utils.file_info(M.pack_dir(M.bundled)) ~= nil
end

function M.install_bundled()
    if M.has_bundled() then return true end
    local tmp = M.pack_dir("." .. M.bundled .. ".tmp")
    if not M.copy_dir(M.bundled_dir(), tmp) then return false end
    return os.rename(tmp, M.pack_dir(M.bundled)) == true or M.has_bundled()
end

function M.lang_dirs()
    local out = {}
    for _, pack in ipairs(M.list()) do out[#out + 1] = utils.join_path(M.pack_dir(pack), "lang") end
    return out
end

return M
