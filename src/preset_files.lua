local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local notify     = require 'src.notify'
local lang       = require 'src.lang'
local warnings   = require 'src.warnings'
local packs      = require 'src.packs'

local M = {
    user = "user"
}

function M.path(file, ext)
    if packs.split(file) then return packs.path(file, ext) end
    return utils.join_path(platform.get_conf_dir(), file .. "." .. ext)
end

function M.list(ext)
    local files = {}
    for _, name in ipairs(utils.readdir(platform.get_conf_dir(), "files") or {}) do
        local file = name:match("^(.+)%." .. ext .. "$")
        if file then files[#files + 1] = file end
    end
    table.sort(files)
    return files
end

function M.sources(ext)
    local out = packs.files(ext)
    for _, file in ipairs(M.list(ext)) do out[#out + 1] = { file = file, path = M.path(file, ext) } end
    return out
end

function M.valid_file(name)
    return name:match("^[^%s/\\=#\"]+$") ~= nil
end

function M.find(presets, word, disabled)
    for _, p in ipairs(presets) do
        if p.id:lower() == word and not p.disabled == not disabled then return p end
    end
    for i = #presets, 1, -1 do
        local p = presets[i]
        if p.name == word and not p.disabled == not disabled then return p end
    end
    return nil
end

function M.strip(line)
    return (line:gsub("#.*$", "")):match("^%s*(.-)%s*$")
end

function M.definition(line, block)
    local body = M.strip(line)
    local rest = body:match("^disabled%s+([^=%s].*)$")
    local text = rest or body
    local name = nil
    if block then
        name = text:match("^effect%s+(%S+)$")
    else
        name = text:match("^([^%s=/]+)%s*=")
    end
    return name and name:lower(), rest ~= nil
end

local function paragraph(lines, first, last)
    local top = first
    while file_lines.comment(lines[top - 1]) do top = top - 1 end
    return top, file_lines.blank(lines[top - 1]) and file_lines.blank(lines[last + 1])
end

function M.comment_above(lines, first, last)
    local top, alone = paragraph(lines, first, last)
    if alone and top < first then return top end
    return nil
end

local function comment_text(line)
    return (line:match("^%s*#(.*)$"):gsub("^ ", ""):gsub("%s+$", ""))
end

function M.description(lines, first, block)
    local i = first - 1
    if not block then
        while not file_lines.blank(lines[i]) and not file_lines.comment(lines[i]) do i = i - 1 end
    end
    local out = {}
    while file_lines.comment(lines[i]) do
        table.insert(out, 1, comment_text(lines[i]))
        i = i - 1
    end
    return out
end

function M.descriptions(presets, ext, block)
    local files = {}
    local out   = {}
    for _, p in ipairs(presets) do
        if p.file and p.line then
            if files[p.file] == nil then files[p.file] = file_lines.read(M.path(p.file, ext)) or false end
            out[p] = files[p.file] and lang.text(M.description(files[p.file], p.line, block)) or {}
        end
    end
    return out
end

local function parse_lines(spec)
    return function(path, file, upsert)
        local lines = file_lines.read(path)
        if not lines then return end
        for n, line in ipairs(lines) do
            local where   = string.format("%s.%s:%d", file, spec.ext, n)
            local content = M.strip(line)
            if content ~= "" then
                local rest        = content:match("^disabled%s+([^=%s].*)$")
                local name, chain = (rest or content):match("^([^%s=/]+)%s*=%s*(.+)$")
                local word        = name and name:lower()
                if not word or not spec.valid_name(word) then
                    notify.config(spec.ext, "warn_invalid_line", { where = where, line = content })
                else
                    upsert({ name = word, file = file, chain = chain, where = where, line = n, disabled = rest ~= nil })
                end
            end
        end
    end
end

function M.store(spec)
    local store   = {}
    local presets = {}
    local parse   = spec.parse or parse_lines(spec)

    local function upsert(preset)
        preset.id = preset.file .. "/" .. preset.name
        for i, p in ipairs(presets) do
            if p.id == preset.id then
                notify.config(spec.ext, "warn_redefined", { name = preset.name, where = preset.where })
                presets[i] = preset
                return
            end
        end
        presets[#presets + 1] = preset
    end

    function store.reload()
        warnings.clear(spec.ext)
        presets = {}
        for _, src in ipairs(M.sources(spec.ext)) do parse(src.path, src.file, upsert) end
    end

    function store.all()
        return presets
    end

    function store.find(word, disabled)
        return M.find(presets, word, disabled)
    end

    function store.list()
        local list = {}
        for _, p in ipairs(presets) do
            if not p.disabled then list[#list + 1] = p end
        end
        return list
    end

    function store.labelled()
        local list  = store.list()
        local count = {}
        for _, p in ipairs(list) do count[p.name] = (count[p.name] or 0) + 1 end
        for _, p in ipairs(list) do p.label = count[p.name] > 1 and store.find(p.name) ~= p and p.id or p.name end
        return list
    end

    return store
end

function M.span(lines, first, last)
    local top, alone = paragraph(lines, first, last)
    if not alone then return first, last end
    if lines[last + 1] then
        last = last + 1
    elseif lines[top - 1] then
        top = top - 1
    end
    return top, last
end

return M
