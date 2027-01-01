local mp          = require 'mp'
local utils       = require 'mp.utils'
local platform    = require 'src.platform'
local paths       = require 'src.paths'
local probe       = require 'src.probe'
local file_lines  = require 'src.file_lines'
local process     = require 'src.process'
local builder     = require 'src.ffmpeg'
local state       = require 'src.state'
local daemon_jobs = require 'src.daemon_jobs'
local join        = require 'src.join'

local M = {}

local own_pid    = utils.getpid()
local state_dir  = platform.get_state_dir()
local queue_path = utils.join_path(state_dir, "queue-" .. tostring(own_pid) .. ".json")

local temp_seq  = 0
local temp_seed = string.format("%d-%d-%d-%d", os.time(), math.floor(mp.get_time() * 1000), own_pid, process.instance)

M.temp_prefix     = ".tachytome_tmp_"
M.jobs            = {}
M.downloads       = {}
M.active          = nil
M.failed          = {}
M.editing         = nil
M.is_rendering    = false
M.render_paused   = false
M.queue_paused    = false
M.total_jobs      = 0
M.current_job_num = 0
M.has_saved       = false
M.own_pid         = own_pid
M.path            = queue_path

M.setting_keys = {
    "input_file", "input_title", "input_headers", "output_file", "final_name", "mark_in", "mark_out", "input_duration", "input_size",
    "video_encoder", "quality", "preset", "fps_override", "keyframe_interval", "effects", "resolution",
    "lossless_cut", "accurate_cut", "audio_encoder", "audio_bitrate", "tracks", "trash_source", "trash_path",
    "space_replacement", "show_stats_screen", "show_stats_terminal", "stats_osd_time", "download", "device", "joined", "cut_outs"
}

M.light_keys = {
    output_file         = true,
    final_name          = true,
    trash_source        = true,
    trash_path          = true,
    space_replacement   = true,
    show_stats_screen   = true,
    show_stats_terminal = true,
    stats_osd_time      = true,
    input_size          = true,
    input_duration      = true,
    input_title         = true
}

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function ext_of(file)
    return (file:match("%.([^%./\\]+)$") or ""):lower()
end

function M.destructive(old, new)
    if ext_of(old.output_file) ~= ext_of(new.output_file) then return true end
    for _, key in ipairs(M.setting_keys) do
        if not M.light_keys[key] and not same(old[key], new[key]) then return true end
    end
    return false
end

local function next_temp_id()
    temp_seq = temp_seq + 1
    return temp_seed .. "-" .. tostring(temp_seq)
end

function M.temp_path_for(output_file, temp_id)
    local dir, _ = utils.split_path(output_file)
    local ext    = output_file:match("(%.[a-zA-Z0-9]+)$") or ".mkv"
    return utils.join_path(dir, M.temp_prefix .. temp_id .. ext)
end

function M.temp_base_name(path)
    local _, base = utils.split_path(path)
    return base
end

local function remove_file(path)
    if not path or not utils.file_info(path) then return end
    local ok, err = os.remove(path)
    if not ok then mp.msg.warn("Could not delete temp render file: " .. tostring(err)) end
end

