local mp      = require 'mp'
local utils   = require 'mp.utils'
local daemon  = require 'src.daemon'
local extract = require 'src.extract'

local M = {}

local ask_wait = 5

local fields = { "format", "start", "reads_from", "reads_to", "streams", "vfr" }

local seq   = 0
local asked = {}

function M.report(input_file, report, duration)
    if not report or not extract.smaller(input_file, report, duration) then return nil end
    local out = {}
    for _, key in ipairs(fields) do out[key] = report[key] end
    return out
end

local function wanted(entry)
    return entry.state == "cutting" and entry.can_cut and not (entry.cut and entry.cut.ready) and type((entry.settings or {}).extract) == "table"
end

function M.needed(entry, takes)
    if not wanted(entry) then return false end
    return entry.claimed == daemon.client or type(entry.claimed) ~= "number" and takes(entry)
end

local function ask(entry)
    seq              = seq + 1
    local base       = string.format("%s_cut%.0f-%d", entry.temp:gsub("%.[^%./\\]+$", ""), daemon.client, seq)
    local args, path = extract.args(entry.settings.input_file, entry.settings.extract, base)
    if not args then return end
    asked[entry.id] = { base = base, path = path, at = mp.get_time() }
    daemon.send("cut_claim", { id = entry.id, path = path })
end

local function start(entry, cut)
    cut.started = true
    cut.cancel  = extract.run(entry.settings.input_file, entry.settings.extract, cut.base, function(path, reason, stderr)
        if not path then mp.msg.info(string.format("Sending all of %s, can't cut it: %s %s", entry.settings.input_file, reason, stderr or "")) end
        daemon.send("cut", { id = entry.id, path = cut.path, ok = path ~= nil, reason = reason })
    end)
end

local function drop_stale(list)
    local mine = {}
    for _, entry in ipairs(list) do
        local cut = asked[entry.id]
        if cut and wanted(entry) and (not cut.started or entry.claimed == daemon.client and entry.cut and entry.cut.path == cut.path) then mine[entry.id] = true end
    end
    for id, cut in pairs(asked) do
        if not mine[id] then
            if cut.cancel then cut.cancel() end
            asked[id] = nil
        end
    end
end

function M.tick(list, takes)
    drop_stale(list)
    for _, entry in ipairs(list) do
        if M.needed(entry, takes) then
            local cut  = asked[entry.id]
            local mine = entry.claimed == daemon.client
            if not mine and (not cut or mp.get_time() - cut.at >= ask_wait) then
                ask(entry)
            elseif mine and cut and not cut.started and entry.cut and entry.cut.path == cut.path then
                start(entry, cut)
            end
        end
    end
end

return M
