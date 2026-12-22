local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'

local M = {}

local os_name     = platform.name
local start_field = 20
local ids         = 997

local function instance()
    local n = 0
    for digit in tostring(M):match("%x+$"):gmatch("%x") do n = (n * 16 + tonumber(digit, 16)) % ids end
    return n
end

M.instance = instance()

function M.signal_pid(pid, sig)
    mp.command_native_async({
        name           = "subprocess",
        args           = {"kill", "-" .. sig, tostring(pid)},
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    })
end

local function read_proc(pid, name)
    local f = io.open(string.format("/proc/%d/%s", pid, name), "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function comm_args(pid)
    if os_name == "macos" then return { "ps", "-p", tostring(pid), "-o", "comm=" } end
    if os_name == "windows" then return { "tasklist", "/FI", "PID eq " .. tostring(pid), "/FO", "CSV", "/NH" } end
    return nil
end

local function parse_comm(res)
    if not res or res.status ~= 0 or not res.stdout or res.stdout == "" then return nil end
    if os_name == "macos" then return (res.stdout:gsub("[\r\n]+$", "")) end
    if res.stdout:find("INFO:") then return nil end
    return res.stdout:match("^\"([^\"]+)\"")
end

function M.process_comm(pid)
    if not pid then return nil end
    if os_name == "linux" then
        local text = read_proc(pid, "comm")
        return text and text:match("^[^\n]*")
    end
    local args = comm_args(pid)
    return args and parse_comm(utils.subprocess({ args = args, cancellable = false }))
end

local function is_mpv(comm)
    return comm:lower():find("mpv", 1, true) ~= nil
end

local function identity(pid, comm)
    if os_name ~= "linux" then return comm end
    local fields = {}
    for field in (read_proc(pid, "stat") or ""):gsub("^.*%)", ""):gmatch("%S+") do fields[#fields + 1] = field end
    return fields[start_field]
end

local function records(pid)
    local dir   = platform.get_state_dir()
    local found = {}
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do
        local owner = tonumber(name:match("^process%-(%d+)%-%x+$"))
        if owner and (not pid or owner == pid) then
            found[#found + 1] = { pid = owner, path = utils.join_path(dir, name) }
        end
    end
    return found
end

local function matches(record, comm)
    local saved = file_lines.read_text(record.path)
    return saved ~= nil and saved ~= "" and saved == identity(record.pid, comm)
end

function M.mpv_alive(pid)
    local comm = M.process_comm(pid)
    if not comm then return false end
    if is_mpv(comm) then return true end
    for _, record in ipairs(records(pid)) do
        if matches(record, comm) then return true end
    end
    return false
end

function M.record_own()
    local pid  = utils.getpid()
    local path = utils.join_path(platform.get_state_dir(), string.format("process-%d-%s", pid, tostring(M):match("%x+$")))

    local function record(comm)
        if not comm or is_mpv(comm) then return end
        local id = identity(pid, comm)
        if id and file_lines.write_text(path, id) then
            mp.register_event("shutdown", function() os.remove(path) end)
        end
    end

    local args = comm_args(pid)
    if not args then return record(M.process_comm(pid)) end
    mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, res) record(parse_comm(res)) end)
end

function M.clean_records()
    for _, record in ipairs(records()) do
        local comm = M.process_comm(record.pid)
        if not comm or not matches(record, comm) then os.remove(record.path) end
    end
end

function M.process_args(pid)
    if not pid then return nil end
    if os_name == "linux" then
        local f = io.open(string.format("/proc/%d/cmdline", pid), "r")
        if not f then return nil end
        local data = f:read("*all")
        f:close()
        if not data or data == "" then return nil end
        return data
    end
    if os_name == "macos" then
        local res = utils.subprocess({args = {"ps", "-p", tostring(pid), "-o", "command="}, cancellable = false})
        if res.status == 0 and res.stdout and res.stdout ~= "" then
            return res.stdout:gsub("[\r\n]+$", "")
        end
    end
    return nil
end

return M
