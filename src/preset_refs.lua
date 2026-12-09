local utils        = require 'mp.utils'
local file_lines   = require 'src.file_lines'
local preset_files = require 'src.preset_files'
local resolution   = require 'src.resolution'
local tracks       = require 'src.tracks'
local effects      = require 'src.effects'
local conf         = require 'src.conf'
local state        = require 'src.state'
local lang         = require 'src.lang'

local M = {}

function M.rename_list(text, forms)
    return (text:gsub("[^,]+", function(entry)
        local head, name, tail = entry:match("^(%s*)(.-)(%s*)$")
        local new              = forms[name:lower()]
        return new and head .. new .. tail
    end))
end

function M.rename_line(line, rewrite)
    local head, body, tail = line:match("^([^=#]*=)([^#]*)(.*)$")
    if not head then return line end
    return head .. rewrite(body) .. tail
end

function M.forms(all, p, name)
    local forms = { [p.id:lower()] = p.file .. "/" .. name }
    if preset_files.find(all, p.name) ~= p then return forms end
    local bare  = name
    local after = false
    for _, other in ipairs(all) do
        if after and other.name == name and not other.disabled then bare = p.file .. "/" .. name end
        if other == p then after = true end
    end
    forms[p.name] = bare
    return forms
end

local kinds = {
    res = { key = "resolution", rename = resolution.rename_refs, chains = true },
    trk = { key = "tracks", rename = tracks.rename_refs, chains = true },
    eff = { key = "effects_presets", rename = M.rename_list }
}

local function preset_ref(kind, other, rewrite)
    local file = other.file .. "." .. kind.ext
    return {
        where = string.format("%s: %s", file, other.name),
        file  = file,
        apply = function()
            for _, current in ipairs(kind.all()) do
                if current.id == other.id then
                    local path       = preset_files.path(current.file, kind.ext)
                    local lines, eol = file_lines.read(path)
                    if not lines or preset_files.definition(lines[current.line] or "") ~= current.name then return false end
                    lines[current.line] = M.rename_line(lines[current.line], rewrite)
                    return file_lines.write(path, lines, eol)
                end
            end
            return false
        end
    }
end

local function session_effects(p, name)
    local list = state.effects
    for _, inst in ipairs(list) do
        if inst.name == p.id then
            return function() effects.rename(list, p.id, p.file .. "/" .. name) end
        end
    end
    return nil
end

function M.collect(kind, p, name)
    local spec  = kinds[kind.ext]
    local key   = spec.key
    local forms = M.forms(kind.all(), p, name)
    local refs  = {}

    local function rewrite(text)
        return spec.rename(text, forms)
    end

    if spec.chains then
        for _, other in ipairs(kind.all()) do
            if other.id ~= p.id and other.file ~= preset_files.builtin and rewrite(other.chain) ~= other.chain then
                refs[#refs + 1] = preset_ref(kind, other, rewrite)
            end
        end
    end

    for _, config in ipairs(conf.configs) do
        local value = conf.file_options(config.name)[key]
        if value and rewrite(value) ~= value then
            local _, file = utils.split_path(conf.config_path(config.name))
            refs[#refs + 1] = {
                where = string.format("%s: %s", file, key),
                file  = file,
                apply = function()
                    if not conf.save_options(config.name, { [key] = rewrite(value) }) then return false end
                    state.rewrite(key, rewrite)
                    return true
                end
            }
        end
    end

    local rename, used
    if spec.chains then
        used = state.uses(key, rewrite)
    else
        rename = session_effects(p, name)
        used   = rename ~= nil
    end
    if used then
        refs[#refs + 1] = {
            where = string.format("%s: %s", lang.t("presets_session"), key),
            apply = function()
                if rename then rename() end
                state.rewrite(key, rewrite)
                return true
            end
        }
    end

    return refs
end

return M
