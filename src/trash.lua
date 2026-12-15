local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local paths    = require 'src.paths'
local queue    = require 'src.queue'
local notify   = require 'src.notify'
local lang     = require 'src.lang'
local stats    = require 'src.stats'
local theme    = require 'src.theme'

local M = {}

local pending  = {}
local deferred = {}
local overlay  = mp.create_osd_overlay("ass-events")

local function playing(path)
    return paths.same_path(mp.get_property("path"), path)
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
    return count
end

function M.in_use(path)
    return M.users(path) > 0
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
        M.refresh_osd()
        if on_done then on_done(true) end
        return
    end
    deferred[path] = nil
    M.refresh_osd()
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
    M.refresh_osd()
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
    M.refresh_osd()
end

mp.register_event("start-file", leave)

mp.observe_property("idle-active", "bool", function(_, idle)
    if idle then leave() end
end)

mp.register_event("shutdown", function()
    for p, req in pairs(deferred) do
        deferred[p] = nil
        if utils.file_info(p) and platform.trash_file_sync(p, req.trash_path) then
            stats.record_trash(p, req.how)
        elseif utils.file_info(p) then
            local _, name = utils.split_path(p)
            mp.msg.error(lang.t("trash_failed") .. ": " .. name)
        end
    end
end)

return M
