local mp          = require 'mp'
local utils       = require 'mp.utils'
local platform    = require 'src.platform'
local paths       = require 'src.paths'
local queue       = require 'src.queue'
local notify      = require 'src.notify'
local lang        = require 'src.lang'
local stats       = require 'src.stats'
local theme       = require 'src.theme'
local file_lines  = require 'src.file_lines'
local process     = require 'src.process'
local daemon_jobs = require 'src.daemon_jobs'

local M = {}

local pending    = {}
local deferred   = {}
local overlay    = mp.create_osd_overlay("ass-events")
local own_pid    = utils.getpid()
local state_dir  = platform.get_state_dir()
local saved_path = utils.join_path(state_dir, "trash-" .. tostring(own_pid) .. ".json")
local saved      = false

local function save()
    local items = {}
    for p, req in pairs(deferred) do items[#items + 1] = { path = p, trash_path = req.trash_path, how = req.how } end
    if #items == 0 then
        if saved then os.remove(saved_path) end
        saved = false
        return
    end
    table.sort(items, function(a, b) return a.path < b.path end)
    file_lines.write_json(saved_path, { owner_pid = own_pid, items = items })
    saved = true
end

local function playing(path)
    return paths.same_path(mp.get_property("path"), path)
end

local function sync()
    save()
    M.refresh_osd()
end

function M.refresh_osd()
    if not next(deferred) then return overlay:remove() end
    overlay.data = string.format("%s%s%s%s%s", theme.align(9), theme.f(true), theme.a("66"), queue.is_rendering and "\\N" or "", lang.t("trash_on_leave"))
    overlay:update()
end

function M.users(path)
    local count = 0
    if queue.active and paths.same_path(queue.active.settings.input_file, path) then count = count + 1 end
    for _, job in ipairs(queue.jobs) do
        if paths.same_path(job.settings.input_file, path) then count = count + 1 end
    end
    for _, rec in ipairs(queue.failed) do
        if paths.same_path(rec.settings.input_file, path) then count = count + 1 end
    end
    local shared, unsure = daemon_jobs.users(path)
    return count + shared, unsure
end

function M.in_use(path)
    local count, unsure = M.users(path)
    return count > 0 or unsure or queue.saved_elsewhere(path)
end

function M.pending(path)
    for _, set in ipairs({ pending, deferred }) do
        for p in pairs(set) do
            if paths.same_path(p, path) then return true end
        end
    end
    return false
end

local function unload(path, on_done)
    local pos = mp.get_property_number("playlist-pos", -1)
    for i = mp.get_property_number("playlist-count", 0) - 1, 0, -1 do
        if i ~= pos and paths.same_path(mp.get_property("playlist/" .. i .. "/filename"), path) then
            mp.commandv("playlist-remove", tostring(i))
        end
    end
    if not paths.same_path(mp.get_property("path"), path) then return on_done() end

    pos = mp.get_property_number("playlist-pos", -1)
    if pos >= mp.get_property_number("playlist-count", 0) - 1 and mp.get_property("loop-playlist") == "no" then
        mp.set_property("idle", "yes")
        if mp.get_property("current-vo") then mp.set_property("force-window", "yes") end
    end

    local function ended()
        mp.unregister_event(ended)
        on_done()
    end
    mp.register_event("end-file", ended)
    mp.commandv("playlist-remove", "current")
end

function M.now(path, trash_path, how, on_done)
    if how == "after_render" and playing(path) then
        deferred[path] = { trash_path = trash_path, how = how }
        sync()
        if on_done then on_done(true) end
        return
    end
    deferred[path] = nil
    sync()
    unload(path, function()
        local _, name = utils.split_path(path)
        platform.trash_file(path, trash_path, function(success)
            if success then
                if how then stats.record_trash(path, how) end
                notify.show(lang.t(how and "trash_done" or "trash_old_done", { name = name }), true)
            else
                notify.show(lang.t(how and "trash_failed" or "trash_old_failed", { name = name }), true, "error")
            end
            if on_done then on_done(success) end
        end)
    end)
end

function M.cancel(path)
    for p in pairs(pending) do
        if paths.same_path(p, path) then pending[p] = nil end
    end
    for p in pairs(deferred) do
        if paths.same_path(p, path) then deferred[p] = nil end
    end
    sync()
end

function M.take(path)
    for p, req in pairs(pending) do
        if paths.same_path(p, path) then
            pending[p] = nil
            sync()
            return req.how
        end
    end
end

function M.settle(path, on_done)
    for p, req in pairs(pending) do
        if paths.same_path(p, path) and not M.in_use(p) then
            pending[p] = nil
            if utils.file_info(p) then return M.now(p, req.trash_path, req.how, on_done) end
        end
    end
    sync()
    if on_done then on_done() end
end

function M.request(path, trash_path, how, on_done)
    if not path or not trash_path then
        if on_done then on_done() end
        return
    end
    local prev = pending[path]
    if prev and prev.how == "trash_now" then how = prev.how end
    pending[path] = { trash_path = trash_path, how = how }
    if M.in_use(path) then
        local _, name = utils.split_path(path)
        notify.show(lang.t("trash_waiting", { name = name }), true)
        if on_done then on_done() end
        return
    end
    M.settle(path, on_done)
end

local function leave()
    for p, req in pairs(deferred) do
        if not playing(p) then
            deferred[p] = nil
            if M.in_use(p) then
                pending[p] = req
            elseif utils.file_info(p) then
                M.now(p, req.trash_path, req.how)
            end
        end
    end
    sync()
end

mp.register_event("start-file", leave)

mp.observe_property("idle-active", "bool", function(_, idle)
    if idle then leave() end
end)

mp.register_event("shutdown", function()
    for p, req in pairs(deferred) do
        if not utils.file_info(p) then
            deferred[p] = nil
        elseif M.in_use(p) then
            mp.msg.info(lang.t("trash_waiting", { name = select(2, utils.split_path(p)) }))
        elseif platform.trash_file_sync(p, req.trash_path) then
            deferred[p] = nil
            stats.record_trash(p, req.how)
        else
            local _, name = utils.split_path(p)
            mp.msg.error(lang.t("trash_failed") .. ": " .. name)
        end
    end
    save()
end)

function M.orphans()
    local found = {}
    for _, name in ipairs(utils.readdir(state_dir) or {}) do
        local pid = tonumber(name:match("^trash%-(%d+)%.json$"))
        if pid and pid ~= own_pid and not process.mpv_alive(pid) then
            local path = utils.join_path(state_dir, name)
            local data = file_lines.read_json(path)
            local file = { path = path, owner_pid = pid, items = {} }
            for _, it in ipairs(type(data) == "table" and type(data.items) == "table" and data.items or {}) do
                if type(it) == "table" and type(it.path) == "string" and not paths.is_url(it.path) and utils.file_info(it.path) then
                    file.items[#file.items + 1] = it
                end
            end
            if #file.items > 0 then found[#found + 1] = file else os.remove(path) end
        end
    end
    return found
end

function M.adopt(file, trash_path)
    os.remove(file.path)
    for _, it in ipairs(file.items) do M.request(it.path, trash_path or it.trash_path, "after_render") end
end

return M
