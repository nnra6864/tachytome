local mp       = require 'mp'
local utils    = require 'mp.utils'
local common   = require 'src.common'
local warnings = require 'src.warnings'

local M = {
    builtin_path = utils.join_path(mp.get_script_directory() or "", "tachytome.conf"),
    user_path    = nil,
    menu_lines   = {},
    configs      = {},
    hold         = false,
    validate     = nil,
    fallback     = nil
}

local identifier = "tachytome"
local reserved   = { ["default.conf"] = true, ["user.conf"] = true }
local defaults   = nil
local override   = nil
local origins    = {}
local dependent  = { "quality", "preset" }

local function typeconv(default, val)
    if type(default) == "boolean" then
        if val == "yes" then return true end
        if val == "no" then return false end
        return nil
    end
    if type(default) == "number" then return tonumber(val) end
    return val
end

local function warn(msg, key, vars)
    if override then return end
    if not warnings.muted then mp.msg.warn(msg) end
    warnings.add("conf", key, vars)
end

local function warn_reason(where, key, val, reason)
    warn(where .. " invalid value '" .. val .. "' for key '" .. key .. "', " .. reason .. ", ignoring", "warn_bad_value_reason", { where = where, key = key, value = val, reason = reason })
end

local function set_opt(opts, key, val, where, builtin)
    if opts[key] == nil then
        return warn(where .. " unknown key '" .. key .. "', ignoring", "warn_unknown_key", { where = where, key = key })
    end
    local conv = typeconv(opts[key], val)
    if conv == nil then
        return warn(where .. " invalid value '" .. val .. "' for key '" .. key .. "', ignoring", "warn_bad_value", { where = where, key = key, value = val })
    end
    if M.validate then
        local ok, reason = M.validate(key, val)
        if not ok then return warn_reason(where, key, val, reason) end
    end
    opts[key]    = conv
    origins[key] = not builtin and where or nil
end

local function check_dependent(opts)
    if not M.validate then return end
    for _, key in ipairs(dependent) do
        local val        = M.format(opts[key])
        local ok, reason = M.validate(key, val, opts.video_encoder)
        if not ok then
            if origins[key] then warn_reason(origins[key], key, val, reason) end
            opts[key] = M.fallback(key, opts.video_encoder)
        end
    end
end

local function overridden(path, key)
    return override and path == override.path and override.values[key] ~= nil
end

local function apply_override(path, opts, name)
    if not override or path ~= override.path then return end
    for key, val in pairs(override.values) do
        if val then set_opt(opts, key, val, name) end
    end
end

function M.config_path(name)
    return utils.join_path(common.get_conf_dir(), name .. ".conf")
end

function M.order_path()
    return utils.join_path(mp.command_native({"expand-path", "~~/script-opts"}), "tachytome.conf")
end