function M.delete_temp_file(path)
    local _, name = utils.split_path(path or "")
    if name:sub(1, #M.temp_prefix) == M.temp_prefix then remove_file(path) end
end

function M.scan_files()
    local files = {}
    local entries = utils.readdir(state_dir)
    if entries then
        for _, name in ipairs(entries) do
            if name:match("^queue%-%d+%.json$") then
                table.insert(files, utils.join_path(state_dir, name))
            end
        end
    end
    table.sort(files)
    return files
end

function M.read_file(path)
    return file_lines.load_json(path)
end

function M.copy_settings(settings)
    local out = {}
    for _, key in ipairs(M.setting_keys) do out[key] = settings[key] end
    return out
end

function M.item_from_job(job, status)
    return {
        status   = status,
        settings = job.settings,
        runtime  = { temp_file = job.runtime.temp_file, pid_file = job.runtime.pid_file }
    }
end

function M.read_item(it)
    if type(it) ~= "table" then return nil end
    if type(it.settings) == "table" then
        join.adopt(it.settings)
        return { status = it.status, settings = it.settings, runtime = type(it.runtime) == "table" and it.runtime or {} }
    end
    return { status = it.status, settings = M.copy_settings(it), runtime = { temp_file = it.temp_file, pid_file = it.pid_file } }
end

function M.saved_elsewhere(path)
    local unsure = false
    for _, file in ipairs(M.scan_files()) do
        if file ~= queue_path or not M.has_saved then
            local parsed, problem = M.read_file(file)
            if problem and problem ~= "missing" then unsure = true end
            for _, raw in ipairs(parsed and type(parsed.items) == "table" and parsed.items or {}) do
                local it = M.read_item(raw)
                if it and paths.reads(it.settings, path) then return true end
            end
        end
    end
    return unsure
end

function M.save()
    M.has_saved = true
    local items = {}
    if M.is_rendering and M.active then
        table.insert(items, M.item_from_job(M.active, M.render_paused and "paused" or "active"))
    end
    for _, q_job in ipairs(M.jobs) do
        table.insert(items, M.item_from_job(q_job, "queued"))
    end
    for _, rec in ipairs(M.failed) do
        if rec.settings.download then table.insert(items, { status = "failed", settings = rec.settings, runtime = {} }) end
    end

    return file_lines.write_json(queue_path, { owner_pid = utils.getpid(), items = items })
end

function M.drop_file(path)
    if path == queue_path then return M.save() end
    return os.remove(path)
end

local function spare_path()
    local name = "0"
    while utils.file_info(utils.join_path(state_dir, "queue-" .. name .. ".json")) do name = name .. "0" end
    return utils.join_path(state_dir, "queue-" .. name .. ".json")
end

function M.close_file(file, kept)
    local own = file.path == queue_path
    if #kept == 0 then return M.drop_file(file.path) end
    local data = { owner_pid = not own and file.owner_pid or nil, items = kept }
    if file_lines.write_json(own and spare_path() or file.path, data) and own then M.save() end
end

function M.move(index, delta)
    local target = index + delta
    local job    = M.jobs[index]
    local other  = M.jobs[target]
    if not job or not other then return false end
    local first  = delta > 0 and job or other
    local second = delta > 0 and other or job
    if paths.same_path(second.settings.output_file, first.settings.input_file) then return false, first.settings.input_file end
    M.jobs[index], M.jobs[target] = other, job
    M.save()
    return true
end

function M.build_job(settings)
    settings               = M.copy_settings(settings)
    join.adopt(settings)
    settings.video_encoder = settings.video_encoder or state.opts.video_encoder

    local creation_time         = probe.get_creation_time(paths.origin(settings.input_file))
    local args, out_fps, losses = builder.build_args(settings, settings.input_file, settings.output_file, creation_time)
    if not args then return nil, out_fps end

    local in_info       = utils.file_info(settings.input_file)
    local temp_id       = next_temp_id()
    local duration      = losses and losses.duration or (tonumber(settings.mark_out) or 0) - (tonumber(settings.mark_in) or 0)
    settings.input_size = (in_info and in_info.size) or settings.input_size or 0
    settings.final_name = settings.final_name or select(2, utils.split_path(settings.output_file))

    return {
        settings = settings,
        runtime  = {
            args             = args,
            output_arg_index = #args,
            temp_id          = temp_id,
            temp_file        = M.temp_path_for(settings.output_file, temp_id),
            duration         = duration,
            total_frames     = losses and losses.frames or (out_fps and out_fps > 0 and duration > 0) and math.ceil(duration * out_fps) or nil,
            losses           = losses or { losses = {}, supported = {} }
        }
    }
end

function M.build_job_async(settings, on_done)
    probe.async(function() return M.build_job(settings) end, on_done)
end

function M.set_output(job, output_file)
    local _, name            = utils.split_path(output_file)
    job.settings.output_file = output_file
    job.settings.final_name  = name
    local rt                 = job.runtime
    if rt and rt.args and job ~= M.active then
        rt.args[rt.output_arg_index] = output_file
        rt.temp_file                 = M.temp_path_for(output_file, rt.temp_id)
    end
end

local function daemon_id(job)
    local shared = job and job.daemon
    return shared and shared.state ~= "failed" and shared.id or nil
end

function M.overwriter(path, own)
    local id     = daemon_id(own)
    local passed = own ~= nil and own == M.active
    if M.is_rendering and M.active and not passed and paths.same_path(M.active.settings.output_file, path) then return M.active end
    for _, q_job in ipairs(M.jobs) do
        if q_job == own then passed = true end
        if not passed and paths.same_path(q_job.settings.output_file, path) then return q_job end
    end
    for _, d in ipairs(M.downloads) do
        if not passed and not id and paths.same_path(d.settings.output_file, path) then return d end
    end
    return daemon_jobs.overwriter(path, id)
end

local function own_download(path)
    local lists = { M.active and { M.active } or {}, M.jobs, M.failed }
    for _, list in ipairs(lists) do
        for _, j in ipairs(list) do
            if j.settings.download and paths.same_path(j.settings.input_file, path) then return j.settings end
        end
    end
end

function M.download_of(path)
    return own_download(path) or daemon_jobs.download_of(path)
end

local function own_reader(path)
    for _, list in ipairs({ M.active and { M.active } or {}, M.jobs, M.failed }) do
        for _, job in ipairs(list) do
            if paths.reads(job.settings, path) then return true end
        end
    end
    return false
end

function M.release_join(path, quitting)
    local folder, name = utils.split_path(path)
    local pid          = tonumber(name:match("^(%d+)%-"))
    if not pid or not paths.same_path(folder, join.dir()) then return false end
    if not quitting and paths.same_path(mp.get_property("path"), path) then return false end
    if pid ~= own_pid and process.mpv_alive(pid) then return false end
    if own_reader(path) or M.saved_elsewhere(path) or daemon_jobs.in_use(path) then return false end
    remove_file(path)
    return true
end

function M.release(settings)
    local input = settings.input_file
    if settings.joined then return M.release_join(input) end
    if not settings.download or own_download(input) or M.saved_elsewhere(input) or daemon_jobs.in_use(input) then return end
    remove_file(input)
end

function M.read_later(job, path)
    local id    = daemon_id(job)
    local after = job == M.active or id ~= nil
    if id and M.active and paths.same_path(M.active.settings.input_file, path) then return true end
    for _, j in ipairs(M.jobs) do
        if after and paths.same_path(j.settings.input_file, path) then return true end
        if j == job then after = true end
    end
    return after and daemon_jobs.read_later(path, id, id and daemon_jobs.underway(job.daemon))
end

function M.shares_file(settings, before)
    if not before and M.active and paths.share_file(M.active.settings, settings) then return true end
    for i, job in ipairs(M.jobs) do
        if i == before then return false end
        if paths.share_file(job.settings, settings) then return true end
    end
    return false
end

function M.is_path_in_use(file_path)
    if utils.file_info(file_path) then return true end
    return M.overwriter(file_path) ~= nil
end

return M
