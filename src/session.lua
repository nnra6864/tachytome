local conf    = require 'src.conf'
local effects = require 'src.effects'
local state   = require 'src.state'

local M = {}

local base = {}

local function effect_name(inst)
    local p = effects.preset(inst.name)
    if p and effects.preset(p.name) == p then return p.name end
    return inst.name
end

local function presets_text(raw)
    local names = {}
    local seen  = {}
    for entry in raw:gmatch("[^,]+") do
        local p = effects.preset(entry:match("^%s*(.-)%s*$"))
        if p and not seen[p.id] then
            seen[p.id]        = true
            names[#names + 1] = effect_name({ name = p.id })
        end
    end
    return table.concat(names, ",")
end

function M.values()
    local vals = {}
    for key, val in pairs(state.opts) do vals[key] = conf.format(val) end
    local names = {}
    for _, inst in ipairs(state.effects) do names[#names + 1] = effect_name(inst) end
    vals.effects_enabled    = conf.format(state.effects_enabled)
    vals.effects_presets    = table.concat(names, ",")
    vals.resolution_enabled = conf.format(state.resolution_enabled)
    vals.resolution         = state.resolution
    vals.tracks             = state.tracks
    return vals
end

function M.format(key, val)
    if key == "effects_presets" then return presets_text(tostring(val)) end
    return conf.format(val)
end

function M.refresh()
    base = {}
    for key, val in pairs(conf.resolve("user", {})) do base[key] = M.format(key, val) end
end

function M.changed()
    local out = {}
    for key, val in pairs(M.values()) do
        if base[key] ~= nil and base[key] ~= val then out[key] = true end
    end
    return out
end

return M
