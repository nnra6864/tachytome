local mp          = require 'mp'
local daemon      = require 'src.daemon'
local daemon_jobs = require 'src.daemon_jobs'
local join        = require 'src.join'
local paths       = require 'src.paths'
local queue       = require 'src.queue'

local M = {}

local seen = nil

function M.uses()
    local keys, listed = {}, {}
    local function add(path)
        if not path or paths.is_url(path) then return end
        local key = paths.key(paths.absolute(path))
        if listed[key] then return end
        listed[key]     = true
        keys[#keys + 1] = key
    end
    local function read(settings)
        add(settings.input_file)
        for _, clip in ipairs(settings.joined or {}) do add(clip.path) end
    end
    local path   = mp.get_property("path")
    local joined = join.of(path)
    read({ input_file = path, joined = joined and joined.joined })
    if queue.active then read(queue.active.settings) end
    for _, job in ipairs(queue.jobs) do read(job.settings) end
    for _, rec in ipairs(queue.failed) do read(rec.settings) end
    for _, settings in ipairs(daemon_jobs.starting()) do read(settings) end
    return keys
end

function M.items()
    return (daemon.read("trash.json") or {}).items or {}
end

function M.keep(path)
    for _, item in ipairs(M.items()) do
        if paths.same_path(item.path, path) then daemon.send("keep", { path = item.path }) end
    end
end

function M.news()
    local past  = (daemon.read("trash.json") or {}).trashed or {}
    local last  = past[#past] and past[#past].n or 0
    local found = {}
    for _, entry in ipairs(past) do
        if seen and entry.n > seen then found[#found + 1] = entry end
    end
    seen = last
    return found
end

daemon.uses = M.uses

return M
