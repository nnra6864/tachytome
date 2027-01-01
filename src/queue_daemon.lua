local utils        = require 'mp.utils'
local capable      = require 'src.capable'
local daemon       = require 'src.daemon'
local daemon_entry = require 'src.daemon_entry'
local daemon_jobs  = require 'src.daemon_jobs'
local paths        = require 'src.paths'
local build        = require 'src.build'
local queue        = require 'src.queue'
local join         = require 'src.join'
local render       = require 'src.render'
local notify       = require 'src.notify'
local lang         = require 'src.lang'

local M = {}

local retrying = {}
local errors   = {}

local running = daemon_jobs.underway

local function progress(entry)
    local device = daemon_jobs.device_of(entry)
    local text   = render.daemon_progress(entry)
    return device and lang.t("queue_on_device", { device = device, progress = text }) or text
end

local function error_of(entry)
    errors[entry.id] = errors[entry.id] or render.daemon_error(entry)
    return errors[entry.id]
end

local function row_of(entry, waiting, snapshot)
    local settings = entry.settings
    join.adopt(settings)
    local title    = settings.final_name or entry.id
    local row      = {
        id        = entry.id,
        state     = entry.state,
        entry     = entry,
        is_daemon = true,
        title     = title,
        label     = paths.display_path(settings.output_file or title, settings.input_file)
    }
    if entry.state ~= "failed" then errors[entry.id] = nil end
    if entry.state == "failed" then
        row.is_failed = true
        row.rec       = { settings = settings, error = error_of(entry) }
    elseif entry.state == "waiting" then
        row.can_move = waiting > 1
        row.device   = entry.device
        row.waits    = capable.waits(entry, snapshot)
    else
        row.is_active = true
        row.progress  = progress(entry)
        if entry.state == "paused" then
            row.title = lang.t("queue_paused_job", { name = title })
            row.label = lang.t("queue_paused_job", { name = row.label })
        end
    end
    return row
end

function M.rows()
    local list, waiting = daemon_jobs.pending(), 0
    for _, entry in ipairs(list) do
        if entry.state == "waiting" then waiting = waiting + 1 end
    end
    local live, failed = {}, {}
    local snapshot     = waiting > 0 and capable.snapshot() or nil
    for _, entry in ipairs(list) do
        if type(entry.settings) == "table" and entry.state ~= "done" then
            local row = row_of(entry, waiting, snapshot)
            table.insert(row.is_failed and failed or live, row)
        end
    end
    return live, failed
end

function M.job_of(row)
    local entry    = row.entry
    local settings = {}
    for k, v in pairs(entry.settings) do settings[k] = v end
    settings.device = entry.device
    return { settings = settings, runtime = {}, daemon = { id = entry.id, owner = entry.owner, state = entry.state, error = entry.error } }
end

function M.listed(row)
    for _, entry in ipairs(daemon_jobs.pending()) do
        if entry.id == row.id and entry.state ~= "done" then return true end
    end
    return false
end

function M.log(row)
    local info  = daemon.read("jobs/" .. row.id .. ".json") or {}
    local lines = {}
    for line in tostring(info.log or row.rec.error or info.error or ""):gmatch("[^\r\n]+") do lines[#lines + 1] = line end
    return lines
end

function M.cancel(row)
    render.cancel_daemon(row.entry)
    local key = row.is_active and "render_cancelled" or "queue_removed"
    notify.show(lang.t(key, { name = row.title }), true)
end

function M.move(row, delta)
    local list, from = daemon_jobs.pending(), nil
    for i, entry in ipairs(list) do
        if entry.id == row.id then from = i end
    end
    if not from then return false end
    if list[from].state ~= "waiting" then
        notify.show(lang.t("queue_not_running"), true)
        return false
    end
    local step = delta > 0 and 1 or -1
    local to   = from + step
    while list[to] and (list[to].state == "done" or list[to].state == "failed") do to = to + step end
    local other = list[to]
    if not other or other.state ~= "waiting" then return false end
    local first  = delta > 0 and list[from] or other
    local second = delta > 0 and other or list[from]
    if paths.same_path(second.settings.output_file, first.settings.input_file) then
        local _, name = utils.split_path(first.settings.input_file)
        notify.show(lang.t("queue_move_source", { name = name }), true, "warn")
        return false
    end
    daemon.send("move", { id = row.id, at = daemon.at(to) })
    return true
end

function M.retry(row, on_done)
    local entry = row.entry
    if render.overwritten(entry.settings.input_file, M.job_of(row)) then return end
    if entry.error ~= "headers" then
        render.retry_daemon(entry)
        if on_done then on_done() end
        return
    end
    if retrying[entry.id] then return end
    retrying[entry.id] = true
    build.job_async(M.job_of(row).settings, function(job, err)
        retrying[entry.id] = nil
        if not job then
            notify.show(err, true, "error")
        else
            render.queue_job(job)
            daemon.send("cancel", { id = entry.id })
        end
        if on_done then on_done() end
    end)
end

function M.hold(job)
    if not job.daemon or job.daemon.state == "failed" then return end
    daemon.attach()
    daemon.send("hold", { id = job.daemon.id })
end

function M.set_light(old, new_settings, unhold)
    local settings = {}
    for k, v in pairs(old.settings) do settings[k] = v end
    for key in pairs(queue.light_keys) do settings[key] = new_settings[key] end
    local finish = daemon_entry.finish(settings, daemon_jobs.runtime_of({ settings = settings }).duration)
    daemon.send("settings", { id = old.daemon.id, settings = settings, writes = settings.output_file and paths.key(settings.output_file), finish = finish })
    if unhold then daemon.send("unhold", { id = old.daemon.id }) end
    notify.show(lang.t("queue_updated", { name = settings.final_name }), true)
end

function M.replace(old, new, unhold)
    if running(old.daemon) and not queue.destructive(old.settings, new.settings) then return M.set_light(old, new.settings, unhold) end
    if old.daemon.error == "move" and not queue.destructive(old.settings, new.settings) then
        M.set_light(old, new.settings)
        return render.retry_daemon(old.daemon)
    end
    if old.daemon.state == "failed" then
        render.queue_job(new)
        daemon.send("cancel", { id = old.daemon.id })
        return
    end
    local entry = daemon_jobs.daemon_job(new)
    entry.id    = old.daemon.id
    entry.owner = old.daemon.owner or entry.owner
    daemon.send("replace", entry)
    if unhold then daemon.send("unhold", { id = entry.id }) end
    notify.show(lang.t("queue_updated", { name = new.settings.final_name }), true)
end

function M.edit_done(old, new)
    queue.editing = nil
    if new then return M.replace(old, new, true) end
    if old.daemon.state ~= "failed" then daemon.send("unhold", { id = old.daemon.id }) end
end

return M
