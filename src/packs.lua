local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local version    = require 'src.version'
local warnings   = require 'src.warnings'

local M = {
    conf = "pack.conf"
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

function M.list()
    local out = {}
    for _, name in ipairs(utils.readdir(M.dir(), "dirs") or {}) do
        if name:sub(1, 1) ~= "." and not name:find("[%s/\\=#\"]") and not too_new(name) then out[#out + 1] = name end
    end
    table.sort(out)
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

function M.lang_dirs()
    local out = {}
    for _, pack in ipairs(M.list()) do out[#out + 1] = utils.join_path(M.pack_dir(pack), "lang") end
    return out
end

return M
