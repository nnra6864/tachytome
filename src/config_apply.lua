local conf    = require 'src.conf'
local options = require 'src.options'
local effects = require 'src.effects'
local state   = require 'src.state'

local M = {}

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

function M.names()
    local out = {}
    for _, c in ipairs(conf.configs) do
        if c.exists and c.name ~= "user" then out[#out + 1] = c.name end
    end
    return out
end

function M.values(name)
    local vals = conf.file_options(name)
    local out  = {}
    for _, key in ipairs(conf.keys()) do
        if vals[key] and sections[conf.section(key)] then out[#out + 1] = { key = key, val = vals[key] } end
    end
    return out
end

function M.apply(name)
    local applied = {}
    local invalid = {}
    for _, item in ipairs(M.values(name)) do
        local conv = conf.parse_value(item.key, item.val)
        if conv ~= nil and options.valid(item.key, item.val, state.opts.video_encoder) then
            state.set(item.key, conv)
            applied[item.key] = true
        else
            invalid[#invalid + 1] = item
        end
    end
    for _, key in ipairs(dependent) do
        if not options.valid(key, conf.format(state.opts[key]), state.opts.video_encoder) then
            state.set(key, options.fallback(key, state.opts.video_encoder))
        end
    end
    if applied.effects_presets then effects.seed() end
    return applied, invalid
end

return M
