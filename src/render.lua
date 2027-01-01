local mp           = require 'mp'
local utils        = require 'mp.utils'
local platform     = require 'src.platform'
local paths        = require 'src.paths'
local probe        = require 'src.probe'
local fmt          = require 'src.fmt'
local file_lines   = require 'src.file_lines'
local stats        = require 'src.stats'
local queue        = require 'src.queue'
local state        = require 'src.state'
local notify       = require 'src.notify'
local theme        = require 'src.theme'
local process      = require 'src.process'
local ui_choice    = require 'src.ui_choice'
local ui_confirm   = require 'src.ui_confirm'
local tracks       = require 'src.tracks'
local trash        = require 'src.trash'
local daemon_trash = require 'src.daemon_trash'
local lang         = require 'src.lang'
local source       = require 'src.source'
local options      = require 'src.options'
local encoders     = require 'src.encoders'
local capable      = require 'src.capable'
local daemon       = require 'src.daemon'
local daemon_jobs  = require 'src.daemon_jobs'
local devices      = require 'src.daemon_devices'

local M = {}

local current_req = nil

local os_name     = platform.name
local can_suspend = os_name ~= "windows"

local stats_ov    = mp.create_osd_overlay("ass-events")
local stats_timer = nil

local log_dir   = utils.join_path(platform.get_state_dir(), "logs")
local log_keep  = 20
local error_max = 120

local follow_every = 5

local function quote(arg)
    if arg:match("^[%w%-%._/:=+,@%%]+$") then return arg end
    return "'" .. arg:gsub("'", "'\\''") .. "'"
end

local error_words = { "error", "invalid", "not supported", "not found", "could not", "cannot", "unable", "failed", "no such", "no capable" }

local function is_error(line)
    local lower = line:lower()
    for _, word in ipairs(error_words) do
        if lower:find(word, 1, true) then return true end
    end
    return false
end

