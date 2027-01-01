local mp           = require 'mp'
local utils        = require 'mp.utils'
local paths        = require 'src.paths'
local queue        = require 'src.queue'
local render       = require 'src.render'
local state        = require 'src.state'
local effects      = require 'src.effects'
local resolution   = require 'src.resolution'
local tracks       = require 'src.tracks'
local cut_out      = require 'src.cut_out'
local cut_skip     = require 'src.cut_skip'
local notify       = require 'src.notify'
local lang         = require 'src.lang'
local queue_daemon = require 'src.queue_daemon'

local M = {}

M.job        = nil
M.device     = nil
M.open_menu  = nil
M.close_menu = nil

local edit = nil

local option_keys = {
    "video_encoder", "quality", "preset", "keyframe_interval", "lossless_cut", "accurate_cut", "audio_encoder",
    "audio_bitrate", "tracks", "trash_source", "space_replacement", "show_stats_screen", "show_stats_terminal", "stats_osd_time"
}

local resolution_keys = { mode = "resolution_mode", scaler_down = "scaler_down", scaler_up = "scaler_up", pad_color = "pad_color" }

local function copy_effects(list)
    local out = {}
    for i, inst in ipairs(list) do
        local params = {}
        for k, v in pairs(inst.params or {}) do params[k] = v end
        out[i] = { name = inst.name, params = params, lines = inst.lines }
    end
    return out
end

function M.load(settings)
    for _, key in ipairs(option_keys) do
        if settings[key] ~= nil then state.override(key, settings[key]) end
    end
    state.override("fps", settings.fps_override and tostring(settings.fps_override) or "")
    state.override("effects_enabled", settings.effects ~= nil)
    if settings.effects then state.effects = copy_effects(settings.effects) end
    local res = settings.resolution
    state.override("resolution_enabled", res ~= nil)
    if res then
        state.override("resolution", res.text or resolution.format(res.layers))
        for field, key in pairs(resolution_keys) do
            if res[field] then state.override(key, res[field]) end
        end
    end
    state.mark_in            = settings.mark_in
    state.mark_out           = settings.mark_out
    state.cut_outs           = cut_out.copy(settings.cut_outs) or {}
    state.cut_from           = nil
    local default            = paths.resolve_absolute_path("", state.opts, tracks.container())
    state.custom_output_name = paths.same_path(default, settings.output_file) and "" or settings.output_file
    cut_skip.sync()
end

local function save_user()
    return {
        session            = state.snapshot(),
        effects            = effects.track(effects.snapshot()),
        mark_in            = state.mark_in,
        mark_out           = state.mark_out,
        cut_outs           = state.cut_outs,
        cut_from           = state.cut_from,
        custom_output_name = state.custom_output_name
    }
end

local function restore_user(saved, moved)
    local kept = {}
    for _, inst in ipairs(saved.effects) do
        if effects.preset(inst.name) then kept[#kept + 1] = inst end
    end
    state.restore(saved.session)
    state.effects = kept
    if moved then return tracks.reset() end
    state.mark_in            = saved.mark_in
    state.mark_out           = saved.mark_out
    state.cut_outs           = saved.cut_outs
    state.cut_from           = saved.cut_from
    state.custom_output_name = saved.custom_output_name
    cut_skip.sync()
end

local function remove_inserted(e)
    local at = e.inserted
    if mp.get_property("playlist/" .. at .. "/filename") == e.job.settings.input_file then
        mp.commandv("playlist-remove", tostring(at))
    end
end

local function go_back(e, done)
    local back = e.back
    if back.pos < 0 then
        mp.set_property("idle", "yes")
        remove_inserted(e)
        return done()
    end
    e.waiting = function(matched)
        if matched then
            if back.time then mp.commandv("seek", tostring(back.time), "absolute+exact") end
            mp.set_property_native("pause", back.pause)
        end
        remove_inserted(e)
        done()
    end
    e.waiting_path = back.path
    mp.set_property("playlist-pos", tostring(back.pos))
end

local function finish(new, stay)
    local e   = edit
    e.editing = false
    local function done()
        restore_user(e.saved, stay)
        edit     = nil
        M.job    = nil
        M.device = nil
        M.close_menu()
        if e.job.daemon then queue_daemon.edit_done(e.job, new) else render.edit_done(e.job, new) end
        if not stay then e.on_done() end
    end
    if stay or not e.inserted then return done() end
    go_back(e, done)
end

local function begin()
    if edit.inserted then mp.commandv("seek", tostring(edit.job.settings.mark_in or 0), "absolute+exact") end
    M.load(edit.job.settings)
    M.device     = edit.job.settings.device
    edit.editing = true
    M.open_menu()
end

function M.start(job, on_done)
    local input = job.settings.input_file
    if not paths.is_url(input) and not utils.file_info(input) then
        local _, name = utils.split_path(input)
        notify.show(lang.t("edit_source_missing", { name = name }), true, "error")
        return on_done()
    end
    edit = {
        job     = job,
        on_done = on_done,
        saved   = save_user(),
        back    = {
            path  = mp.get_property("path"),
            pos   = mp.get_property_number("playlist-pos", -1),
            time  = mp.get_property_number("time-pos"),
            pause = mp.get_property_native("pause")
        }
    }
    M.job         = job
    queue.editing = job
    queue_daemon.hold(job)
    if edit.back.path and paths.same_path(edit.back.path, input) then return begin() end

    mp.commandv("loadfile", input, "append")
    edit.inserted = mp.get_property_number("playlist-count", 1) - 1
    if edit.back.pos >= 0 and edit.inserted ~= edit.back.pos + 1 then
        mp.commandv("playlist-move", tostring(edit.inserted), tostring(edit.back.pos + 1))
        edit.inserted = edit.back.pos + 1
    end
    edit.waiting      = function(matched, failed)
        if matched then return begin() end
        finish(nil, not failed)
    end
    edit.waiting_path = input
    mp.set_property("playlist-pos", tostring(edit.inserted))
end

function M.place(job)
    local old = edit.job.settings
    local out = job.settings.output_file
    if not paths.same_path(out, old.output_file) and queue.read_later(edit.job, out) then
        local _, name = utils.split_path(out)
        notify.show(lang.t("queue_source_needed", { name = name }), true, "warn")
        return M.open_menu()
    end
    finish(job)
end

function M.cancel()
    if edit and edit.editing then finish(nil) end
end

function M.parts()
    if not edit then return {} end
    return { lang.t("menu_render_queue"), edit.job.settings.final_name }
end

function M.file_loaded()
    if not edit then return end
    local path = mp.get_property("path")
    if edit.waiting then
        local fn     = edit.waiting
        edit.waiting = nil
        return fn(paths.same_path(path, edit.waiting_path))
    end
    if edit.editing and not paths.same_path(path, edit.job.settings.input_file) then
        notify.show(lang.t("edit_file_changed"), true, "warn")
        finish(nil, true)
    end
end

mp.register_event("end-file", function(ev)
    if not (edit and edit.waiting and ev.reason == "error") then return end
    local _, name = utils.split_path(edit.waiting_path)
    notify.show(lang.t("edit_open_failed", { name = name }), true, "error")
    local fn     = edit.waiting
    edit.waiting = nil
    fn(false, true)
end)

return M