local function parse_configs(val, where)
    local list = {}
    local seen = {}
    for entry in val:gmatch("[^,]+") do
        local name    = entry:match("^%s*(.-)%s*$")
        local enabled = name:sub(1, 1) ~= "!"
        if not enabled then name = name:sub(2):match("^%s*(.-)$") end
        name = name:gsub("%.conf$", "")
        if name == "user" then
            seen[name]      = true
            list[#list + 1] = { name = name, enabled = true, exists = true }
        elseif name ~= "" and not seen[name] and not reserved[name .. ".conf"] then
            seen[name]      = true
            list[#list + 1] = { name = name, enabled = enabled, exists = common.file_exists(M.config_path(name)), where = where }
        end
    end
    return list, seen
end

local function discover_configs(list, seen)
    local found = {}
    for _, file in ipairs(utils.readdir(common.get_conf_dir(), "files") or {}) do
        local name = file:match("^(.+)%.conf$")
        if name and not reserved[file] and not seen[name] then found[#found + 1] = name end
    end
    table.sort(found)
    for _, name in ipairs(found) do
        list[#list + 1] = { name = name, enabled = false, exists = true }
    end
    return list
end

local function parse_file(path, name, opts, chunks, mode)
    local menu_lines = {}
    chunks[#chunks + 1] = menu_lines
    if override and path == override.path then override.loaded = true end
    local f = io.open(path, "r")
    if not f then return apply_override(path, opts, name) end

    local depth = 0
    local n     = 0
    for raw in f:lines() do
        n = n + 1
        local line    = raw:gsub("\r$", "")
        local content = line
        local hash    = content:find("#", 1, true)
        if hash then content = content:sub(1, hash - 1) end
        content = content:match("^%s*(.-)%s*$")
        local where = name .. ":" .. n

        local eq = line:find("=", 1, true)
        if depth == 0 and eq and line:sub(1, 1) ~= "#" and not content:find("^menu%s") then
            local key = line:sub(1, eq - 1)
            if key ~= "configs" then
                if not overridden(path, key) then set_opt(opts, key, line:sub(eq + 1), where, mode == "builtin") end
            else
                local order = common.display_path(M.order_path())
                warn(where .. " configs moved to " .. order .. ", ignoring", "warn_configs_moved", { where = where, path = order })
            end
        elseif content ~= "" or not line:find("%S") then
            menu_lines[#menu_lines + 1] = { text = content, where = where }
            if content:find("{$") then
                depth = depth + 1
            elseif content == "}" and depth > 0 then
                depth = depth - 1
            end
        end
    end
    f:close()
    apply_override(path, opts, name)
end

local function apply_script_opts(opts)
    local prefix = identifier .. "-"
    for key, val in pairs(mp.get_property_native("options/script-opts") or {}) do
        if key:sub(1, #prefix) == prefix then
            set_opt(opts, key:sub(#prefix + 1), val, "script-opts:")
        end
    end
end

local function read_lines(path)
    local lines = {}
    local f = io.open(path, "r")
    if not f then return lines end
    for line in f:lines() do lines[#lines + 1] = line:gsub("\r$", "") end
    f:close()
    return lines
end

local function read_order()
    local list  = {}
    local seen  = {}
    local found = false
    for i, raw in ipairs(read_lines(M.order_path())) do
        local hash    = raw:find("#", 1, true)
        local content = (hash and raw:sub(1, hash - 1) or raw):match("^%s*(.-)%s*$")
        local where   = "tachytome.conf:" .. i
        if content:sub(1, 8) == "configs=" and found then
            warn(where .. " configs already set, ignoring", "warn_configs_twice", { where = where })
        elseif content:sub(1, 8) == "configs=" then
            found      = true
            list, seen = parse_configs(content:sub(9), where)
        elseif content ~= "" and not M.hold then
            warn(where .. " only configs goes in tachytome.conf, ignoring", "warn_order_line", { where = where, line = content })
        end
    end
    if not seen.user then
        list[#list + 1] = { name = "user", enabled = true, exists = true }
        seen.user       = true
    end
    return list, seen
end

local function configs_line(lines)
    for i, line in ipairs(lines) do
        if line:sub(1, 8) == "configs=" then return i end
    end
    return nil
end

local function option_rows(lines)
    local rows  = {}
    local depth = 0
    for i, line in ipairs(lines) do
        local content = line
        local hash    = content:find("#", 1, true)
        if hash then content = content:sub(1, hash - 1) end
        content = content:match("^%s*(.-)%s*$")
        local eq = line:find("=", 1, true)
        if depth == 0 and eq and line:sub(1, 1) ~= "#" and not content:find("^menu%s") then
            rows[#rows + 1] = { i = i, key = line:sub(1, eq - 1), val = line:sub(eq + 1) }
        elseif content:find("{$") then
            depth = depth + 1
        elseif content == "}" and depth > 0 then
            depth = depth - 1
        end
    end
    return rows
end

local function write_lines(path, lines, key)
    common.ensure_dir(common.get_conf_dir())
    local f = io.open(path, "w")
    if not f then
        mp.msg.warn("Failed to write " .. key .. " to " .. path)
        return false
    end
    f:write(#lines > 0 and table.concat(lines, "\n") .. "\n" or "")
    f:close()
    return true
end

function M.main_path()
    return M.config_path("user")
end

function M.default_path()
    return M.config_path("default")
end

local function ensure_main_conf()
    local main = M.main_path()
    if M.hold then return main end

    if not common.file_exists(main) and write_lines(main, {}, "user.conf") then
        mp.msg.info("Generated config at: " .. main)
    end
    return main
end

function M.read_options(opts)
    if defaults then
        for key, val in pairs(defaults) do opts[key] = val end
    else
        defaults = {}
        for key, val in pairs(opts) do defaults[key] = val end
    end
    if not override then warnings.clear("conf") end
    origins      = {}
    M.menu_lines = {}
    M.configs    = {}
    M.user_path  = ensure_main_conf()
    parse_file(M.builtin_path, "tachytome.conf (builtin)", opts, M.menu_lines, "builtin")
    local list, seen = read_order()
    for _, c in ipairs(list) do
        local target = override and override.name == c.name
        if c.name == "user" then
            parse_file(M.user_path, M.user_path, opts, M.menu_lines, "main")
        elseif (c.enabled or target) and (c.exists or target) then
            parse_file(M.config_path(c.name), c.name .. ".conf", opts, M.menu_lines, "config")
        elseif c.enabled then
            warn(c.where .. " config '" .. c.name .. "' not found at " .. M.config_path(c.name), "warn_config_missing", { where = c.where, name = c.name, path = M.config_path(c.name) })
        end
    end
    if override and not override.loaded then
        parse_file(override.path, override.name .. ".conf", opts, M.menu_lines, "config")
    end
    M.configs = discover_configs(list, seen)
    apply_script_opts(opts)
    check_dependent(opts)
end

function M.resolve(name, values)
    local configs    = M.configs
    local menu_lines = M.menu_lines
    local opts       = {}
    override = { name = name, path = M.config_path(name), values = values }
    M.read_options(opts)
    override     = nil
    M.configs    = configs
    M.menu_lines = menu_lines
    return opts
end

function M.format(val)
    if type(val) == "boolean" then return val and "yes" or "no" end
    return tostring(val)
end

local function put_option(lines, key, val)
    local entry  = key .. "=" .. M.format(val)
    local prefix = key .. "="
    for i = #lines, 1, -1 do
        if lines[i]:sub(1, #prefix) == prefix then
            lines[i] = entry
            return
        end
    end
    lines[#lines + 1] = entry
end

function M.write_options(list)
    if not M.user_path or M.hold then return false end
    local lines = read_lines(M.user_path)
    for _, o in ipairs(list) do put_option(lines, o.key, o.val) end
    return write_lines(M.user_path, lines, "options")
end

function M.write_option(key, val)
    return M.write_options({ { key = key, val = val } })
end

local builtin_keys     = nil
local builtin_sections = nil

local function parse_builtin()
    if builtin_keys then return end
    builtin_keys     = {}
    builtin_sections = {}
    local current    = nil
    for _, line in ipairs(read_lines(M.builtin_path)) do
        local title = line:match("^## (.+)$")
        if title then current = title:lower():gsub("%s+", "_") end
        local key = line:match("^([%w_]+)=")
        if key and not builtin_sections[key] then
            builtin_sections[key] = current or false
            if key ~= "configs" then builtin_keys[#builtin_keys + 1] = key end
        end
    end
end

function M.keys()
    parse_builtin()
    local list = {}
    for i, key in ipairs(builtin_keys) do list[i] = key end
    return list
end

function M.default(key)
    return defaults and defaults[key]
end

function M.parse_value(key, text)
    if not defaults or defaults[key] == nil then return nil end
    return typeconv(defaults[key], text)
end

function M.section(key)
    parse_builtin()
    return builtin_sections[key] or nil
end

function M.file_options(name)
    local vals = {}
    for _, row in ipairs(option_rows(read_lines(M.config_path(name)))) do
        if row.key ~= "configs" and M.default(row.key) ~= nil then
            local conv    = M.parse_value(row.key, row.val)
            vals[row.key] = conv == nil and row.val or M.format(conv)
        end
    end
    return vals
end

local function remove_option(lines, key)
    local rows = option_rows(lines)
    for r = #rows, 1, -1 do
        local i = rows[r].i
        if rows[r].key == key then
            table.remove(lines, i)
            if lines[i - 1] == "" and (lines[i] == nil or lines[i] == "") then table.remove(lines, i - 1) end
        end
    end
end

function M.save_options(name, values)
    if M.hold then return false end
    local path  = M.config_path(name)
    local lines = read_lines(path)
    for _, key in ipairs(M.keys()) do
        if values[key] == false then
            remove_option(lines, key)
        elseif values[key] then
            put_option(lines, key, values[key])
        end
    end
    return write_lines(path, lines, name .. ".conf")
end

function M.config_name_error(name)
    if name == "" or name:find("[%s/\\,!#=]") or name:sub(1, 1) == "." then return "configs_bad_name" end
    if reserved[name:lower() .. ".conf"] then return "configs_reserved" end
    return nil
end

function M.create_config(name)
    if M.hold then return false end
    return write_lines(M.config_path(name), {}, name .. ".conf")
end

function M.rename_config(from, to)
    if M.hold then return false end
    local ok, err = os.rename(M.config_path(from), M.config_path(to))
    if not ok then mp.msg.warn("Failed to rename " .. from .. ".conf to " .. to .. ".conf: " .. tostring(err)) end
    return ok
end

function M.delete_config(name)
    if M.hold then return false end
    local ok, err = os.remove(M.config_path(name))
    if not ok then mp.msg.warn("Failed to delete " .. name .. ".conf: " .. tostring(err)) end
    return ok
end

function M.write_configs(list)
    if M.hold then return false end
    local path  = M.order_path()
    local names = {}
    for _, c in ipairs(list) do names[#names + 1] = (c.enabled or c.name == "user") and c.name or "!" .. c.name end
    local lines = read_lines(path)
    local idx   = configs_line(lines)
    if not idx and #names == 1 and names[1] == "user" then return true end
    if idx then
        lines[idx] = "configs=" .. table.concat(names, ",")
    else
        table.insert(lines, 1, "configs=" .. table.concat(names, ","))
    end
    local f = io.open(path, "w")
    if not f then
        mp.msg.warn("Failed to write configs to " .. path)
        return false
    end
    f:write(table.concat(lines, "\n") .. "\n")
    f:close()
    return true
end

return M
