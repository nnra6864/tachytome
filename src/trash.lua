local mp           = require 'mp'
local utils        = require 'mp.utils'
local platform     = require 'src.platform'
local paths        = require 'src.paths'
local queue        = require 'src.queue'
local notify       = require 'src.notify'
local lang         = require 'src.lang'
local stats        = require 'src.stats'
local theme        = require 'src.theme'
local file_lines   = require 'src.file_lines'
local process      = require 'src.process'
local daemon       = require 'src.daemon'
local daemon_jobs  = require 'src.daemon_jobs'
local join         = require 'src.join'
local daemon_trash = require 'src.daemon_trash'

local M = {}

local pending    = {}
local deferred   = {}
local overlay    = mp.create_osd_overlay("ass-events")
local own_pid    = utils.getpid()
local state_dir  = platform.get_state_dir()
local saved_path = utils.join_path(state_dir, "trash-" .. tostring(own_pid) .. ".json")
local saved      = false
local timer      = nil

local check_every = 5

if utils.file_info(saved_path) then
    file_lines.replace(saved_path, utils.join_path(state_dir, string.format("trash-%d-%d.json", own_pid, os.time())))
end

local function request_for(path, trash_path, how)
    local info = utils.file_info(path) or {}
    return { trash_path = trash_path, how = how, size = info.size, mtime = info.mtime }
end

local function unchanged(path, req)
    local info = utils.file_info(path)
    if not info then return false end
    if req.size == nil or info.size == req.size and info.mtime == req.mtime then return true end
    mp.msg.info("Not trashing " .. path .. ", it changed since")
    return false
end

