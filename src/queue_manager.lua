local mp          = require 'mp'
local utils       = require 'mp.utils'
local platform    = require 'src.platform'
local paths       = require 'src.paths'
local queue       = require 'src.queue'
local render      = require 'src.render'
local state       = require 'src.state'
local notify      = require 'src.notify'
local theme       = require 'src.theme'
local ui_input    = require 'src.ui_input'
local ui_confirm  = require 'src.ui_confirm'
local ui_log      = require 'src.ui_log'
local trash       = require 'src.trash'
local list_search = require 'src.list_search'
local lang        = require 'src.lang'
local ui          = require 'src.ui'
local view        = require 'src.view'
local queue_edit  = require 'src.queue_edit'
local ytdl        = require 'src.ytdl'

local M = {}

function M.show(on_close, select)
    local function shown(job)
        return paths.display_path(job.settings.output_file, job.settings.input_file)
    end

    local function rebuild_jobs()
        local new_jobs = {}
        for _, d in ipairs(queue.downloads) do
            table.insert(new_jobs, {title = d.settings.final_name, label = shown(d), progress = lang.t("queue_downloading", { progress = ytdl.progress_text(d) }), is_download = true, download = d})
        end
        if queue.is_rendering and queue.active then
            local active_title = queue.active.settings.final_name
            local active_label = shown(queue.active)
            if queue.render_paused then
                active_title = lang.t("queue_paused_job", { name = active_title })
                active_label = lang.t("queue_paused_job", { name = active_label })
            end
            local progress = render.progress_text(queue.active.runtime) or state.opts.on_text
            table.insert(new_jobs, {title = active_title, label = active_label, progress = progress, is_active = true, original_index = 0, job = queue.active})
        end
        for i, q_job in ipairs(queue.jobs) do
            table.insert(new_jobs, {title = q_job.settings.final_name, label = shown(q_job), is_active = false, original_index = i, job = q_job})
        end
        for _, rec in ipairs(queue.failed) do
            table.insert(new_jobs, {title = rec.settings.final_name, label = shown(rec), is_active = false, is_failed = true, rec = rec})
        end
        return new_jobs
    end

    local function listed(job)
        if job == queue.active then return true end
        for _, list in ipairs({ queue.jobs, queue.failed }) do
            for _, j in ipairs(list) do
                if j == job then return true end
            end
        end
        return false
    end

    local function job_of(row)
        if row.is_active then return queue.active end
        if row.is_failed then return row.rec end
        return queue.jobs[row.original_index]
    end

    local v             = view.new("queue", on_close)
    local cursor        = 1
    local refresh_timer = nil
    local jobs          = {}
    local search

    local function labels()
        local out = {}
        for i, job in ipairs(jobs) do out[i] = job.label end
        return out
    end

    local function visible()
        return ui.visible(#jobs, function(i) return search.keep(jobs[i].label) end)
    end

    local function draw()
        local vis = visible()
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local job    = jobs[vis[k]]
            local status = ""
            if job.is_active or job.is_download then status = string.format(" %s%s", theme.c("value_color"), theme.escape(job.progress)) end
            if job.is_failed then status = string.format(" %s%s", theme.c("error_color"), theme.escape(lang.t("queue_failed"))) end
            return theme.escape(job.label) .. status
        end)
        if #vis == 0 then body = #jobs == 0 and ui.dim(lang.t("queue_empty")) or search.empty() end
        local row   = #vis > 0 and jobs[cursor] or nil
        local hints = {}
        if row and not row.is_active and not row.is_failed and not row.is_download and #queue.jobs > 1 then hints[#hints + 1] = { "Shift+Up/Down", "move" } end
        hints[#hints + 1] = { "P", render.is_paused() and "resume" or "pause" }
        if row and not row.is_download then
            hints[#hints + 1] = { "Enter/e", "edit" }
            hints[#hints + 1] = { "p", "path" }
        end
        if row and row.is_failed then
            hints[#hints + 1] = { "r", "retry" }
            hints[#hints + 1] = { "l", "log" }
            hints[#hints + 1] = { "d", "dismiss" }
        elseif row then
            hints[#hints + 1] = { "d", "delete" }
        end
        hints[#hints + 1] = { "/", "search" }
        local tip = row and row.is_failed and ui.note(row.rec.error) or ""
        v:render(search.title(v:path(lang.t("menu_render_queue"))) .. "\\N" .. body .. tip .. "\\N" .. ui.tooltip(search.hints(hints)))
    end

    local function move(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    search = list_search.new({
        prefix = "qm",
        labels = labels,
        redraw = draw,
        move   = move,
        pick   = function(i)
            cursor = i
            draw()
        end
    })

    v:on_hide(function()
        if refresh_timer then refresh_timer:kill(); refresh_timer = nil end
        search.close()
    end)

    local function refresh()
        if not v.active then return end
        local new_jobs = rebuild_jobs()
        local changed = false

        if #new_jobs ~= #jobs then
            changed = true
        else
            for i = 1, #jobs do
                if jobs[i].label ~= new_jobs[i].label or jobs[i].progress ~= new_jobs[i].progress or jobs[i].is_active ~= new_jobs[i].is_active or jobs[i].rec ~= new_jobs[i].rec or jobs[i].job ~= new_jobs[i].job or jobs[i].download ~= new_jobs[i].download then
                    changed = true; break
                end
            end
        end

        if changed then
            jobs = new_jobs
            if cursor > #jobs then cursor = math.max(1, #jobs) end
            draw()
        end
    end

    local function downloading(row)
        if not row.is_download then return false end
        notify.show(lang.t("queue_wait_download", { name = row.title }), true)
        return true
    end

    local function change_path_selected()
        local sel = jobs[cursor]
        if not sel then return notify.show(lang.t("queue_empty"), true) end
        if downloading(sel) then return end

        local q_job = job_of(sel)
        if not q_job or not q_job.settings.output_file then return end

        local current_output = q_job.settings.output_file

        local function apply_change_path(input, new_output)
            local target_dir, fname = utils.split_path(new_output)
            platform.ensure_dir(target_dir)
            queue.set_output(q_job, new_output)
            notify.show(lang.t("value_set", { label = lang.t("menu_path"), value = fname }), true)

            paths.add_to_history(state.path_history, input)
            paths.save_history(state.path_history)
            queue.save()
        end

        local function ext_of(file)
            return (file:match("%.([^%./\\]+)$") or ""):lower()
        end

        local function resolve(input)
            local ext = ext_of(current_output)
            return paths.resolve_absolute_path_for(input, state.opts, q_job.settings.input_file, ext ~= "" and ext or nil, q_job.settings.input_title)
        end

        local function change_to(input, new_output)
            if queue.read_later(q_job, new_output) then
                local _, name = utils.split_path(new_output)
                return notify.show(lang.t("queue_source_needed", { name = name }), true, "warn")
            end
            if ext_of(new_output) == ext_of(current_output) then return apply_change_path(input, new_output) end
            if q_job == queue.active then return notify.show(lang.t("queue_active_container"), true, "warn") end
            local _, fname       = utils.split_path(new_output)
            local settings       = queue.copy_settings(q_job.settings)
            settings.output_file = new_output
            settings.final_name  = fname
            queue.build_job_async(settings, function(job, err)
                if not job then return notify.show(err, true, "error") end
                render.confirm_losses(job, function()
                    for i, j in ipairs(queue.jobs) do
                        if j == q_job then
                            queue.jobs[i] = job
                            q_job         = job
                        end
                    end
                    apply_change_path(input, new_output)
                end)
            end)
        end

        local function prompt_change_path()
            ui_input.show({
                title       = lang.t("menu_path"),
                text        = paths.display_path(current_output, q_job.settings.input_file, true),
                history     = state.path_history,
                allow_space = true,
                preview     = resolve,
                on_submit   = function(input)
                    local new_output = input ~= "" and resolve(input) or ""
                    if new_output == "" or new_output == current_output then return end

                    if not queue.is_path_in_use(new_output) then return change_to(input, new_output) end

                    local _, new_name = utils.split_path(new_output)
                    render.show_exists(q_job.settings.input_file, new_output, prompt_change_path, function()
                        change_to(input, new_output)
                    end)
                end
            })
        end

        prompt_change_path()
    end

    local function move_job(delta)
        if search.filtering() then return end
        local row = jobs[cursor]
        if not row or row.is_active or row.is_failed or row.is_download then return end
        local ok, source = queue.move(row.original_index, delta)
        if source then
            local _, name = utils.split_path(source)
            return notify.show(lang.t("queue_move_source", { name = name }), true, "warn")
        end
        if not ok then return end
        jobs   = rebuild_jobs()
        cursor = cursor + delta
        draw()
    end

    local function bind()
        local function move_up() move(-1) end
        local function move_down() move(1) end

        v:bind("UP", "qm-up", move_up, {repeatable = true})
        v:bind("DOWN", "qm-down", move_down, {repeatable = true})
        v:bind("j", "qm-j", move_down, {repeatable = true})
        v:bind("k", "qm-k", move_up, {repeatable = true})
        v:bind("shift+UP", "qm-move-up", function() move_job(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "qm-move-down", function() move_job(1) end, {repeatable = true})
        v:bind("K", "qm-K", function() move_job(-1) end, {repeatable = true})
        v:bind("J", "qm-J", function() move_job(1) end, {repeatable = true})

        v:bind("P", "qm-pause", function()
            render.toggle_pause()

            jobs = rebuild_jobs()
            draw()
        end)

        local function delete_selected()
            local job = jobs[cursor]
            if not job then return notify.show(lang.t("queue_empty"), true) end
            if job.is_download then
                return ui_confirm.show(lang.t("queue_cancel_download"), job.title, function() ytdl.cancel(job.download) end)
            end
            local q_job = job_of(job)
            if not q_job then return end
            local input = q_job.settings.input_file

            local function remove()
                if job.is_active then
                    render.cancel_render()
                elseif job.is_failed then
                    render.dismiss(q_job)
                else
                    table.remove(queue.jobs, job.original_index)
                    queue.total_jobs = queue.total_jobs > 0 and (queue.total_jobs - 1) or 0
                    notify.show(lang.t("queue_removed", { name = job.title }), true)
                    queue.save()
                    trash.settle(input)
                    queue.release(q_job.settings)
                end
            end

            local lines = {}
            if not job.is_failed and trash.pending(input) and trash.users(input) == 1 then lines[1] = lang.t("queue_trashes", { path = paths.display_path(input) }) end
            if not job.is_active and #lines == 0 then
                remove()
                jobs = rebuild_jobs()
                if cursor > #jobs then cursor = math.max(1, #jobs) end
                return draw()
            end

            local title = lang.t("queue_remove_confirm")
            if job.is_active then title = lang.t("queue_cancel_confirm") end
            if job.is_failed then title = lang.t("queue_dismiss_confirm") end
            ui_confirm.show(title, job.title, remove, nil, lines)
        end

        v:bind("d", "qm-d", delete_selected)

        v:bind("p", "qm-path", change_path_selected)

        local function edit_selected()
            local row = jobs[cursor]
            if not row then return notify.show(lang.t("queue_empty"), true) end
            if downloading(row) then return end
            local job = row.job or row.rec
            if not listed(job) then return refresh() end
            v:close(function() end)
            queue_edit.start(job, function() M.show(on_close, job) end)
        end

        v:bind("e", "qm-edit", edit_selected)
        v:bind("ENTER", "qm-enter", edit_selected)

        v:bind("r", "qm-retry", function()
            local row = jobs[cursor]
            if not (row and row.is_failed) then return end
            render.retry(row.rec, function()
                if not v.active then return end
                jobs = rebuild_jobs()
                draw()
            end)
        end)

        v:bind("l", "qm-log", function()
            local row = jobs[cursor]
            if not (row and row.is_failed) then return end
            ui_log.show(row.title, row.rec.log or {}, row.rec.log_file)
        end)

        v:bind("/", "qm-search", search.start)

        v:bind("ESC", "qm-esc", function()
            if search.filtering() then return search.clear() end
            v:close()
        end)
    end

    v:on_open(function()
        jobs = rebuild_jobs()
        for i, row in ipairs(jobs) do
            if select and job_of(row) == select then cursor = i end
        end
        select = nil
        if cursor > #jobs then cursor = math.max(1, #jobs) end
        refresh_timer = mp.add_periodic_timer(0.2, refresh)
        bind()
        draw()
    end)

    view.push(v)
end

return M
