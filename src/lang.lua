local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local state    = require 'src.state'
local packs    = require 'src.packs'

local M = {
    code = "en"
}

local lang_dir   = utils.join_path(mp.get_script_directory() or "", "lang")
local fallback   = {}
local strings    = {}
local generation = 0
local listener   = nil
local recorded   = nil
local screen     = { list = {}, seen = {} }
local scripts    = { latin = "latn", cyrillic = "cyrl" }

local function user_dir()
    return utils.join_path(platform.get_conf_dir(), "lang")
end

function M.load_data(path)
    local fn, err = loadfile(path, "t", {})
    if not fn then return false, err end
    if setfenv then setfenv(fn, {}) end
    return pcall(fn)
end

local function read_file(dir, code, quiet)
    local path = utils.join_path(dir, code .. ".lua")
    if quiet and not platform.file_exists(path) then return nil end
    local ok, tbl = M.load_data(path)
    if ok and type(tbl) == "table" then return tbl end
    mp.msg.warn("Failed to load language '" .. code .. "': " .. tostring(tbl))
    return nil
end

function M.script_dir()
    return lang_dir
end

M.user_dir = user_dir

function M.merge(old, new)
    if type(old) ~= "table" or type(new) ~= "table" then return new end
    local out = {}
    for k, v in pairs(old) do out[k] = v end
    if #new > 0 then
        for i = #old, 1, -1 do out[i] = nil end
    end
    for k, v in pairs(new) do out[k] = k == "values" and M.merge(old.values, v) or v end
    return out
end

