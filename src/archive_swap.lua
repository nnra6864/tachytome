local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local shipped  = require 'src.shipped'

local M = {}

local needed = { "main.lua", "tachytome.conf", "src/state.lua" }

local function at(dir, path)
    return utils.join_path(dir, path)
end

local function is_dir(path)
    local info = utils.file_info(path)
    return info ~= nil and info.is_dir
end

local function shipped_by(dir)
    local out = shipped.read(dir) or {}
    out[shipped.record] = true
    return out
end

local function ships_in(known, path)
    for file in pairs(known) do
        if file:sub(1, #path + 1) == path .. "/" then return true end
    end
    return false
end

local function own_files(dir, new, prefix, known, out)
    for _, name in ipairs(utils.readdir(at(dir, prefix)) or {}) do
        local path  = prefix .. name
        local ships = utils.file_info(at(new, path)) ~= nil
        if is_dir(at(dir, path)) and (ships or ships_in(known, path)) then
            own_files(dir, new, path .. "/", known, out)
        elseif not ships and not known[path] then
            out[#out + 1] = path
        end
    end
    return out
end

local function plan(dir, stage, known)
    local old, new = at(stage, "old"), at(stage, "new")
    local own      = {}
    for _, path in ipairs(own_files(dir, new, "", known, {})) do
        local parent = path:match("^(.*)/")
        if parent then
            platform.ensure_dir(at(new, parent))
            own[#own + 1] = path
        end
    end
    local steps = {}
    for _, name in ipairs(utils.readdir(dir) or {}) do
        if utils.file_info(at(new, name)) or known[name] or ships_in(known, name) then
            steps[#steps + 1] = { at(dir, name), at(old, name) }
        end
    end
    for _, name in ipairs(utils.readdir(new) or {}) do steps[#steps + 1] = { at(new, name), at(dir, name) } end
    for _, path in ipairs(own) do steps[#steps + 1] = { at(old, path), at(dir, path) } end
    return steps
end

local function undo(steps, last)
    local clean = true
    for i = last, 1, -1 do
        local ok, err = os.rename(steps[i][2], steps[i][1])
        if not ok then
            clean = false
            mp.msg.error("Couldn't put back " .. steps[i][1] .. ": " .. tostring(err))
        end
    end
    return clean
end

local function put(from, to)
    if utils.file_info(to) then return false, to .. " is in the way" end
    return os.rename(from, to)
end

function M.prepare(dir)
    local stage = at(dir, ".tachytome-update-" .. tostring(math.floor(mp.get_time() * 1000)))
    platform.ensure_dir(at(stage, "new"))
    platform.ensure_dir(at(stage, "old"))
    return stage
end

function M.complete(stage)
    for _, path in ipairs(needed) do
        local info = utils.file_info(at(at(stage, "new"), path))
        if not info or info.size == 0 then return false end
    end
    return true
end

function M.apply(dir, stage)
    local steps = plan(dir, stage, shipped_by(dir))
    for i, step in ipairs(steps) do
        local ok, err = put(step[1], step[2])
        if not ok then return false, err, undo(steps, i - 1) end
    end
    return true, nil, true
end

return M
