local utils        = require 'mp.utils'
local conf         = require 'src.conf'
local file_lines   = require 'src.file_lines'
local preset_files = require 'src.preset_files'
local preset_refs  = require 'src.preset_refs'
local packs        = require 'src.packs'
local pack_install = require 'src.pack_install'
local resolution   = require 'src.resolution'
local tracks       = require 'src.tracks'
local effects      = require 'src.effects'
local version      = require 'src.version'
local lang         = require 'src.lang'

local M = {
    prefix = "tachytome:"
}

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local index    = {}
for i = 1, #alphabet do index[alphabet:sub(i, i)] = i - 1 end

function M.base64(text)
    local out = {}
    for i = 1, #text, 3 do
        local a, b, c = text:byte(i, i + 2)
        local n       = a * 65536 + (b or 0) * 256 + (c or 0)
        local chars   = {}
        for k = 3, 0, -1 do
            local v      = math.floor(n / 64 ^ k) % 64
            chars[4 - k] = alphabet:sub(v + 1, v + 1)
        end
        if not b then chars[3] = "=" end
        if not c then chars[4] = "=" end
        out[#out + 1] = table.concat(chars)
    end
    return table.concat(out)
end

function M.unbase64(text)
    text = text:gsub("%s", "")
    if #text % 4 ~= 0 or text:find("[^%w+/=]") or text:find("=[^=]") then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local n    = 0
        local pads = 0
        for k = 0, 3 do
            local ch = text:sub(i + k, i + k)
            if ch == "=" then pads = pads + 1 end
            n = n * 64 + (index[ch] or 0)
        end
        local bytes = { math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256 }
        for k = 1, 3 - pads do out[#out + 1] = string.char(bytes[k]) end
    end
    return table.concat(out)
end

local kinds = {
    { ext = "res", key = "resolution", find = function(w) return preset_files.find(resolution.all(), w) end, rename = resolution.rename_refs },
    { ext = "trk", key = "tracks", find = function(w) return preset_files.find(tracks.all(), w) end, rename = tracks.rename_refs },
    { ext = "eff", key = "effects_presets", find = function(w) return effects.preset(w) end, rename = preset_refs.rename_list }
}

local function res_words(text, out)
    local layers = resolution.parse(text or "")
    local function walk(list)
        for _, layer in ipairs(list or {}) do
            if layer.kind == "preset" then
                out[#out + 1] = layer.size
                walk(layer.layers)
            end
        end
    end
    walk(layers)
    return out
end

local function trk_words(text, out)
    local parsed = tracks.parse(text or "")
    local function walk(list)
        for _, layer in ipairs(list or {}) do
            if layer.op == "preset" then
                out[#out + 1] = layer.name
                walk(layer.layers)
            end
        end
    end
    walk(parsed and parsed.layers)
    return out
end

local function eff_words(text, out)
    for entry in (text or ""):gmatch("[^,]+") do
        local name = entry:match("^%s*(.-)%s*$")
        if name ~= "" then out[#out + 1] = name end
    end
    return out
end

local words_of = { res = res_words, trk = trk_words, eff = eff_words }

local function owner(p)
    local pack = packs.split(p.file)
    if not pack then return nil end
    if pack == packs.bundled then return pack, nil end
    local url, kind = pack_install.source(pack)
    if (kind == "git" or kind == "archive") and url ~= "git" then return pack, url end
    return nil
end

local function block_lines(p)
    local lines = file_lines.read(preset_files.path(p.file, "eff")) or {}
    local out   = {}
    for n = p.line + 1, (p.last or p.line + 1) - 1 do
        local line = preset_files.strip(lines[n] or "")
        if line ~= "" then out[#out + 1] = line end
    end
    return out
end

function M.build(name)
    local values = conf.file_options(name)
    local data   = { v = version.current, name = name, set = {}, packs = {} }
    local needed = {}
    for _, kind in ipairs(kinds) do
        local forms   = {}
        local bundled = {}
        local queue   = words_of[kind.ext](values[kind.key], {})
        local seen    = {}
        while #queue > 0 do
            local word = table.remove(queue, 1)
            local p    = kind.find(word:lower())
            if p then
                forms[word:lower()] = p.id
                if not seen[p.id] then
                    seen[p.id]      = true
                    local pack, url = owner(p)
                    if url and not needed[pack] then
                        needed[pack]                = true
                        data.packs[#data.packs + 1] = { name = pack, url = url }
                    elseif not pack then
                        bundled[#bundled + 1] = p
                        if kind.ext ~= "eff" then words_of[kind.ext](p.chain, queue) end
                    end
                end
            end
        end
        if values[kind.key] then values[kind.key] = kind.rename(values[kind.key], forms) end
        if #bundled > 0 then
            data[kind.ext] = {}
            for _, p in ipairs(bundled) do
                local entry = { id = p.id, name = p.name }
                if kind.ext == "eff" then
                    entry.lines = block_lines(p)
                else
                    entry.chain = kind.rename(p.chain, forms)
                end
                data[kind.ext][#data[kind.ext] + 1] = entry
            end
        end
    end
    for _, key in ipairs(conf.keys()) do
        if values[key] and conf.section(key) ~= "devices" then data.set[key] = values[key] end
    end
    return data
end

function M.encode(name)
    return M.prefix .. M.base64(utils.format_json(M.build(name)))
end

local function list_of(v)
    return type(v) == "table" and v or {}
end

function M.decode(code)
    local body = (code or ""):match("^%s*" .. M.prefix .. "(.-)%s*$")
    local text = body and M.unbase64(body)
    local data = text and utils.parse_json(text)
    if type(data) ~= "table" or type(data.name) ~= "string" or type(data.set) ~= "table" then return nil end
    data.v     = type(data.v) == "string" and data.v or nil
    data.packs = list_of(data.packs)
    for _, kind in ipairs(kinds) do data[kind.ext] = list_of(data[kind.ext]) end
    return data
end

local function unique(name, taken)
    local out = name
    local n   = 1
    while taken[out] do
        n   = n + 1
        out = name .. "_" .. n
    end
    taken[out] = true
    return out
end

function M.plan(data, name)
    local plan  = { name = name, values = {}, dropped = {}, files = {}, presets = {}, effects = {}, packs = {} }
    local set   = {}
    local known = {}
    plan.newer  = data.v ~= nil and version.compare(data.v, version.current) > 0
    for key, val in pairs(data.set) do set[key] = val end
    for _, key in ipairs(conf.keys()) do known[key] = true end
    local keys = {}
    for key in pairs(data.set) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        if not known[key] or type(data.set[key]) ~= "string" then plan.dropped[#plan.dropped + 1] = key end
    end
    local installed = {}
    for _, pack in ipairs(packs.all()) do installed[pack] = true end
    for _, pack in ipairs(data.packs) do
        if type(pack) == "table" and type(pack.name) == "string" and type(pack.url) == "string" and not installed[pack.name] then
            plan.packs[#plan.packs + 1] = pack
        end
    end
    for _, kind in ipairs(kinds) do
        local forms = {}
        local taken = {}
        local lines = {}
        local names = {}
        for _, entry in ipairs(data[kind.ext]) do
            if type(entry) == "table" and type(entry.id) == "string" and type(entry.name) == "string" then
                local new               = unique(entry.name:lower(), taken)
                forms[entry.id:lower()] = name .. "/" .. new
                entry.new               = new
                names[#names + 1]       = new
            end
        end
        for _, entry in ipairs(data[kind.ext]) do
            if entry.new then
                if kind.ext == "eff" then
                    if #lines > 0 then lines[#lines + 1] = "" end
                    lines[#lines + 1] = "effect " .. entry.new
                    local shown   = {}
                    for _, line in ipairs(list_of(entry.lines)) do
                        if type(line) == "string" then
                            lines[#lines + 1] = "    " .. line
                            shown[#shown + 1] = line
                        end
                    end
                    plan.effects[#plan.effects + 1] = { name = entry.new, lines = shown }
                    lines[#lines + 1] = "end"
                elseif type(entry.chain) == "string" then
                    lines[#lines + 1] = entry.new .. " = " .. kind.rename(entry.chain, forms)
                end
            end
        end
        local value = set[kind.key]
        if type(value) == "string" then set[kind.key] = kind.rename(value, forms) end
        if #lines > 0 then
            local file                      = name .. "." .. kind.ext
            plan.files[#plan.files + 1]     = { file = file, path = preset_files.path(name, kind.ext), lines = lines }
            plan.presets[#plan.presets + 1] = file .. ": " .. table.concat(names, ", ")
        end
    end
    for _, key in ipairs(conf.keys()) do
        if type(set[key]) == "string" then plan.values[#plan.values + 1] = { key = key, val = set[key] } end
    end
    return plan
end

function M.preset_items(plan)
    local out = {}
    for _, item in ipairs(plan.presets) do out[#out + 1] = item end
    for _, effect in ipairs(plan.effects) do
        out[#out + 1] = effect.name
        for _, line in ipairs(effect.lines) do out[#out + 1] = "  " .. line end
    end
    return out
end

function M.taken(name)
    local out = {}
    if utils.file_info(conf.config_path(name)) then out[#out + 1] = name .. ".conf" end
    for _, kind in ipairs(kinds) do
        if utils.file_info(preset_files.path(name, kind.ext)) then out[#out + 1] = name .. "." .. kind.ext end
    end
    return out
end

function M.write(plan)
    for _, f in ipairs(plan.files) do
        if not file_lines.write(f.path, f.lines) then return false end
    end
    if not utils.file_info(conf.config_path(plan.name)) and not conf.create_config(plan.name) then return false end
    local values = {}
    for _, key in ipairs(conf.keys()) do values[key] = false end
    for _, item in ipairs(plan.values) do values[item.key] = item.val end
    return conf.save_options(plan.name, values)
end

function M.reload()
    packs.check()
    effects.reload_presets()
    resolution.reload()
    tracks.reload()
    lang.load()
end

function M.install(plan, done)
    local failed = {}
    local i      = 0
    local function next_pack()
        i = i + 1
        local pack = plan.packs[i]
        if not pack then return done(failed) end
        pack_install.install(pack.url, function(ok)
            if not ok then failed[#failed + 1] = pack.name end
            next_pack()
        end)
    end
    next_pack()
end

return M
