local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local paths    = require 'src.paths'
local queue    = require 'src.queue'
local notify   = require 'src.notify'
local lang     = require 'src.lang'
local stats    = require 'src.stats'

local M = {}

local pending = {}

function M.users(path)
    local count = 0
    if queue.active and paths.same_path(queue.active.settings.input_file, path) then count = count + 1 end
    for _, job in ipairs(queue.jobs) do
        if paths.same_path(job.settings.input_file, path) then count = count + 1 end
    end
    for _, rec in ipairs(queue.failed) do
        if paths.same_path(rec.settings.input_file, path) then count = count + 1 end
    end
    return count
end

function M.in_use(path)
    return M.users(path) > 0
end

function M.pending(path)
    for p in pairs(pending) do
        if paths.same_path(p, path) then return true end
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
end

function M.take(path)
    for p, req in pairs(pending) do
        if paths.same_path(p, path) then
            pending[p] = nil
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

return M
