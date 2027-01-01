local mp      = require 'mp'
local utils   = require 'mp.utils'
local cuts    = require 'src.cuts'
local daemon  = require 'src.daemon'
local devices = require 'src.devices'
local paths   = require 'src.paths'
local source  = require 'src.source'

local M = {}

local dead_after = 15
local tick_every = 0.5
local claim_wait = 5
local lost_after = 5

local counter  = 0
local timer    = nil
local claiming = {}
local finished = {}
local notified = {}
local started  = {}
local ended    = {}
local leaving  = {}
local acked    = {}
local retried  = {}
local starting = {}
local sent     = {}
local warned   = false

local function random_id()
    counter = counter + 1
    math.randomseed(os.time() + counter * 7919 + math.floor((mp.get_time() or 0) * 1000))
    local out = { string.format("%08x", daemon.client) }
    for i = 2, 25 do out[i] = string.format("%x", math.random(0, 15)) end
    return table.concat(out)
end

local function header_lines(text)
    local lines = {}
    for line in (text or ""):gmatch("[^\r\n]+") do lines[#lines + 1] = line end
    return lines
end

local function is_url(path)
    return path:lower():match("^https?://") ~= nil
end

local function encoder_of(args)
    for i = 2, #args do
        if args[i - 1] == "-c:v" then return args[i] ~= "copy" and args[i] or nil end
    end
end

local function uses(args, filter)
    for _, v in ipairs(args) do
        if type(v) == "string" and v:find(filter, 1, true) then return true end
    end
    return false
end

local function daemon_knows_drop()
    for _, entry in ipairs((daemon.read("devices.json") or {}).devices or {}) do
        if entry.name == devices.here and entry.ffmpeg then
            for _, feature in ipairs(entry.features or {}) do
                if feature == "drop" then return true end
            end
            return false
        end
    end
    return true
end

function M.needs(args)
    local needs = { encoder = encoder_of(args), features = {} }
    if uses(args, "setts=") then needs.features[1] = "setts" end
    if uses(args, "noise=amount=0:drop=") and daemon_knows_drop() then needs.features[#needs.features + 1] = "drop" end
    return needs
end

function M.finish(settings, duration)
    local sources = {}
    for i, clip in ipairs(settings.joined or {}) do
        sources[i] = { path = paths.absolute(clip.path), size = clip.size, mtime = clip.mtime, duration = clip.duration }
    end
    if not settings.joined then
        local path = settings.download or settings.input_file
        sources[1] = { path = paths.absolute(path), size = math.floor(tonumber(settings.input_size) or 0), duration = settings.input_duration }
    end
    return {
        output        = paths.absolute(settings.output_file),
        trash         = settings.trash_path,
        trash_sources = settings.trash_source and true or false,
        sources       = sources,
        duration      = duration
    }
end

function M.daemon_job(job)
    local runtime  = job.runtime
    local settings = job.settings
    local args     = {}
    local headers  = nil
    for i, v in ipairs(runtime.args) do args[i] = v end
    for i = 2, #args do
        if args[i - 1] == "-headers" then
            headers = args[i]
            args[i] = "{headers}"
        end
    end
    local input_file = paths.absolute(source.file(settings.input_file))
    for i = 2, #args do
        if args[i - 1] == "-i" and args[i]:sub(1, 5) ~= "data:" then args[i] = "{input}" end
    end
    args[runtime.output_arg_index] = "{output}"

    local input = { path = input_file }
    if is_url(input_file) then input = { url = input_file, headers = header_lines(headers) } end

    local kept = {}
    for k, v in pairs(settings) do kept[k] = v end
    kept.total_frames = runtime.total_frames
    kept.length       = settings.cut_outs and runtime.duration or nil
    kept.extract      = input.path and cuts.report(settings.input_file, runtime.losses, tonumber(settings.input_duration)) or nil

    return {
        id       = random_id(),
        owner    = daemon.client,
        args     = args,
        input    = input,
        temp     = runtime.temp_file,
        needs    = M.needs(args),
        device   = settings.device,
        reads    = input.path and paths.key(input.path),
        writes   = settings.output_file and paths.key(settings.output_file),
        can_cut  = kept.extract and true or nil,
        finish   = settings.output_file and M.finish(settings, runtime.duration),
        settings = kept
    }
end

local function mine(entry)
    return entry.owner == daemon.client
end

local function owner_gone(entry)
    if entry.owner == nil then return true end
    local age = daemon.client_age(entry.owner)
    return age == nil or age > dead_after
end

local function unclaimed(entry)
    return type(entry.claimed) ~= "number"
end

local function takes(entry)
    return mine(entry) or owner_gone(entry)
end

function M.underway(entry)
    return entry.state ~= "waiting" and entry.state ~= "done" and entry.state ~= "failed"
end

function M.claimable(entry)
    return entry.state == "done" and not entry.finish and unclaimed(entry) and takes(entry)
end

function M.mine_claimed(entry)
    return entry.state == "done" and entry.claimed == daemon.client
end

function M.busy(list)
    if next(leaving) or next(retried) then return true end
    for _, entry in ipairs(list or {}) do
        if mine(entry) and entry.state ~= "failed" then return true end
        if mine(entry) and entry.state == "failed" and not notified[entry.id] then return true end
        if M.claimable(entry) or cuts.needed(entry, takes) then return true end
        if M.underway(entry) and daemon.running() then return true end
    end
    return false
end

local function with_sent(list)
    if #sent == 0 then return list end
    local listed, out, left = {}, {}, {}
    for i, entry in ipairs(list) do
        listed[entry.id] = true
        out[i]           = entry
    end
    for _, sub in ipairs(sent) do
        if not listed[sub.entry.id] then
            left[#left + 1] = sub
            out[#out + 1]   = sub.entry
        end
    end
    sent = left
    return out
end

function M.pending()
    local data, problem = daemon.read("queue.json")
    local known         = data ~= nil and type(data.jobs) == "table"
    local unsure        = not known and (data ~= nil or problem ~= nil and problem ~= "missing")
    if unsure and not warned then mp.msg.warn("Can't read the render daemon's queue, keeping every file it may need") end
    warned = unsure
    return with_sent(known and data.jobs or {}), known, unsure
end

local function all()
    local requests, unread = daemon.requests()
    local list, _, unsure  = M.pending()
    local out, listed      = {}, {}
    for _, entry in ipairs(list) do
        if not entry.finished then out[#out + 1] = entry end
        if entry.id then listed[entry.id] = true end
    end
    for _, request in ipairs(requests) do
        if request.type == "submit" and request.id and not listed[request.id] then
            out[#out + 1] = { id = request.id, owner = request.owner, state = "waiting", settings = request.settings }
        end
    end
    for job in pairs(starting) do out[#out + 1] = { state = "starting", settings = job.settings } end
    return out, unsure or unread
end

function M.unfinished()
    for _, entry in ipairs((all())) do
        if entry.state ~= "failed" then return true end
    end
    return false
end

function M.start(job)
    starting[job] = true
    daemon.touch()
end

function M.starting()
    local out = {}
    for job in pairs(starting) do out[#out + 1] = job.settings end
    return out
end

function M.stop(job)
    starting[job] = nil
end

function M.users(path)
    local count        = 0
    local list, unsure = all()
    for _, entry in ipairs(list) do
        if entry.state ~= "done" and paths.reads(entry.settings or {}, path) then count = count + 1 end
    end
    return count, unsure
end

function M.shares_file(settings)
    local list, unsure = all()
    if unsure and utils.file_info(settings.output_file) then return true end
    for _, entry in ipairs(list) do
        if entry.state ~= "failed" and paths.share_file(entry.settings or {}, settings) then return true end
    end
    return false
end

function M.in_use(path)
    local count, unsure = M.users(path)
    return unsure or count > 0
end

function M.download_of(path)
    for _, entry in ipairs((all())) do
        local settings = entry.settings or {}
        if settings.download and paths.same_path(settings.input_file, path) then return settings end
    end
end

function M.overwriter(path, own)
    local passed = false
    for _, entry in ipairs((all())) do
        if own and entry.id == own then
            passed = true
        elseif entry.state ~= "failed" and not acked[entry.id] and not (passed and (entry.state == "waiting" or entry.state == "starting")) then
            if paths.same_path((entry.settings or {}).output_file, path) then return entry end
        end
    end
end

function M.read_later(path, own, running)
    local later        = own == nil or running
    local list, unsure = all()
    if unsure and utils.file_info(path) then return true end
    for _, entry in ipairs(list) do
        if own and entry.id == own then
            later = true
        elseif later and entry.state ~= "done" and entry.state ~= "failed" then
            if paths.same_path((entry.settings or {}).input_file, path) then return true end
        end
    end
    return false
end

function M.cancel(id, on_gone)
    leaving[id] = on_gone
    daemon.send("cancel", { id = id })
end

function M.retry(id)
    retried[id] = daemon.send("retry", { id = id }) or nil
end

local function check_retried()
    for id, request in pairs(retried) do
        if not utils.file_info(request) then retried[id], notified[id] = nil, nil end
    end
end

local function check_sent(hooks, unsure)
    local left, lost = {}, {}
    for _, sub in ipairs(sent) do
        local unread = utils.file_info(sub.request) ~= nil
        if unread and daemon.running() or unsure and not unread then
            sub.since = nil
        else
            sub.since = sub.since or mp.get_time()
        end
        local late = sub.since and mp.get_time() - sub.since >= lost_after
        table.insert(late and lost or left, sub)
    end
    sent = left
    for _, sub in ipairs(lost) do
        local unread = os.remove(sub.request) ~= nil
        if not leaving[sub.entry.id] then hooks.lost(sub.job, unread) end
    end
end

local function check_leaving(list)
    local here = {}
    for _, entry in ipairs(list) do here[entry.id] = true end
    for id, on_gone in pairs(leaving) do
        if not here[id] then
            leaving[id] = nil
            on_gone()
        end
    end
end

function M.runtime_of(entry)
    local s = entry.settings or {}
    return { temp_file = entry.temp, shared = true, total_frames = tonumber(s.total_frames), duration = tonumber(s.length) or (tonumber(s.mark_out) or 0) - (tonumber(s.mark_in) or 0) }
end

function M.wall_time(id)
    local at = started[id]
    if not at then return 0 end
    return (ended[id] or mp.get_time()) - at
end

local function ack(id)
    daemon.send("ack", { id = id })
    claiming[id] = nil
    acked[id]    = mp.get_time()
end

local function note_times(entry)
    if not mine(entry) then return end
    local id = entry.id
    if entry.state == "rendering" or entry.state == "paused" then
        started[id] = started[id] or mp.get_time()
        ended[id]   = nil
    elseif entry.state == "downloading" or entry.state == "done" then
        ended[id] = ended[id] or mp.get_time()
    else
        started[id], ended[id] = nil, nil
    end
end

function M.active(list)
    local total, found = 0, {}
    local running      = daemon.running()
    for _, entry in ipairs(list or {}) do
        if (running or mine(entry)) and entry.state ~= "failed" and not entry.finished then
            total = total + 1
            if M.underway(entry) then found[#found + 1] = { entry = entry, at = total } end
        end
    end
    return found, total
end

function M.pausing(id)
    local data   = daemon.read("queue.json") or {}
    local now    = { rendering = {}, paused = {}, waiting = false, queue = data.paused == true }
    local wished = {}
    for _, request in ipairs((daemon.requests())) do
        if request.type == "pause" and request.id then wished[request.id] = "paused" end
        if request.type == "resume" and request.id then wished[request.id] = "rendering" end
        if request.type == "queue_pause" then now.queue = true end
        if request.type == "queue_resume" then now.queue = false end
    end
    for _, entry in ipairs((M.pending())) do
        if entry.state == "waiting" then
            now.waiting = true
        elseif (entry.state == "rendering" or entry.state == "paused") and (not id or entry.id == id) then
            table.insert(now[wished[entry.id] or entry.state], entry)
        end
    end
    return now
end

function M.device_of(entry)
    local name = entry.running_on
    if type(name) ~= "string" or name == devices.here then return nil end
    return name
end

function M.waits_for(list, name)
    for _, entry in ipairs(list or {}) do
        local free = entry.state == "waiting" and (entry.device or name) == name
        if mine(entry) and (free or entry.running_on == name) then return true, entry.device == name end
    end
    return false
end

function M.tick(hooks)
    local list, known, unsure = M.pending()
    if known then check_leaving(list) end
    for _, entry in ipairs(list) do
        note_times(entry)
        if entry.state ~= "failed" then notified[entry.id] = nil end
        if M.claimable(entry) then
            local at = claiming[entry.id]
            if not at or mp.get_time() - at >= claim_wait then
                claiming[entry.id] = mp.get_time()
                daemon.send("claim", { id = entry.id })
            end
        elseif M.mine_claimed(entry) and not finished[entry.id] then
            finished[entry.id] = true
            hooks.finish(entry, function() ack(entry.id) end)
        elseif entry.finished and mine(entry) then
            local at = acked[entry.id]
            if not at then hooks.finished(entry) end
            if not at or mp.get_time() - at >= claim_wait then ack(entry.id) end
        elseif M.mine_claimed(entry) and acked[entry.id] and mp.get_time() - acked[entry.id] >= claim_wait then
            ack(entry.id)
        elseif mine(entry) and entry.state == "failed" and not notified[entry.id] then
            notified[entry.id] = true
            hooks.failed(entry, daemon.read("jobs/" .. entry.id .. ".json") or {})
        end
    end
    check_sent(hooks, unsure)
    check_retried()
    cuts.tick(list, takes)
    if hooks.progress then hooks.progress(M.active(list)) end
    if hooks.watched then hooks.watched(list) end
    return M.busy(list)
end

function M.watch(hooks)
    if timer then return end
    timer = mp.add_periodic_timer(tick_every, function()
        if M.tick(hooks) then return end
        timer:kill()
        timer = nil
    end)
end

function M.submit(job, hooks)
    local entry = M.daemon_job(job)
    daemon.attach()
    local request = daemon.send("submit", entry)
    M.stop(job)
    if not request then return nil end
    entry.state     = "waiting"
    sent[#sent + 1] = { entry = entry, job = job, request = request }
    M.watch(hooks)
    return entry
end

return M