local function save()
    local items, listed = {}, {}
    for _, set in ipairs({ pending, deferred }) do
        for p, req in pairs(set) do
            local path = paths.absolute(p)
            if not listed[path] then
                listed[path]      = true
                items[#items + 1] = { path = path, trash_path = req.trash_path, how = req.how, size = req.size, mtime = req.mtime }
            end
        end
    end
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
    local current = mp.get_property("path")
    local joined  = join.of(current)
    return paths.same_path(current, path) or joined ~= nil and paths.reads({ joined = joined.joined }, path)
end

local function needed(path)
    return M.in_use(path) or queue.overwriter(path) ~= nil
end

local function check()
    local waiting = {}
    for p in pairs(pending) do waiting[#waiting + 1] = p end
    for _, p in ipairs(waiting) do
        if not needed(p) then M.settle(p) end
    end
    if next(pending) then return end
    timer:kill()
    timer = nil
end

local function sync()
    save()
    M.refresh_osd()
    if next(pending) and not timer then timer = mp.add_periodic_timer(check_every, check) end
end

local function leaves()
    if next(deferred) then return true end
    for _, item in ipairs(daemon_trash.items()) do
        if playing(item.path) then return true end
    end
    return false
end

function M.refresh_osd()
    if not leaves() then return overlay:remove() end
    overlay.data = string.format("%s%s%s%s%s", theme.align(9), theme.f(true), theme.a("66"), queue.is_rendering and "\\N" or "", lang.t("trash_on_leave"))
    overlay:update()
end

function M.users(path)
    local count = 0
    if queue.active and paths.reads(queue.active.settings, path) then count = count + 1 end
    for _, job in ipairs(queue.jobs) do
        if paths.reads(job.settings, path) then count = count + 1 end
    end
    for _, rec in ipairs(queue.failed) do
        if paths.reads(rec.settings, path) then count = count + 1 end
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
    for _, item in ipairs(daemon_trash.items()) do
        if paths.same_path(item.path, path) then return true end
    end
    return false
end

local function unlist(path)
    local pos = mp.get_property_number("playlist-pos", -1)
    for i = mp.get_property_number("playlist-count", 0) - 1, 0, -1 do
        if i ~= pos and paths.same_path(mp.get_property("playlist/" .. i .. "/filename"), path) then
            mp.commandv("playlist-remove", tostring(i))
        end
    end
end

local function unload(path, on_done)
    unlist(path)
    if not paths.same_path(mp.get_property("path"), path) then return on_done() end

    local pos = mp.get_property_number("playlist-pos", -1)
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
        deferred[path] = request_for(path, trash_path, how)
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
    daemon_trash.keep(path)
    sync()
end

function M.follow()
    local news = daemon_trash.news()
    for _, entry in ipairs(news) do
        if entry.ok then unlist(entry.path) end
        if entry.owner == daemon.client then notify.show(lang.t(entry.ok and "trash_done" or "trash_failed"), true, not entry.ok and "error" or nil) end
    end
    if #news > 0 then stats.refresh() end
    M.refresh_osd()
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
            if unchanged(p, req) then return M.now(p, req.trash_path, req.how, on_done) end
        end
    end
    sync()
    if on_done then on_done() end
end

function M.request(path, trash_path, how, on_done)
    if not path or not trash_path or not utils.file_info(path) then
        if on_done then on_done() end
        return
    end
    local prev = pending[path]
    if prev and prev.how == "trash_now" and unchanged(path, prev) then how = prev.how end
    pending[path] = request_for(path, trash_path, how)
    if M.in_use(path) then
        sync()
        local _, name = utils.split_path(path)
        notify.show(lang.t("trash_waiting", { name = name }), true)
        if on_done then on_done() end
        return
    end
    M.settle(path, on_done)
end

local function still_there(settings)
    local out = {}
    for _, clip in ipairs(settings.joined or { { path = settings.input_file } }) do
        if not paths.same_path(clip.path, settings.output_file) and unchanged(clip.path, clip) then out[#out + 1] = clip.path end
    end
    return out
end

function M.request_sources(settings, how, on_done)
    local files = still_there(settings)
    local function step(i)
        if not files[i] then return on_done() end
        M.request(files[i], settings.trash_path, how, function() step(i + 1) end)
    end
    step(1)
end

function M.say_waiting(settings)
    for _, path in ipairs(paths.sources(settings)) do
        if M.users(path) > 0 then notify.show(lang.t("trash_waiting", { name = select(2, utils.split_path(path)) }), true) end
    end
end

function M.settle_sources(settings)
    for _, path in ipairs(paths.sources(settings)) do M.settle(path) end
end

function M.cancel_sources(settings)
    for _, path in ipairs(paths.sources(settings)) do M.cancel(path) end
end

function M.join_now(path, trash_path, wait)
    for _, file in ipairs(still_there({ joined = join.of(path).joined })) do
        if wait then
            M.request(file, trash_path, "trash_now")
        else
            M.now(file, trash_path, "trash_now")
        end
    end
    if not wait then unload(path, function() end) end
end

local function leave()
    for p, req in pairs(deferred) do
        if not playing(p) then
            deferred[p] = nil
            if needed(p) then
                pending[p] = req
            elseif unchanged(p, req) then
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
        if not unchanged(p, req) then
            deferred[p] = nil
        elseif needed(p) then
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

local function folder_gone(path)
    return not utils.file_info((utils.split_path(path)))
end

local function read_orphan(path, pid)
    local data, problem = file_lines.load_json(path)
    if problem == "broken" or data and type(data.items) ~= "table" then file_lines.set_aside(path) end
    if not data or type(data.items) ~= "table" then return nil end
    local file = { path = path, owner_pid = pid, items = {} }
    local wait = false
    for _, it in ipairs(data.items) do
        if type(it) == "table" and type(it.path) == "string" and not paths.is_url(it.path) then
            if unchanged(it.path, it) then
                file.items[#file.items + 1] = it
                wait                        = wait or needed(it.path)
            elseif folder_gone(it.path) then
                file.away = true
            end
        end
    end
    if wait then return nil end
    if #file.items > 0 then return file end
    if not file.away then os.remove(path) end
end

function M.orphans()
    local found = {}
    for _, name in ipairs(utils.readdir(state_dir) or {}) do
        local pid  = tonumber(name:match("^trash%-(%d+)%.json$") or name:match("^trash%-(%d+)%-%d+%.json$"))
        local path = utils.join_path(state_dir, name)
        if pid and path ~= saved_path and (pid == own_pid or not process.mpv_alive(pid)) then
            found[#found + 1] = read_orphan(path, pid)
        end
    end
    return found
end

function M.adopt(file, trash_path)
    for _, it in ipairs(file.items) do
        if unchanged(it.path, it) then M.request(it.path, trash_path or it.trash_path, "after_render") end
    end
    os.remove(file.path)
end

return M
