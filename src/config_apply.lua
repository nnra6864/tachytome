local mp      = require 'mp'
local utils   = require 'mp.utils'
local conf    = require 'src.conf'
local options = require 'src.options'
local effects = require 'src.effects'
local state   = require 'src.state'

local M = {
    rows = {}
}

local sections = {
    output     = true,
    video      = true,
    audio      = true,
    resolution = true,
    tracks     = true,
    effects    = true,
    screenshot = true
}

local dependent = { "quality", "preset" }

local function builtin_dir()
    return utils.join_path(mp.get_script_directory() or "", "presets")
end

local function own(name)
    for _, c in ipairs(conf.configs) do
        if c.name == name and c.exists then return true end
    end
    return false
end

function M.is_builtin(name)
    return not own(name) and utils.file_info(utils.join_path(builtin_dir(), name .. ".conf")) ~= nil
end

function M.names()
    local out = {}
    for _, file in ipairs(utils.readdir(builtin_dir(), "files") or {}) do
        local name = file:match("^(.+)%.conf$")
        if name and not own(name) then out[#out + 1] = name end
    end
    table.sort(out)
    for _, c in ipairs(conf.configs) do
        if c.exists and c.name ~= "user" then out[#out + 1] = c.name end
    end
    return out
end

function M.values(name)
    local path = M.is_builtin(name) and utils.join_path(builtin_dir(), name .. ".conf") or conf.config_path(name)
    local vals = conf.path_options(path)
    local out  = {}
    for _, key in ipairs(conf.keys()) do
        if vals[key] and sections[conf.section(key)] then out[#out + 1] = { key = key, val = vals[key] } end
    end
    return out
end

function M.sync()
    local names = M.names()
    local found = {}
    for _, name in ipairs(names) do found[name] = true end
    local kept = {}
    local seen = {}
    for _, row in ipairs(M.rows) do
        if found[row.name] then
            kept[#kept + 1] = row
            seen[row.name]  = true
        end
    end
    for _, name in ipairs(names) do
        if not seen[name] then kept[#kept + 1] = { name = name, enabled = false } end
    end
    M.rows = kept
    return M.rows
end

local function sets(name)
    local out = {}
    for _, item in ipairs(M.values(name)) do out[item.key] = item.val end
    return out
end

local function stacked(keys)
    local layers = {}
    for _, row in ipairs(M.rows) do
        if row.enabled then layers[#layers + 1] = sets(row.name) end
    end
    local out     = {}
    local encoder = state.config.video_encoder
    for _, key in ipairs(conf.keys()) do
        local val = state.config[key]
        for _, layer in ipairs(layers) do
            local raw  = layer[key]
            local conv = raw and conf.parse_value(key, raw)
            if conv ~= nil and options.valid(key, raw, encoder) then val = conv end
        end
        if key == "video_encoder" then encoder = val end
        if keys[key] then out[#out + 1] = { key = key, val = val } end
    end
    return out
end

local function restack(names)
    local keys = {}
    for _, name in ipairs(names) do
        for key in pairs(sets(name)) do keys[key] = true end
    end
    for _, item in ipairs(stacked(keys)) do state.set(item.key, item.val) end
    for _, key in ipairs(dependent) do
        if not options.valid(key, conf.format(state.opts[key]), state.opts.video_encoder) then
            state.set(key, options.fallback(key, state.opts.video_encoder))
        end
    end
    if keys.effects_presets then effects.seed() end
end

local function invalid_of(name)
    local out = {}
    for _, item in ipairs(M.values(name)) do
        local conv = conf.parse_value(item.key, item.val)
        if conv == nil or not options.valid(item.key, item.val, state.opts.video_encoder) then out[#out + 1] = item end
    end
    return out
end

function M.toggle(i)
    local row = M.rows[i]
    if not row then return nil end
    row.enabled = not row.enabled
    restack({ row.name })
    return row.enabled and invalid_of(row.name) or {}
end

function M.move(i, delta)
    local target = i + delta
    if not M.rows[i] or not M.rows[target] then return false end
    M.rows[i], M.rows[target] = M.rows[target], M.rows[i]
    if M.rows[i].enabled and M.rows[target].enabled then restack({ M.rows[i].name, M.rows[target].name }) end
    return true
end

function M.use(names)
    M.sync()
    local rows, first = {}, {}
    for _, row in ipairs(M.rows) do
        row.enabled    = false
        rows[row.name] = row
    end
    for _, name in ipairs(names) do
        local row = rows[name]
        if not row then return name end
        if not row.enabled then first[#first + 1] = row end
        row.enabled = true
    end
    for _, row in ipairs(M.rows) do
        if not row.enabled then first[#first + 1] = row end
    end
    M.rows = first
    if #names > 0 then restack(names) end
end

function M.reapply()
    M.sync()
    local names = {}
    for _, row in ipairs(M.rows) do
        if row.enabled then names[#names + 1] = row.name end
    end
    if #names > 0 then restack(names) end
end

return M
