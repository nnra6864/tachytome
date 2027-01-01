local mp          = require 'mp'
local utils       = require 'mp.utils'
local platform    = require 'src.platform'
local paths       = require 'src.paths'
local build       = require 'src.build'
local source      = require 'src.source'
local process     = require 'src.process'
local file_lines  = require 'src.file_lines'
local queue       = require 'src.queue'
local state       = require 'src.state'
local notify      = require 'src.notify'
local ui_choice   = require 'src.ui_choice'
local ui_confirm  = require 'src.ui_confirm'
local lang        = require 'src.lang'
local probe       = require 'src.probe'
local drafts      = require 'src.drafts'
local ytdl        = require 'src.ytdl'
local trash       = require 'src.trash'
local daemon      = require 'src.daemon'
local daemon_jobs = require 'src.daemon_jobs'
local render      = require 'src.render'
local join_sweep  = require 'src.join_sweep'

local editors = {
    eff  = { module = require 'src.ui_effect_edit', label = "menu_effects" },
    res  = { module = require 'src.ui_resolution', label = "menu_resolution" },
    trk  = { module = require 'src.ui_tracks', label = "menu_tracks" },
    menu = { module = require 'src.ui_menu_edit', label = "menu_menu_preset" }
}

local M = {}

local can_suspend = platform.name ~= "windows"

local orphan_checked_dirs   = {}
local dismissed_temps       = {}
local pending_temp_prompts  = {}
local temp_prompt_scheduled = false

local function is_live_temp_name(name)
    if queue.active and queue.active.runtime.temp_file and name == queue.temp_base_name(queue.active.runtime.temp_file) then return true end
    for _, q_job in ipairs(queue.jobs) do
        if q_job.runtime.temp_file and name == queue.temp_base_name(q_job.runtime.temp_file) then return true end
    end
    return false
end

local function all_queue_referenced_temps()
    local set = {}
    for _, path in ipairs(queue.scan_files()) do
        local parsed = queue.read_file(path)
        if type(parsed) == "table" and type(parsed.items) == "table" then
            for _, raw in ipairs(parsed.items) do
                local it = queue.read_item(raw)
                if it and type(it.runtime.temp_file) == "string" then
                    set[queue.temp_base_name(it.runtime.temp_file)] = true
                end
            end
        end
    end
    for _, entry in ipairs(daemon_jobs.pending()) do
        if type(entry.temp) == "string" then set[queue.temp_base_name(entry.temp)] = true end
        if type(entry.cut) == "table" then set[queue.temp_base_name(entry.cut.path)] = true end
    end
    return set
end

