local mp         = require 'mp'
local utils      = require 'mp.utils'
local file_lines = require 'src.file_lines'
local platform   = require 'src.platform'
local fmt        = require 'src.fmt'

local M = {}

M.containers = { "mkv", "mp4", "webm", "mov", "m4v", "avi", "ts", "flv", "wmv", "mka", "opus", "ogg", "oga", "m4a", "mp3", "aac", "flac", "wav" }

local known_exts = {}
for _, ext in ipairs(M.containers) do known_exts[ext] = true end

local origins = {}

local function replace_spaces(name, replacement)
    return (name:gsub(" ", (replacement:gsub("%%", "%%%%"))))
end

local function dir_key(dir)
    if not dir:match("^[/\\]") and not dir:match("^%a:[/\\]") then dir = utils.join_path(utils.getcwd() or "", dir) end
    dir = dir:gsub("[/\\]+", "/"):gsub("/%./", "/"):gsub("/%.$", "")
    local parts = {}
    for part in dir:gmatch("[^/]+") do
        if part == ".." and #parts > 0 and parts[#parts] ~= ".." and not parts[#parts]:match("^%a:$") then
            parts[#parts] = nil
        elseif part ~= ".." or #parts > 0 then
            parts[#parts + 1] = part
        end
    end
    return (dir:match("^/") and "/" or "") .. table.concat(parts, "/")
end

function M.is_url(path)
    return path ~= nil and path:match("^%a[%w+.-]*://") ~= nil
end

function M.absolute(path)
    if not path or path == "" or path == "-" or M.is_url(path) or path:match("^[/\\]") or path:match("^%a:") then return path end
    local cwd = mp.get_property("working-directory") or utils.getcwd() or ""
    if cwd == "" then return path end
    return utils.join_path(cwd, (path:gsub("^%.[/\\]", "")))
end

local reserved = { con = true, prn = true, aux = true, nul = true }
for i = 1, 9 do
    reserved["com" .. i] = true
    reserved["lpt" .. i] = true
end

local function clean_title(title)
    local name = title:gsub("[/\\:*?\"<>|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if reserved[name:match("^[^%.]*"):gsub("%s+$", ""):lower()] then return "_" .. name end
    return name
end

local function url_file(url)
    local name = ""
    for part in url:gsub("[?#].*$", ""):gsub("^%a[%w+.-]*://", ""):gmatch("[^/]+") do
        local clean = clean_title((part:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)))
        if clean ~= "" then name = clean end
    end
    return name
end

local function titled(base, file, title)
    if not title or title == "" or title == file or clean_title(title) == "" then return base end
    local name      = clean_title(title)
    local stem, ext = name:match("^(.+)%.([^%.]+)$")
    if stem and known_exts[ext:lower()] then return stem end
    return name
end

function M.set_origin(path, file)
    origins[M.key(path)] = file
end

function M.origin(path)
    return path and origins[M.key(path)] or path
end

function M.source(input_path, title)
    input_path = M.origin(input_path)
    if not M.is_url(input_path) then
        local name = input_path:match("([^/\\]+)$") or ""
        return utils.split_path(input_path), titled(name:match("^(.*)%.[^%.]+$") or name, name, title), name:match("^.+(%..+)$"), true
    end
    local file = url_file(input_path)
    local base = titled(file:match("^(.*)%.[^%.]+$") or file, file, title)
    local cwd  = utils.getcwd() or ""
    if cwd ~= "" and not cwd:match("[/\\]$") then cwd = cwd .. "/" end
    return cwd, base, file:match("^.+(%..+)$"), false
end

function M.source_dir(input_path)
    if not input_path or input_path == "" then return nil end
    return (M.source(input_path))
end

local function resolve_absolute_path_base(custom, opts, input_path, container, title)
    if not input_path or input_path == "" then return "" end

    local input_dir, base_name, input_ext, is_local = M.source(input_path, title)

    local default_ext = container or (opts.container ~= "" and opts.container or (input_ext or ".mkv"))
    if default_ext:sub(1,1) ~= "." then default_ext = "." .. default_ext end

    local base_output_dir = (opts.output_dir == "") and input_dir or platform.expand_path(opts.output_dir)
    if not base_output_dir:match("[/\\]$") then base_output_dir = base_output_dir .. "/" end

    local function suffix(dir)
        return is_local and dir_key(dir) == dir_key(input_dir) and opts.suffix or ""
    end

    if not custom or custom == "" then
        return M.absolute(utils.join_path(base_output_dir, replace_spaces(base_name .. suffix(base_output_dir), opts.space_replacement) .. default_ext))
    end

    local custom_mod = custom
    local explicit_relative = false

    if custom_mod:match("^%./") or custom_mod:match("^%.\\") then
        custom_mod        = input_dir .. custom_mod:sub(3)
        explicit_relative = true
    end

    local target_dir, target_name
    if custom_mod:match("[/\\]") then
        target_dir, target_name = custom_mod:match("^(.*[/\\])([^/\\]*)$")
    else
        target_dir = ""
        target_name = custom_mod
    end

    local function is_absolute(p) return p:match("^/") or p:match("^%a:[/\\]") or p:match("^~") end

    if target_dir == "" then
        target_dir = base_output_dir
    elseif not is_absolute(target_dir) and not explicit_relative then
        target_dir = base_output_dir .. target_dir
    end

    target_dir = platform.expand_path(target_dir)
    if not target_dir:match("[/\\]$") then target_dir = target_dir .. "/" end

    if target_name == "" then
        target_name = base_name .. suffix(target_dir) .. default_ext
    else
        local user_ext = target_name:match("%.([a-zA-Z0-9]+)$")
        if not (user_ext and known_exts[user_ext:lower()]) then
            target_name = target_name .. default_ext
        end
    end

    return M.absolute(utils.join_path(target_dir, replace_spaces(target_name, opts.space_replacement)))
end

function M.title(path)
    if M.is_url(path) then return mp.get_property("media-title") end
    local forced = mp.get_property("force-media-title")
    return forced ~= "" and forced or nil
end

function M.resolve_absolute_path(custom, opts, container)
    local path = mp.get_property("path")
    return resolve_absolute_path_base(custom, opts, path, container, path and M.title(path))
end

function M.resolve_absolute_path_for(custom, opts, input_path, container, title)
    return resolve_absolute_path_base(custom, opts, input_path, container, title)
end

local function path_under(path, dir, windows)
    if not dir or dir == "" then return nil end
    dir = dir:gsub("[/\\]+$", "")
    local head = path:sub(1, #dir)
    if windows then
        head = head:gsub("/", "\\"):lower()
        dir  = dir:gsub("/", "\\"):lower()
    end
    local rest = path:sub(#dir + 1)
    if head ~= dir or not rest:match("^[/\\]") then return nil end
    return rest
end

function M.shorten_dirs(path, length, windows)
    local seps       = windows and "/\\" or "/"
    local head, name = path:match("^(.-)([^" .. seps .. "]*[" .. seps .. "]*)$")
    head             = head:gsub("[^" .. seps .. "]+", function(part)
        if windows and part:match("^%a:$") then return part end
        return fmt.shorten(part, length)
    end)
    return head .. name
end

function M.display_path(path, input_path, full)
    if not path or path == "" then return "" end
    local windows       = platform.get_platform() == "windows"
    local style, length = "full", nil
    if not full and M.style then style, length = M.style() end
    if style == "absolute" then
        if not path:match("^[/\\]") and not path:match("^%a:[/\\]") then path = utils.join_path(utils.getcwd() or "", path) end
        return windows and (path:gsub("/", "\\")) or path
    end
    local home       = os.getenv(windows and "USERPROFILE" or "HOME")
    local input_dir  = M.absolute(M.source_dir(input_path))
    local best       = path
    local candidates = {
        { prefix = ".", rest = path_under(path, input_dir, windows) },
        { prefix = "~", rest = path_under(path, home, windows) },
    }
    for _, c in ipairs(candidates) do
        if c.rest and fmt.text_len(c.prefix .. c.rest) < fmt.text_len(best) then best = c.prefix .. c.rest end
    end
    if windows then best = best:gsub("/", "\\") end
    if style == "last" then return best:match(windows and "([^/\\]*)[/\\]*$" or "([^/]*)/*$") end
    return M.shorten_dirs(best, style == "short" and length or 0, windows)
end

function M.key(path)
    local key = M.is_url(path) and path:gsub("[/\\]+", "/") or dir_key(path)
    return platform.get_platform() == "linux" and key or key:lower()
end

function M.same_path(a, b)
    if not a or not b then return false end
    return M.key(a) == M.key(b)
end

function M.sources(settings)
    if not settings.joined then return { settings.input_file } end
    local out = {}
    for i, clip in ipairs(settings.joined) do out[i] = clip.path end
    return out
end

function M.reads(settings, files)
    for _, file in ipairs(type(files) == "table" and files or { files }) do
        if M.same_path(settings.input_file, file) then return true end
        for _, clip in ipairs(settings.joined or {}) do
            if M.same_path(clip.path, file) then return true end
        end
    end
    return false
end

function M.share_file(a, b)
    return M.same_path(a.output_file, b.input_file) or M.same_path(a.input_file, b.output_file) or M.same_path(a.output_file, b.output_file)
end

function M.get_history_path()
    return utils.join_path(platform.get_state_dir(), "history.json")
end

function M.read_history()
    local parsed = file_lines.read_json(M.get_history_path())
    if type(parsed) == "table" then return parsed end
    return {}
end

function M.add_to_history(history_table, input)
    if history_table[#history_table] == input then return end
    table.insert(history_table, input)
    while #history_table > 100 do
        table.remove(history_table, 1)
    end
end

function M.save_history(history_table)
    file_lines.write_json(M.get_history_path(), history_table)
end

return M