local function load_file(code)
    local dirs = packs.lang_dirs()
    table.insert(dirs, 1, lang_dir)
    dirs[#dirs + 1] = user_dir()

    local out   = {}
    local found = false
    for _, dir in ipairs(dirs) do
        local tbl = read_file(dir, code, true)
        if tbl then
            found = true
            for k, v in pairs(tbl) do out[k] = M.merge(out[k], v) end
        end
    end
    if found then return out end
    mp.msg.warn("Failed to load language '" .. code .. "': no lang/" .. code .. ".lua")
    return nil
end

function M.available()
    local seen  = {}
    local codes = {}
    for _, dir in ipairs({ lang_dir, user_dir() }) do
        for _, name in ipairs(utils.readdir(dir, "files") or {}) do
            local code = name:match("^(.+)%.lua$")
            if code and not seen[code] then
                seen[code]        = true
                codes[#codes + 1] = code
            end
        end
    end
    table.sort(codes)
    return codes
end

local function normalize(tag)
    return (tag:lower():gsub("_", "-"))
end

local function match(text)
    if not text then return nil end
    local codes = {}
    for _, code in ipairs(M.available()) do codes[normalize(code)] = code end
    for word in text:gmatch("[^%s,;:()\"]+") do
        local tag, mod = word:match("^([^.@]+)[^@]*@?(%a*)")
        if tag and tag ~= "C" and tag ~= "POSIX" then
            tag = normalize(tag)
            if scripts[mod] then tag = tag:gsub("^(%a+)", "%1-" .. scripts[mod]) end
            while tag do
                if codes[tag] then return codes[tag] end
                tag = tag:match("^(.+)%-[^-]+$")
            end
        end
    end
    return nil
end

local function env_locale()
    for _, name in ipairs({ "LC_ALL", "LC_MESSAGES", "LANG" }) do
        local val = os.getenv(name)
        if val and val ~= "" then return val end
    end
    return nil
end

local function detect_args()
    local os_name = platform.name
    if os_name == "windows" then
        return {"powershell", "-NoProfile", "-NonInteractive", "-Command", "(Get-UICulture).Name"}
    elseif os_name == "macos" then
        return {"defaults", "read", "-g", "AppleLanguages"}
    end
    return nil
end

local function apply(code)
    fallback = load_file("en") or {}
    M.code   = code
    strings  = code == "en" and fallback or load_file(code) or {}
end

function M.reload()
    apply(M.code)
end

function M.translated()
    return strings
end

local function note(key, path)
    local id = key .. "\0" .. table.concat(path, "\0")
    if recorded.seen[id] then return end
    recorded.seen[id]                 = true
    recorded.list[#recorded.list + 1] = { key = key, path = path }
end

function M.record(on)
    recorded = on and { list = {}, seen = {} } or nil
end

function M.drawn()
    if not recorded then return end
    screen = recorded
    M.record(true)
end

function M.screen()
    local out  = {}
    local seen = {}
    for _, list in ipairs({ screen.list, recorded and recorded.list or {} }) do
        for _, entry in ipairs(list) do
            local id = entry.key .. "\0" .. table.concat(entry.path, "\0")
            if not seen[id] then
                seen[id]      = true
                out[#out + 1] = entry
            end
        end
    end
    return out
end

local function detect(done)
    local token = generation
    local env   = platform.name ~= "windows" and env_locale()
    apply(env and match(env) or "en")
    local args = not env and detect_args()
    if not args then return done() end

    mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(success, result)
        if token ~= generation then return end
        local code = success and result and result.status == 0 and match(result.stdout)
        if not code or code == M.code then return done() end
        apply(code)
        if listener then listener() end
        done()
    end)
end

function M.on_change(fn)
    listener = fn
end

function M.load(on_done)
    local done = on_done or function() end
    generation = generation + 1
    local val  = state.opts.language
    if not val or val == "" or val == "auto" then return detect(done) end
    apply(val)
    done()
end

function M.name(code)
    for _, dir in ipairs({ user_dir(), lang_dir }) do
        local tbl = read_file(dir, code, true)
        if tbl and type(tbl.language_name) == "string" then return tbl.language_name end
    end
    return code
end

function M.display()
    local val = state.opts.language
    if val == "auto" then return val .. " (" .. M.name(M.code) .. ")" end
    return M.name(val)
end

function M.has(key)
    return strings[key] ~= nil or fallback[key] ~= nil
end

function M.lines(key)
    if recorded and (strings[key] or fallback[key]) ~= nil then note(key, {}) end
    for _, tbl in ipairs({ strings, fallback }) do
        local val = tbl[key]
        if type(val) == "string" then return { val } end
        if type(val) == "table" and #val > 0 then return val end
    end
    return {}
end

function M.own_lines(key)
    if strings == fallback then return {} end
    local val = strings[key]
    if type(val) == "string" then return { val } end
    local out = {}
    if type(val) == "table" then
        for i, line in ipairs(val) do out[i] = line end
    end
    return out
end

local function field(tbl, key, path)
    local val = tbl[key]
    for _, k in ipairs(path) do
        if type(val) ~= "table" then return nil end
        val = val[k]
    end
    return val
end

function M.field(key, ...)
    local path = { ... }
    local val  = field(strings, key, path)
    if val == nil then val = field(fallback, key, path) end
    if recorded and val ~= nil then note(key, path) end
    return val
end

local function current(tag)
    local code = normalize(M.code)
    return tag == code or code:sub(1, #tag + 1) == tag .. "-"
end

local function best(tags)
    local found
    for _, tag in ipairs(tags) do
        if tag ~= "" and current(tag) and (not found or #tag > #found) then found = tag end
    end
    return found
end

local function keys(tbl)
    local out = {}
    for k in pairs(tbl) do out[#out + 1] = k end
    return out
end

function M.tag(text)
    local tag, rest = text:match("^%[(%l%l%l?)%]%s+(.+)$")
    if not tag then tag, rest = text:match("^%[(%l%l%l?[_-]%w+)%]%s+(.+)$") end
    if not tag then return nil, text end
    return normalize(tag), rest
end

function M.choose(by_tag)
    local tag = best(keys(by_tag))
    if tag then return by_tag[tag] end
    if by_tag[""] ~= nil then return by_tag[""] end
    return by_tag.en or select(2, next(by_tag))
end

function M.label_text(text)
    if text:sub(1, 2) == "@@" then return nil, text:sub(2) end
    if text:sub(1, 1) == "@" then return text:match("^@(%S*)%s*(.-)$") end
    return nil, text
end

function M.label(by_tag, key)
    local tag = best(keys(by_tag))
    if tag then return by_tag[tag] end
    if key and M.has(key) then return M.t(key) end
    return M.choose(by_tag)
end

function M.pick(lines)
    local blocks = { [""] = {} }
    local order  = {}
    local tag    = ""
    for _, line in ipairs(lines) do
        local marker = line:match("^%s*%[(%l%l%l?)%]%s*$") or line:match("^%s*%[(%l%l%l?[_-]%w+)%]%s*$")
        if marker then
            tag = normalize(marker)
            if not blocks[tag] then
                blocks[tag]       = {}
                order[#order + 1] = tag
            end
        else
            table.insert(blocks[tag], line)
        end
    end
    if #order == 0 then return lines end
    local found = best(order)
    if found then return blocks[found] end
    if #blocks[""] > 0 then return blocks[""] end
    return blocks.en or blocks[order[1]]
end

function M.text(lines)
    local first = lines[1] or ""
    if first:sub(1, 1) ~= "@" then return M.pick(lines) end
    local key, rest = M.label_text(first)
    if key and M.has(key) then return M.lines(key) end
    local out = rest ~= "" and { rest } or {}
    for i = 2, #lines do out[#out + 1] = lines[i] end
    return out
end

function M.t(key, vars)
    local text = strings[key] or fallback[key]
    if recorded and text then note(key, {}) end
    text = text or key
    if not vars then return text end
    return (text:gsub("{([%w_]+)}", function(k)
        if vars[k] ~= nil then return tostring(vars[k]) end
    end))
end

M.load()

return M