local function show_temp_orphan_dialog(entry, on_done)
    local lines = { entry.dir }
    for _, name in ipairs(entry.files) do lines[#lines + 1] = name end

    ui_choice.show(lang.t("leftovers_title"), "", {
        { label = lang.t("choice_keep") },
        { label = lang.t("choice_delete") }
    }, 1, function(idx)
        if idx == 2 then
            for _, name in ipairs(entry.files) do
                queue.delete_temp_file(utils.join_path(entry.dir, name))
            end
            notify.show(lang.t("leftovers_deleted"), true)
        else
            for _, name in ipairs(entry.files) do dismissed_temps[name] = true end
            notify.show(lang.t("leftovers_kept"), true)
        end
        if on_done then on_done() end
    end, lines)
end

local pump_temp_prompts

local function queue_temp_prompt(dir, files)
    table.insert(pending_temp_prompts, {dir = dir, files = files})
    if not temp_prompt_scheduled then
        temp_prompt_scheduled = true
        mp.add_timeout(0.7, pump_temp_prompts)
    end
end

pump_temp_prompts = function()
    temp_prompt_scheduled = false

    if state.ui_owner then
        temp_prompt_scheduled = true
        mp.add_timeout(0.3, pump_temp_prompts)
        return
    end

    local entry = table.remove(pending_temp_prompts, 1)
    if not entry then return end

    show_temp_orphan_dialog(entry, function()
        if not temp_prompt_scheduled then
            temp_prompt_scheduled = true
            mp.add_timeout(0.1, pump_temp_prompts)
        end
    end)
end

function M.check_orphan_temp_files(dir)
    if not dir or dir == "" or orphan_checked_dirs[dir] then return end
    orphan_checked_dirs[dir] = true

    local entries = utils.readdir(dir)
    if not entries then return end

    local referenced = all_queue_referenced_temps()

    local orphans = {}
    for _, name in ipairs(entries) do
        if name:sub(1, #build.temp_prefix) == build.temp_prefix
            and not is_live_temp_name(name)
            and not referenced[name]
            and not dismissed_temps[name] then
            table.insert(orphans, name)
        end
    end

    if #orphans == 0 then return end

    mp.msg.warn(string.format("Found %d leftover temp render file(s) in %s with no render queue.",
        #orphans, dir))
    queue_temp_prompt(dir, orphans)
end

local function kill_orphan_ffmpeg(item)
    local runtime = item.runtime
    if not can_suspend or type(runtime.pid_file) ~= "string" then return end

    local f = io.open(runtime.pid_file, "r")
    if not f then return end
    local pid = tonumber(f:read("*l"))
    f:close()
    os.remove(runtime.pid_file)

    if not pid then return end
    local comm = process.process_comm(pid)
    if not (comm and comm:find("ffmpeg", 1, true)) then return end

    local args = process.process_args(pid)
    if not (args and runtime.temp_file and args:find(runtime.temp_file, 1, true)) then
        mp.msg.warn("Not killing pid " .. tostring(pid) .. ": it is ffmpeg but not this render's process.")
        return
    end

    process.signal_pid(pid, "KILL")
    mp.msg.warn("Killed orphaned ffmpeg from crashed render: " .. tostring(item.settings.final_name))
end

local function collect_orphan_queues()
    local orphans = {}
    for _, path in ipairs(queue.scan_files()) do
        local text   = file_lines.read_text(path)
        local parsed = text and utils.parse_json(text)
        if not text then
            mp.msg.warn("Can't read render queue file: " .. path)
        elseif type(parsed) ~= "table" or type(parsed.items) ~= "table" then
            local pid = tonumber(path:match("queue%-(%d+)%.json$"))
            if pid == queue.own_pid or not process.mpv_alive(pid) then file_lines.set_aside(path) end
        else
            local items = {}
            for _, raw in ipairs(parsed.items) do
                local it = queue.read_item(raw)
                if it and it.status ~= "done" and it.status ~= "failed" and type(it.settings.input_file) == "string" and type(it.settings.output_file) == "string" then
                    table.insert(items, it)
                end
            end

            local owner = tonumber(parsed.owner_pid)
            local alive = owner and process.mpv_alive(owner) and (owner ~= queue.own_pid or queue.has_saved)
            if #items == 0 then
                if #parsed.items == 0 or not alive then os.remove(path) end
            elseif alive then
                mp.msg.info("Render queue is owned by a running mpv instance (pid " .. owner .. "), skipping recovery.")
            else
                table.insert(orphans, {path = path, owner_pid = owner, items = items})
            end
        end
    end
    return orphans
end

local function show_recover_dialog(file, on_recover, on_discard, on_ignore)
    local lines = { lang.t("recovery_owner") .. (file.owner_pid and string.format(" (pid %d)", file.owner_pid) or "") }
    for _, it in ipairs(file.items) do
        lines[#lines + 1] = string.format("%s [%s]", it.settings.final_name, tostring(it.status))
    end

    ui_choice.show(lang.t("recovery_title"), "", {
        { label = lang.t("choice_recover") },
        { label = lang.t("choice_discard") },
        { label = lang.t("choice_ignore") }
    }, 3, function(idx)
        if idx == 1 then
            if on_recover then on_recover() end
        elseif idx == 2 then
            if on_discard then on_discard() end
        elseif idx == 3 then
            if on_ignore then on_ignore() end
        end
    end, lines)
end

local function skip(it, reason)
    queue.delete_temp_file(it.runtime.temp_file)
    notify.show(lang.t("recovery_skipped", { reason = reason, name = it.settings.final_name }), true, "warn")
end

local function adopt_orphan_queue(file, on_done)
    local kept = {}
    probe.async(function()
        local adopted = {}
        for _, it in ipairs(file.items) do
            if it.status == "active" or it.status == "paused" then
                kill_orphan_ffmpeg(it)
            end
            local settings = it.settings

            if not paths.is_url(settings.input_file) and not utils.file_info(settings.input_file) then
                it.status       = "queued"
                kept[#kept + 1] = it
                notify.show(lang.t("recovery_kept", { name = settings.final_name }), true, "warn")
            elseif settings.input_headers and not source.has_headers(settings.input_file) then
                skip(it, lang.t("recovery_no_headers"))
            elseif (tonumber(settings.mark_out) or 0) <= (tonumber(settings.mark_in) or 0) then
                skip(it, lang.t("recovery_bad_marks"))
            else
                local job, err = build.job(settings)
                if job then
                    queue.delete_temp_file(it.runtime.temp_file)
                    adopted[#adopted + 1] = job
                else
                    skip(it, err)
                end
            end
        end
        return adopted
    end, function(adopted)
        adopted = adopted or {}
        if #adopted > 0 and daemon.running() then
            for _, job in ipairs(adopted) do render.submit_daemon(job) end
            queue.close_file(file, kept)
            if on_done then on_done() end
            return
        end
        for _, job in ipairs(adopted) do table.insert(queue.jobs, job) end
        if #adopted > 0 then
            queue.total_jobs   = queue.total_jobs + #adopted
            queue.queue_paused = true
            notify.show(lang.t("recovery_done"), true)
        end
        if file.path == queue.path or queue.save() then queue.close_file(file, kept) end
        if on_done then on_done() end
    end)
end

local function discard_orphan_queue(file)
    for _, it in ipairs(file.items) do
        if it.status == "active" or it.status == "paused" then
            kill_orphan_ffmpeg(it)
        end
        queue.delete_temp_file(it.runtime.temp_file)
    end
    os.remove(file.path)
end

local prompt_drafts

local function next_draft(list, idx)
    if state.ui_owner then return mp.add_timeout(0.3, function() next_draft(list, idx) end) end
    prompt_drafts(list, idx)
end

prompt_drafts = function(list, idx)
    local rec = list[idx]
    if not rec then return end
    local editor = editors[rec.kind]
    if not editor then return prompt_drafts(list, idx + 1) end

    local owner = tonumber(rec.owner_pid)
    local lines = {
        lang.t("recovery_owner") .. (owner and string.format(" (pid %d)", owner) or ""),
        string.format("%s: %s", lang.t(editor.label), tostring(rec.name or ""))
    }
    ui_choice.show(lang.t("drafts_title"), "", {
        { label = lang.t("choice_recover") },
        { label = lang.t("choice_discard") },
        { label = lang.t("choice_ignore") }
    }, 3, function(choice)
        if choice == 1 or choice == 2 then drafts.remove(rec) end
        if choice == 1 then editor.module.recover(rec.data) end
        next_draft(list, idx + 1)
    end, lines)
end

local function prompt_trash(list, idx)
    local file = list[idx]
    if not file then return next_draft(drafts.scan(), 1) end
    if state.ui_owner then return mp.add_timeout(0.3, function() prompt_trash(list, idx) end) end
    local lines = { lang.t("recovery_owner") .. string.format(" (pid %d)", file.owner_pid) }
    for _, it in ipairs(file.items) do lines[#lines + 1] = paths.display_path(it.path) end
    ui_choice.show(lang.t("trash_recovery_title"), "", {
        { label = lang.t("choice_trash") },
        { label = lang.t("choice_keep") },
        { label = lang.t("choice_ignore") }
    }, 3, function(choice)
        if choice == 1 then trash.adopt(file, state.trash_path) end
        if choice == 2 then os.remove(file.path) end
        prompt_trash(list, idx + 1)
    end, lines)
end

local prompt_orphan_queues

local function startup_recovery()
    if state.ui_owner then return mp.add_timeout(0.5, startup_recovery) end
    prompt_orphan_queues(collect_orphan_queues(), 1)
end

prompt_orphan_queues = function(orphans, idx)
    if idx > #orphans then
        ytdl.clean()
        process.clean_records()
        return prompt_trash(trash.orphans(), 1)
    end

    local file = orphans[idx]
    mp.msg.info(string.format("Found interrupted render queue%s: %d item(s)",
        file.owner_pid and (" from mpv pid " .. tostring(file.owner_pid)) or "", #file.items))

    local function ask()
        show_recover_dialog(file, function()
            adopt_orphan_queue(file, function()
                prompt_orphan_queues(orphans, idx + 1)
            end)
        end, function()
            local lines = {}
            for i, it in ipairs(file.items) do lines[i] = string.format("%s [%s]", it.settings.final_name, tostring(it.status)) end
            ui_confirm.show(lang.t("recovery_discard_confirm"), lang.t("recovery_discard_body"), function()
                discard_orphan_queue(file)
                prompt_orphan_queues(orphans, idx + 1)
            end, ask, lines)
        end, function()
            prompt_orphan_queues(orphans, idx + 1)
        end)
    end
    ask()
end

process.record_own()
join_sweep.listen()
mp.add_timeout(0.5, startup_recovery)

return M