local function failure_log(args, stderr)
    local command = {}
    for i, arg in ipairs(args) do command[i] = quote(tostring(arg)) end
    local lines   = { table.concat(command, " "), "" }
    local last    = nil
    local cause   = nil
    local running = false
    for line in (stderr or ""):gmatch("[^\r\n]+") do
        if not line:match("^frame=") and not line:match("^size=") and not line:match("^Conversion failed") then
            lines[#lines + 1] = line
            if line:match("%S") then last = line end
            if line:match("^Press %[q%]") then
                running = true
                cause   = nil
            elseif not cause and is_error(line) then
                cause = line
            end
        end
    end
    if not running then cause = cause or last end
    local shown = (cause or last or lang.t("render_no_error")):gsub("^%[[^%]]*%]%s*", ""):gsub("^%[[^%]]*%]%s*", "")
    if #shown > error_max then shown = shown:sub(1, error_max - 3) .. "..." end
    return lines, shown
end

local function write_log(name, lines)
    platform.ensure_dir(log_dir)
    local path = utils.join_path(log_dir, os.date("%Y%m%d-%H%M%S") .. "-" .. name .. ".log")
    if not file_lines.write(path, lines) then return nil end

    local logs = utils.readdir(log_dir, "files") or {}
    table.sort(logs)
    for i = 1, #logs - log_keep do os.remove(utils.join_path(log_dir, logs[i])) end
    return path
end

function M.read_progress(content, runtime)
    local function last(key)
        local out = nil
        for v in content:gmatch(key .. "=%s*([%d%.]+)") do out = tonumber(v) end
        return out
    end

    local done, total, rate
    if runtime.total_frames then
        done, total, rate = last("frame"), runtime.total_frames, last("fps")
    else
        local time_us = last("out_time_us")
        done, total, rate = time_us and time_us / 1000000, runtime.duration, last("speed")
    end
    if not done or not total or total <= 0 then return nil end

    local percent = math.max(0, math.min(99, math.floor(done / total * 100)))
    local eta     = (rate and rate > 0) and math.max(0, (total - done) / rate) or nil
    return percent, eta
end

function M.progress_text(runtime)
    if not runtime.percent then return nil end
    if runtime.eta then return lang.t("queue_progress_eta", { percent = runtime.percent, eta = fmt.format_duration(runtime.eta) }) end
    return lang.t("queue_progress", { percent = runtime.percent })
end

function M.cancel_render()
    mp.osd_message("", 0)

    if queue.is_rendering and queue.active and current_req then
        queue.active.runtime.cancelled = true
        mp.abort_async_command(current_req)
    else
        notify.show(lang.t("render_no_active"), true, "warn")
    end
end

local function in_daemon()
    return daemon.running() and not queue.active and #queue.jobs == 0
end

function M.is_paused()
    if not in_daemon() then return queue.render_paused or queue.queue_paused end
    local now = daemon_jobs.pausing()
    return #now.rendering == 0 and (#now.paused > 0 or now.queue)
end

local function read_active_pid()
    if not queue.active or not queue.active.runtime.pid_file then return nil end
    local f = io.open(queue.active.runtime.pid_file, "r")
    if not f then return nil end
    local pid = tonumber(f:read("*l"))
    f:close()
    return pid
end

local function switch_daemon(entries, request, key)
    if #entries == 0 then return false end
    local names = {}
    for i, entry in ipairs(entries) do
        daemon.send(request, { id = entry.id })
        names[i] = (entry.settings or {}).final_name or entry.id
    end
    notify.show(lang.t(key, { name = table.concat(names, ", ") }), true)
    return true
end

function M.toggle_daemon_pause(entry)
    local now = daemon_jobs.pausing(entry and entry.id)
    if switch_daemon(now.rendering, "pause", "render_paused") then return end
    if switch_daemon(now.paused, "resume", "render_resumed") then return end
    if entry then return notify.show(lang.t("queue_only_running"), true) end
    if now.queue then
        daemon.send("queue_resume")
        return notify.show(lang.t("queue_resumed"), true)
    end
    if now.waiting then
        daemon.send("queue_pause")
        return notify.show(lang.t("queue_paused"), true)
    end
    notify.show(lang.t("render_no_active"), true, "warn")
end

function M.toggle_pause()
    if in_daemon() then return M.toggle_daemon_pause() end
    if not queue.is_rendering or not queue.active then
        queue.queue_paused = not queue.queue_paused
        if queue.queue_paused then
            notify.show(lang.t("queue_paused"), true)
        else
            notify.show(lang.t("queue_resumed"), true)
            M.process_queue()
        end
        return
    end

    if not can_suspend then
        queue.queue_paused = not queue.queue_paused
        if queue.queue_paused then
            notify.show(lang.t("queue_pausing"), true)
        else
            notify.show(lang.t("queue_resumed"), true)
            M.process_queue()
        end
        return
    end

    if queue.render_paused then
        if queue.active.runtime.paused_pid then
            process.signal_pid(queue.active.runtime.paused_pid, "CONT")
            queue.render_paused = false
            queue.queue_paused  = false
            queue.save()
            notify.show(lang.t("render_resumed", { name = queue.active.settings.final_name }), true)
        else
            notify.show(lang.t("render_cant_resume"), true, "error")
        end
        return
    end

    local pid = read_active_pid()
    if not pid then
        notify.show(lang.t("render_starting"), true, "warn")
        return
    end

    process.signal_pid(pid, "STOP")
    queue.active.runtime.paused_pid = pid
    queue.render_paused             = true
    queue.queue_paused              = true
    queue.save()
    notify.show(lang.t("render_paused", { name = queue.active.settings.final_name }), true)
end

local function rendered_of(settings, output_size, duration, render_time)
    local input_size, input_duration = settings.input_size, settings.input_duration
    if settings.joined then
        input_size, input_duration = 0, 0
        for _, clip in ipairs(settings.joined) do
            input_size     = input_size + clip.size
            input_duration = input_duration + clip.duration
        end
    end
    return {
        input_file      = settings.download or settings.input_file,
        joined          = settings.joined,
        input_size      = input_size,
        input_duration  = input_duration,
        output_size     = output_size,
        output_duration = duration,
        render_time     = render_time
    }
end

local function show_rendered(settings, rendered)
    local msg_body, msg_osd_body, msg_width = stats.get_formatted_stats(rendered)

    local msg_title = settings.final_name
    local pad_len   = math.max(0, msg_width - fmt.text_len(msg_title))
    local pad       = string.rep("\\h", pad_len)
    local full_osd  = string.format("%s%s%s%s%s%s%s\\N\\N%s", theme.c("text_color"), theme.align(1), theme.f(false), theme.b(true), theme.escape(msg_title), pad, theme.b(false), msg_osd_body)

    if settings.show_stats_terminal then
        notify.show("\n" .. msg_title .. "\n" .. msg_body .. "\n", false)
    end
    if settings.show_stats_screen then
        stats_ov.data = full_osd
        stats_ov:update()
        if stats_timer then stats_timer:kill() end
        stats_timer = mp.add_timeout(settings.stats_osd_time, function() stats_ov:remove() end)
    end
end

local function complete_render(settings, runtime, render_wall_time, advance)
    local function finish_job(before_next)
        local output_info = utils.file_info(settings.output_file)
        local rendered    = rendered_of(settings, output_info and output_info.size or 0, runtime.duration, render_wall_time)
        stats.record_render(rendered)
        show_rendered(settings, rendered)
        advance(before_next)
    end

    local over_source = paths.reads(settings, settings.output_file)

    local function keep_temp(reason)
        notify.show(lang.t("render_move_failed", { path = settings.output_file }), true, "error")
        mp.msg.error(reason .. ", rendered file kept at: " .. runtime.temp_file)
        advance()
        trash.settle_sources(settings)
    end

    local function temp_gone()
        if utils.file_info(runtime.temp_file) then return false end
        if runtime.shared and utils.file_info(settings.output_file) then
            mp.msg.info("Already finished: " .. settings.output_file)
        else
            notify.show(lang.t("render_move_failed", { path = settings.output_file }), true, "error")
            mp.msg.error("Rendered file is gone: " .. runtime.temp_file)
            trash.cancel_sources(settings)
        end
        advance()
        return true
    end

    local function moved(trashed)
        finish_job(function(advance)
            if trashed then
                local how = trash.take(settings.output_file)
                if how or over_source then stats.record_trash(settings.output_file, how or "after_render") end
            end
            if settings.trash_source then return trash.request_sources(settings, "after_render", advance) end
            advance()
        end)
    end

    local place

    local function move_into_place(trashed)
        if temp_gone() then return end
        local target = settings.output_file
        file_lines.move(runtime.temp_file, target, function(ok, err)
            if not ok then return keep_temp("Rename failed (" .. tostring(err) .. ")") end
            if settings.output_file == target then return moved(trashed) end
            runtime.temp_file = target
            place()
        end)
    end

    place = function()
        if temp_gone() then return end
        if not settings.trash_path or not utils.file_info(settings.output_file) then return move_into_place(false) end
        trash.now(settings.output_file, settings.trash_path, nil, function(trashed)
            if not trashed then return keep_temp("Could not trash " .. settings.output_file) end
            move_into_place(true)
        end)
    end

    place()
end

local function draw_lines(overlay, lines)
    overlay.data = string.format("%s%s%s%s", theme.align(9), theme.f(true), theme.a("66"), table.concat(lines, "\\N"))
    overlay:update()
end

local function draw_progress(overlay, prefix, name, progress)
    draw_lines(overlay, { prefix .. lang.t("render_progress", { name = name, progress = progress }) })
end

local function add_failed(settings, lines, last)
    table.insert(queue.failed, {
        settings = settings,
        log      = lines,
        log_file = write_log(settings.final_name, lines),
        error    = last
    })
    notify.show(lang.t("render_failed", { name = settings.final_name, error = last }), true, "error")
    mp.msg.error(table.concat(lines, "\n"))
end

local function waits(index)
    local settings = queue.jobs[index].settings
    return queue.shares_file(settings, index) or daemon_jobs.shares_file(settings)
end

local function next_job()
    for i, job in ipairs(queue.jobs) do
        if job == queue.editing then return nil end
        if not waits(i) then return i end
    end
end

function M.process_queue()
    if queue.is_rendering or queue.queue_paused then return end
    local index = next_job()
    if not index then return end

    queue.is_rendering    = true
    queue.render_paused   = false
    queue.current_job_num = queue.current_job_num + 1
    queue.active          = table.remove(queue.jobs, index)

    local active_job = queue.active
    local settings   = active_job.settings
    local runtime    = active_job.runtime

    local temp_dir      = os.getenv("TMPDIR") or os.getenv("TEMP") or os.getenv("TMP") or "/tmp"
    local file_id       = tostring(queue.own_pid) .. "_" .. tostring(queue.current_job_num)
    local progress_file = utils.join_path(temp_dir, "tachytome_prog_" .. file_id .. ".log")
    local pid_file      = utils.join_path(temp_dir, "tachytome_pid_" .. file_id .. ".log")
    runtime.pid_file    = pid_file

    runtime.args[runtime.output_arg_index] = runtime.temp_file
    for i = 2, #runtime.args do
        if runtime.args[i - 1] == "-i" and runtime.args[i]:sub(1, 5) ~= "data:" then runtime.args[i] = source.file(settings.input_file) end
    end

    table.insert(runtime.args, "-progress")
    table.insert(runtime.args, progress_file)

    local launch_args = runtime.args
    if can_suspend then
        launch_args = {"sh", "-c", 'echo $$ > "$1"; shift; exec "$@"', "tachytome", pid_file}
        for _, v in ipairs(runtime.args) do table.insert(launch_args, v) end
    end

    local name_no_ext      = theme.escape(settings.final_name:match("^(.*)%.[^%.]+$") or settings.final_name)
    local progress_overlay = mp.create_osd_overlay("ass-events")

    local function get_queue_str()
        return (queue.total_jobs > 1) and string.format("[%d/%d] ", queue.current_job_num, queue.total_jobs) or ""
    end

    draw_progress(progress_overlay, get_queue_str(), name_no_ext, lang.t("queue_progress", { percent = 0 }))
    trash.refresh_osd()

    notify.show(lang.t("render_started", { name = settings.final_name }), true)

    local progress_timer = mp.add_periodic_timer(0.5, function()
        local f = io.open(progress_file, "rb")
        if f then
            local size = f:seek("end")
            if size and size > 0 then
                local read_size = math.min(size, 2048)
                f:seek("set", size - read_size)
                local content = f:read("*all")

                -- frame= over out_time_us, copied audio runs ahead of encoded video and makes out_time_us spike
                local percent, eta = M.read_progress(content, runtime)

                if percent then
                    runtime.percent = percent
                    runtime.eta     = eta
                    draw_progress(progress_overlay, get_queue_str(), name_no_ext, theme.escape(M.progress_text(runtime)))
                end
            end
            f:close()
        end
    end)

    local render_start_time = mp.get_time()

    current_req = mp.command_native_async({
        name = "subprocess",
        args = launch_args,
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(success, result, error)
        local render_wall_time = mp.get_time() - render_start_time

        if progress_timer then progress_timer:kill() end
        if progress_overlay then progress_overlay:remove() end
        os.remove(progress_file)
        os.remove(pid_file)

        local function reset_and_advance(before_next)
            if runtime.replacement then
                table.insert(queue.jobs, 1, runtime.replacement)
                queue.current_job_num = queue.current_job_num - 1
                notify.show(lang.t("render_restarting", { name = runtime.replacement.settings.final_name }), true)
            end
            queue.is_rendering  = false
            queue.render_paused = false
            queue.active        = nil
            current_req         = nil
            queue.release(settings)
            trash.refresh_osd()
            if #queue.jobs == 0 then
                queue.total_jobs      = 0
                queue.current_job_num = 0
            end
            queue.save()
            if before_next then return before_next(M.process_queue) end
            M.process_queue()
        end

        local function settle()
            if runtime.replacement then
                queue.delete_temp_file(runtime.temp_file)
                return reset_and_advance()
            end

            if runtime.cancelled then
                queue.delete_temp_file(runtime.temp_file)
                notify.show(lang.t("render_cancelled", { name = settings.final_name }), true)
                reset_and_advance()
                trash.settle_sources(settings)
                return
            end

            if result and result.status == 0 then
                complete_render(settings, runtime, render_wall_time, reset_and_advance)
            else
                queue.delete_temp_file(runtime.temp_file)
                local lines, last = failure_log(source.hide(runtime.args), result and result.stderr or tostring(error))
                add_failed(settings, lines, last)
                reset_and_advance()
            end
        end

        if queue.editing == active_job then
            runtime.held = settle
            return
        end
        settle()
    end)

    queue.save()
end

local function queue_local(job, on_complete)
    table.insert(queue.jobs, job)
    queue.total_jobs = queue.total_jobs + 1
    paths.save_history(state.path_history)
    if waits(#queue.jobs) then
        notify.show(lang.t("queue_added_waits", { name = job.settings.final_name }), true)
    elseif queue.is_rendering then
        notify.show(lang.t("queue_added", { name = job.settings.final_name }), true)
    elseif queue.queue_paused then
        notify.show(lang.t("queue_added_paused", { name = job.settings.final_name }), true)
    end
    M.process_queue()
    queue.save()
    if on_complete then on_complete() end
end

local daemon_hooks = {}

function daemon_hooks.lost(job, unread)
    if unread then return queue_local(job) end
    local reason = lang.t("render_error_lost")
    add_failed(job.settings, { reason }, reason)
end

local function release_daemon(settings, id)
    if settings.joined then return queue.release(settings) end
    if not settings.download then return end
    for _, other in ipairs(daemon_jobs.pending()) do
        local o = other.settings or {}
        if other.id ~= id and o.download and paths.same_path(o.input_file, settings.input_file) then return end
    end
    queue.release(settings)
end

function daemon_hooks.finish(entry, ack)
    local settings = entry.settings or {}
    local runtime  = daemon_jobs.runtime_of(entry)
    local wall     = daemon_jobs.wall_time(entry.id)
    complete_render(settings, runtime, wall, function(before_next)
        release_daemon(settings, entry.id)
        trash.refresh_osd()
        ack()
        if before_next then before_next(function() end) end
    end)
end

function daemon_hooks.finished(entry)
    local settings = entry.settings or {}
    local done     = entry.finished
    show_rendered(settings, rendered_of(settings, done.output_size, daemon_jobs.runtime_of(entry).duration, done.render_s))
    stats.refresh()
    release_daemon(settings, entry.id)
    if settings.trash_source then trash.say_waiting(settings) end
    trash.follow()
end

local error_keys = { encoder = true, args = true, transfer = true, unreachable = true, headers = true, spawn = true }

local function unmoved_text(entry)
    if entry.error ~= "move" and entry.error ~= "gone" then return nil end
    return lang.t("render_move_failed", { path = (entry.settings or {}).output_file or entry.id })
end

local function error_text(entry)
    if unmoved_text(entry) then return unmoved_text(entry) end
    if not error_keys[entry.error] then return nil end
    if entry.error == "encoder" then return capable.none_text(entry.needs or {}, entry.device) end
    return lang.t("render_error_" .. entry.error)
end

function M.daemon_error(entry)
    local known = error_text(entry)
    if known then return known end
    local info    = daemon.read("jobs/" .. entry.id .. ".json") or {}
    local _, last = failure_log({}, info.log or info.error or entry.error)
    return last
end

function daemon_hooks.failed(entry, info)
    local settings    = entry.settings or {}
    local lines, last = failure_log(source.hide(entry.args or {}), info.log or info.error or entry.error)
    last              = error_text(entry) or last
    write_log(settings.final_name or entry.id, lines)
    notify.show(unmoved_text(entry) or lang.t("render_failed", { name = settings.final_name or entry.id, error = last }), true, "error")
    mp.msg.error(table.concat(lines, "\n"))
end

local daemon_overlay = nil

function M.daemon_progress(entry)
    if entry.state == "cutting" then return lang.t("queue_cutting") end
    local info = daemon.read("jobs/" .. entry.id .. ".json") or {}
    if entry.state == "uploading" or entry.state == "downloading" then
        local total   = tonumber(info.total) or 0
        local percent = info.state == entry.state and total > 0 and math.floor((tonumber(info.bytes) or 0) / total * 100) or 0
        return lang.t(entry.state == "uploading" and "queue_sending" or "queue_fetching", { percent = percent })
    end
    local runtime      = daemon_jobs.runtime_of(entry)
    local percent, eta = M.read_progress(info.progress or "", runtime)
    if percent then
        runtime.percent = percent
        runtime.eta     = eta
        return M.progress_text(runtime)
    end
    return lang.t("queue_progress", { percent = 0 })
end

function daemon_hooks.watched(list)
    local stops = state.opts.device_unreachable == "stop"
    for _, row in ipairs(devices.unreachable(function(name) return daemon_jobs.waits_for(list, name) end)) do
        local key = row.version and "devices_pair_" .. row.version or stops and "devices_unreachable_stop" or row.has_next and "devices_unreachable" or "devices_pair_unreachable"
        notify.show(lang.t(key, { name = row.name }), true, "warn")
    end
    for _, name in ipairs(devices.paused(function(name) return daemon_jobs.waits_for(list, name) end)) do
        notify.show(lang.t("devices_paused_waits", { name = name }), true, "warn")
    end
end

local function progress_line(row, total)
    local entry  = row.entry
    local final  = (entry.settings or {}).final_name or entry.id
    local device = daemon_jobs.device_of(entry)
    local prefix = total > 1 and string.format("[%d/%d] ", row.at, total) or ""
    local name   = final:match("^(.*)%.[^%.]+$") or final
    if entry.state == "paused" then name = lang.t("queue_paused_job", { name = name }) end
    return prefix .. lang.t(device and "render_progress_on" or "render_progress", {
        name     = theme.escape(name),
        device   = device and theme.escape(device),
        progress = theme.escape(M.daemon_progress(entry))
    })
end

function daemon_hooks.progress(active, total)
    if #active == 0 then
        if daemon_overlay then
            daemon_overlay:remove()
            daemon_overlay = nil
            trash.refresh_osd()
        end
        return
    end
    daemon_overlay = daemon_overlay or mp.create_osd_overlay("ass-events")
    local lines    = {}
    for i, row in ipairs(active) do lines[i] = progress_line(row, total) end
    draw_lines(daemon_overlay, lines)
end

local function queue_daemon(job, on_complete)
    paths.save_history(state.path_history)
    local settings = job.settings
    daemon_jobs.stop(job)
    local shares = daemon_jobs.shares_file(settings)
    daemon_jobs.start(job)
    local busy = false
    for _, other in ipairs(daemon_jobs.pending()) do
        if other.state ~= "done" and other.state ~= "failed" then busy = true end
    end
    if busy or shares then notify.show(lang.t(shares and "queue_added_waits" or "queue_added", { name = settings.final_name }), true) end
    M.submit_daemon(job)
    if on_complete then on_complete() end
end

function M.submit_daemon(job)
    stats.prepare()
    return daemon_jobs.submit(job, daemon_hooks) or queue_local(job)
end

function M.cancel_daemon(entry)
    local settings = entry.settings or {}
    if entry.state == "failed" then trash.cancel_sources(settings) end
    daemon_jobs.cancel(entry.id, function()
        trash.settle_sources(settings)
        release_daemon(settings, entry.id)
    end)
    daemon_jobs.watch(daemon_hooks)
end

function M.retry_daemon(entry)
    daemon_jobs.retry(entry.id)
    daemon_jobs.watch(daemon_hooks)
end

local function follow_daemon()
    if #queue.jobs > 0 then M.process_queue() end
    if not daemon.running() then return end
    daemon.attach()
    daemon_jobs.watch(daemon_hooks)
    trash.follow()
end

function M.follow_daemon()
    mp.add_periodic_timer(follow_every, follow_daemon)
end

function M.resume_daemon()
    if not daemon.running() and not devices.remote() and not daemon_jobs.unfinished() and #daemon_trash.items() == 0 then return end
    daemon.ensure(function(up)
        if not up then return end
        daemon.attach()
        daemon_jobs.watch(daemon_hooks)
    end)
end

local function queue_job(job, on_complete)
    daemon_jobs.start(job)
    daemon.ensure(function(up)
        if up and not queue.shares_file(job.settings) then return queue_daemon(job, on_complete) end
        daemon_jobs.stop(job)
        queue_local(job, on_complete)
    end)
end

M.queue_job = queue_job

local function remove_failed(rec)
    for i, r in ipairs(queue.failed) do
        if r == rec then
            table.remove(queue.failed, i)
            if rec.settings.download then queue.save() end
            return rec
        end
    end
end

function M.overwritten(input_file, own)
    if not queue.overwriter(input_file, own) then return false end
    local _, name = utils.split_path(input_file)
    notify.show(lang.t("render_source_overwritten", { name = name }), true, "warn")
    return true
end

function M.retry(rec, on_done)
    if rec.retrying or M.overwritten(rec.settings.input_file) then return end
    rec.retrying = true
    queue.build_job_async(rec.settings, function(job, err)
        rec.retrying = false
        if not job then
            notify.show(err, true, "error")
        else
            remove_failed(rec)
            queue_job(job)
        end
        if on_done then on_done() end
    end)
end

function M.edit_done(old, new)
    queue.editing = nil
    local rt      = old.runtime
    if queue.active == old then
        if new and queue.destructive(old.settings, new.settings) then
            rt.replacement = new
            if rt.held then return rt.held() end
            rt.cancelled = true
            if current_req then mp.abort_async_command(current_req) end
            return
        end
        if new then
            queue.set_output(old, new.settings.output_file)
            for key in pairs(queue.light_keys) do old.settings[key] = new.settings[key] end
            queue.save()
        end
        if rt.held then rt.held() end
        return
    end
    if not new then return M.process_queue() end
    if remove_failed(old) then return queue_job(new) end
    for i, job in ipairs(queue.jobs) do
        if job == old then
            queue.jobs[i] = new
            notify.show(lang.t("queue_updated", { name = new.settings.final_name }), true)
            queue.save()
            return M.process_queue()
        end
    end
    queue_job(new)
end

function M.dismiss(rec)
    remove_failed(rec)
    trash.cancel_sources(rec.settings)
    queue.release(rec.settings)
end

function M.has_losses(report)
    return #report.losses > 0 or #(report.dropped or {}) > 0
end

local function loss_name(loss)
    local name = lang.t(loss.key)
    if #loss.details > 0 then name = name .. " (" .. table.concat(loss.details, ", ") .. ")" end
    return name
end

function M.loss_lines(report)
    local lines = {}
    if #report.losses > 0 then
        lines[1] = lang.t("loss_unsupported", { container = report.container })
        for _, loss in ipairs(report.losses) do lines[#lines + 1] = loss_name(loss) end
        if #report.supported > 0 then
            lines[#lines + 1] = ""
            lines[#lines + 1] = lang.t("loss_supported")
            for _, ext in ipairs(report.supported) do lines[#lines + 1] = ext end
        end
    end
    if #(report.dropped or {}) > 0 then
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = lang.t("loss_encoder", { encoder = report.encoder })
        for _, loss in ipairs(report.dropped) do lines[#lines + 1] = loss_name(loss) end
    end
    return lines
end

function M.confirm_losses(job, on_yes, on_no)
    local report = job.runtime.losses
    if not M.has_losses(report) then return on_yes() end
    ui_confirm.show(lang.t("render_losses_title"), job.settings.final_name, on_yes, on_no, M.loss_lines(report))
end

local function flag_before(args, value)
    for i = 2, #args do
        if args[i] == value then return (args[i - 1]:gsub("^%-", "")) end
    end
end

function M.encoder_line(enc)
    local args = enc.args("q", "p")
    return string.format("%s: %s %s, %s %s", enc.name, flag_before(args, "q"):upper(), enc.quality, flag_before(args, "p"), enc.preset)
end

local function loss_keys(report)
    local keys = {}
    for i, loss in ipairs(report.losses) do keys[i] = loss.key end
    table.sort(keys)
    return table.concat(keys, ",")
end

function M.drops_hdr10plus(report)
    for _, loss in ipairs(report.dropped or {}) do
        if loss.key == "loss_hdr10plus" then return true end
    end
    return false
end

function M.hdr10plus_choices(report, aom_report, later)
    local keeps   = aom_report and #(aom_report.dropped or {}) == 0 and loss_keys(aom_report) == loss_keys(report)
    local choices = {}
    if keeps and not later then choices[#choices + 1] = "switch" end
    if keeps then choices[#choices + 1] = "once" end
    choices[#choices + 1] = "without"
    choices[#choices + 1] = "cancel"
    return choices
end

local function aom_settings(settings)
    local enc         = encoders.get("aom_av1")
    local out         = queue.copy_settings(settings)
    out.video_encoder = enc.name
    out.quality       = enc.quality
    out.preset        = enc.preset
    return out
end

function M.confirm_hdr10plus(job, later, on_job, on_no)
    queue.build_job_async(aom_settings(job.settings), function(aom_job)
        local report  = job.runtime.losses
        local ids     = M.hdr10plus_choices(report, aom_job and aom_job.runtime.losses, later)
        local lines   = M.loss_lines(report)
        local enc     = encoders.get("aom_av1")
        local choices = {}
        for i, id in ipairs(ids) do choices[i] = { label = lang.t("choice_" .. id, { encoder = enc.name }) } end
        if ids[1] ~= "without" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = M.encoder_line(enc)
        end
        ui_choice.show(lang.t("render_losses_title"), job.settings.final_name, choices, #ids, function(idx)
            local id = ids[idx]
            if id == "switch" then
                options.use_encoder(enc.name)
                on_no()
            elseif id == "once" then
                on_job(aom_job)
            elseif id == "without" then
                on_job(job)
            else
                on_no()
            end
        end, lines)
    end)
end

function M.show_exists(input_file, output_file, on_rename, on_overwrite, on_cancel)
    local _, name = utils.split_path(output_file)
    local title   = paths.same_path(paths.origin(input_file), output_file) and lang.t("render_exists_source") or nil
    local lines   = state.trash_path and { lang.t("render_overwrite_trash") } or {}
    ui_choice.show_exists(name, on_rename, on_overwrite, on_cancel, title, lines)
end

local function verify_and_queue(job, opts)
    local file_path = job.settings.output_file
    local function add()
        if opts.place then return opts.place(job) end
        queue_job(job, opts.on_complete)
    end
    if not queue.is_path_in_use(file_path) or (opts.own and paths.same_path(file_path, opts.own.settings.output_file)) then return add() end

    M.show_exists(job.settings.input_file, file_path, function()
        if opts.rename then
            opts.rename(function()
                queue.set_output(job, paths.resolve_absolute_path(state.custom_output_name, state.opts, tracks.container()))
                verify_and_queue(job, opts)
            end)
        end
    end, add, function()
        if opts.on_complete then opts.on_complete() end
    end)
end

local function when_free(fn)
    if not state.ui_owner then return fn() end
    mp.add_timeout(0.3, function() when_free(fn) end)
end

function M.start(settings, opts)
    local function done()
        if opts.on_complete then opts.on_complete() end
    end

    local input_file = settings.input_file
    if not input_file then
        notify.show(lang.t("no_video"), true, "error")
        return done()
    end
    if M.overwritten(input_file, opts.own) then return done() end

    probe.async(function()
        local seek_in = settings.lossless_cut and probe.resolve_mark_in(settings.mark_in, true, input_file) or settings.mark_in
        if settings.mark_out <= seek_in then
            return nil, lang.t("render_invalid_marks", { mark_in = fmt.format_time(seek_in), mark_out = fmt.format_time(settings.mark_out) }), "warn"
        end
        platform.ensure_dir((utils.split_path(settings.output_file)))
        return queue.build_job(settings)
    end, function(job, err, level)
        if not job then
            notify.show(err, true, level or "error")
            return done()
        end
        local missing = capable.missing(daemon_jobs.needs(job.runtime.args), job.settings.device)
        if missing then
            notify.show(missing, true, "error")
            return done()
        end
        local function queue_it(queued)
            if opts.checked then return queue_job(queued, opts.on_complete) end
            verify_and_queue(queued, opts)
        end
        local function confirm()
            if M.drops_hdr10plus(job.runtime.losses) then return M.confirm_hdr10plus(job, opts.later, queue_it, done) end
            M.confirm_losses(job, function() queue_it(job) end, done)
        end
        if opts.later and M.has_losses(job.runtime.losses) then return when_free(confirm) end
        confirm()
    end)
end

return M
