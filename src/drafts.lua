local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local process    = require 'src.process'
local file_lines = require 'src.file_lines'

local M = {}

local own_pid   = utils.getpid()
local state_dir = platform.get_state_dir()
local seq       = 0
local live      = {}

function M.new(kind)
    seq        = seq + 1
    local path = utils.join_path(state_dir, string.format("draft-%d-%d.json", own_pid, seq))
    local last = nil
    local d    = {}

    function d.drop()
        if last then os.remove(path) end
        last       = nil
        live[path] = nil
    end

    function d.update(changed, name, data)
        if not changed then return d.drop() end
        local text = utils.format_json({ owner_pid = own_pid, kind = kind, name = name, data = data })
        if not text or text == last then return end
        live[path] = true
        if file_lines.write_text(path, text) then last = text end
    end

    return d
end

function M.scan()
    local out = {}
    for _, name in ipairs(utils.readdir(state_dir, "files") or {}) do
        local path = utils.join_path(state_dir, name)
        local pid  = tonumber(name:match("^draft%-(%d+)%-%d+%.json$"))
        local text = pid and not live[path] and file_lines.read_text(path)
        if text then
            local rec   = utils.parse_json(text)
            local owner = type(rec) == "table" and tonumber(rec.owner_pid)
            if type(rec) ~= "table" or type(rec.kind) ~= "string" or type(rec.data) ~= "table" then
                if pid == own_pid or not process.mpv_alive(pid) then file_lines.set_aside(path) end
            elseif owner == own_pid or not (owner and process.mpv_alive(owner)) then
                rec.path      = path
                out[#out + 1] = rec
            end
        end
    end
    table.sort(out, function(a, b) return a.path < b.path end)
    return out
end

function M.remove(rec)
    os.remove(rec.path)
end

return M
