local json = require 'tests.json'

local M = {
    root       = nil,
    props      = {},
    logs       = {},
    subprocess = nil,
    defer      = false,
    pending    = {},
    bindings   = {},
    overlays   = {},
    events     = {}
}

local function noop() end

local function timer()
    return { kill = noop, stop = noop, resume = noop, is_enabled = function() return false end }
end

local function shell_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function run(args)
    if M.subprocess then
        local res = M.subprocess(args)
        if res then return res end
    end
    local cmd = args[1]
    if cmd == "uname" then return { status = 0, stdout = args[2] == "-m" and "x86_64\n" or "Linux\n", stderr = "" } end
    if cmd == "ffmpeg" and args[3] == "-colors" then
        return { status = 0, stdout = "name   #RRGGBB\nBlack  #000000\nWhite  #ffffff\nRed    #ff0000\n", stderr = "" }
    end
    if cmd == "ffmpeg" and args[3] == "-h" then
        local help = {
            ["filter=hue"]    = "hue AVOptions:\n   h                 <string>     ..FV.....T. set the hue angle degrees expression\n   s                 <string>     ..FV.....T. set the saturation expression (default \"1\")\n",
            ["filter=noise"]  = "noise AVOptions:\n   alls              <int>        ..FV....... set component #0 strength (from 0 to 100) (default 0)\n",
            ["bsf=setts"]     = "setts_bsf AVOptions:\n  -duration          <string>     ...VAS..B.. set expression for packet duration (default \"DURATION\")\n",
            ["filter=volume"] = "volume AVOptions:\n   volume            <string>     ..F.A....T. set volume adjustment expression (default \"1.0\")\n   eval              <int>        ..F.A...... specify when to evaluate expressions (from 0 to 1) (default once)\n     once            0            ..F.A...... eval volume expression once\n"
        }
        return { status = 0, stdout = help[args[4]] or "Unknown filter '" .. args[4] .. "'.\n", stderr = "" }
    end
    if cmd == "readlink" then
        local pipe = io.popen("readlink -f " .. shell_quote(args[#args]))
        local out  = pipe:read("*a")
        pipe:close()
        return { status = out ~= "" and 0 or 1, stdout = out, stderr = "" }
    end
    if cmd == "mkdir" then
        os.execute("mkdir -p " .. shell_quote(args[#args]))
        return { status = 0, stdout = "", stderr = "" }
    end
    return { status = 1, stdout = "", stderr = "", error_string = "stubbed" }
end

local function log(level)
    return function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        M.logs[#M.logs + 1] = { level = level, text = table.concat(parts, " ") }
    end
end

local mp = {
    msg = { fatal = log("fatal"), error = log("error"), warn = log("warn"), info = log("info"), verbose = log("verbose"), debug = log("debug"), trace = log("trace") }
}

function mp.get_property(name, def)
    local v = M.props[name]
    if v == nil then return def end
    return tostring(v)
end

function mp.get_property_number(name, def)
    return tonumber(M.props[name]) or def
end

function mp.get_property_bool(name, def)
    local v = M.props[name]
    if v == nil then return def end
    return v == true or v == "yes"
end

function mp.get_property_native(name, def)
    local v = M.props[name]
    if v == nil then return def end
    return v
end

function mp.set_property(name, v) M.props[name] = v end
function mp.set_property_native(name, v) M.props[name] = v end
function mp.set_property_number(name, v) M.props[name] = v end
function mp.get_script_directory() return M.root end
function mp.get_script_name() return "tachytome" end
function mp.get_time() return os.clock() end

function mp.command_native(cmd)
    if cmd[1] == "expand-path" then return (cmd[2]:gsub("^~~", M.config_home)) end
    if cmd.name == "subprocess" then return run(cmd.args) end
end

function mp.command_native_async(cmd, cb)
    local function finish()
        local res = mp.command_native(cmd)
        if cb then cb(res ~= nil and res.status == 0, res, nil) end
    end
    if M.defer then
        M.pending[#M.pending + 1] = finish
    else
        finish()
    end
    return {}
end

function M.flush()
    local count = 0
    while #M.pending > 0 do
        table.remove(M.pending, 1)()
        count = count + 1
    end
    return count
end

function mp.create_osd_overlay()
    local ov = { data = "", shown = false }
    function ov.update(self) self.shown = true end
    function ov.remove(self) self.shown = false end
    M.overlays[#M.overlays + 1] = ov
    return ov
end

local order = 0

function mp.add_forced_key_binding(key, name, fn)
    order = order + 1
    if type(name) == "function" then name, fn = key, name end
    M.bindings[name] = { key = key, fn = fn, order = order }
end

function mp.remove_key_binding(name)
    M.bindings[name] = nil
end

function M.press(key)
    local best = nil
    for _, b in pairs(M.bindings) do
        if b.key == key and (not best or b.order > best.order) then best = b end
    end
    if #key == 1 then
        for _, b in pairs(M.bindings) do
            if b.key == "any_unicode" and (not best or b.order > best.order) then best = b end
        end
    end
    if not best then error("nothing bound to " .. key, 2) end
    best.fn({ event = "down", key_text = key })
end

function M.bound(key)
    for _, b in pairs(M.bindings) do
        if b.key == key then return true end
    end
    return false
end

function M.screen()
    local out = {}
    for _, ov in ipairs(M.overlays) do
        if ov.shown then out[#out + 1] = ov.data end
    end
    return table.concat(out, "\n")
end

function M.text()
    return (M.screen():gsub("{[^}]*}", ""):gsub("\\N", "\n"):gsub("\\h", " "))
end

mp.abort_async_command     = noop
mp.add_key_binding         = mp.add_forced_key_binding
function mp.register_event(name, fn)
    M.events[name] = M.events[name] or {}
    table.insert(M.events[name], fn)
end

function mp.unregister_event(fn)
    for _, list in pairs(M.events) do
        for i = #list, 1, -1 do
            if list[i] == fn then table.remove(list, i) end
        end
    end
end

function M.emit(name, ev)
    local list = {}
    for i, fn in ipairs(M.events[name] or {}) do list[i] = fn end
    for _, fn in ipairs(list) do fn(ev or { event = name }) end
end

mp.register_script_message = noop
mp.observe_property        = noop
mp.unobserve_property      = noop
mp.osd_message             = noop
mp.commandv                = noop
mp.add_timeout             = timer
mp.add_periodic_timer      = timer

local utils = {}

function utils.join_path(a, b)
    if b:match("^/") then return b end
    if a == "" then return b end
    if a:sub(-1) == "/" then return a .. b end
    return a .. "/" .. b
end

function utils.split_path(p)
    local dir, name = p:match("^(.*/)([^/]*)$")
    if not dir then return ".", p end
    return dir, name
end

function utils.file_info(p)
    local f = io.open(p, "rb")
    if not f then return nil end
    local _, err = f:read(1)
    if err then
        f:close()
        return { is_dir = true, is_file = false, size = 0, mtime = 0 }
    end
    local size = f:seek("end")
    f:close()
    return { is_dir = false, is_file = true, size = size, mtime = 0 }
end

function utils.readdir(p, filter)
    local flag = filter == "dirs" and " -type d" or (filter == "files" and " -type f" or "")
    local pipe = io.popen("find -L " .. shell_quote(p) .. " -mindepth 1 -maxdepth 1" .. flag .. " 2>/dev/null")
    if not pipe then return nil end
    local out = {}
    for line in pipe:lines() do out[#out + 1] = line:match("[^/]*$") end
    pipe:close()
    if not utils.file_info(p) then return nil end
    return out
end

function utils.getcwd() return M.root end
function utils.getpid() return 4242 end
function utils.subprocess(t) return run(t.args) end
function utils.parse_json(s) return json.decode(s) end
function utils.format_json(v) return json.encode(v) end

mp.utils = utils
M.mp     = mp

function M.install(root)
    M.root = root
    local base = os.tmpname()
    os.remove(base)
    os.execute("mkdir -p " .. shell_quote(base .. "/config") .. " " .. shell_quote(base .. "/state"))
    M.tmp         = base
    M.config_home = base .. "/config"
    local getenv  = os.getenv
    os.getenv     = function(name)
        if name == "XDG_STATE_HOME" then return base .. "/state" end
        if name == "LC_ALL" then return "en_US.UTF-8" end
        if name == "XDG_DATA_HOME" then return base .. "/data" end
        return getenv(name)
    end
    package.loaded["mp"]       = mp
    package.loaded["mp.utils"] = utils
    package.loaded["mp.msg"]   = mp.msg
end

function M.cleanup()
    if M.tmp then os.execute("rm -rf " .. shell_quote(M.tmp)) end
end

return M
