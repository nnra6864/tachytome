local mp     = require 'mp'
local utils  = require 'mp.utils'
local daemon = require 'src.daemon'
local source = require 'src.source'

local M = {}

local dead_after = 15
local tick_every = 0.5
local claim_wait = 5

local counter  = 0
local timer    = nil
local claiming = {}
local finished = {}
local notified = {}
local started  = {}

local function random_id()
    counter = counter + 1
    math.randomseed(os.time() + counter * 7919 + math.floor((mp.get_time() or 0) * 1000))
    local out = {}
    for i = 1, 32 do out[i] = string.format("%x", math.random(0, 15)) end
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

local function uses_setts(args)
    for _, v in ipairs(args) do
        if type(v) == "string" and v:find("setts=", 1, true) then return true end
    end
    return false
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
    local input_file = source.file(settings.input_file)
    for i = 2, #args do
        if args[i - 1] == "-i" then args[i] = "{input}" end
    end
    args[runtime.output_arg_index] = "{output}"

    local input = { path = input_file }
    if is_url(input_file) then input = { url = input_file, headers = header_lines(headers) } end

    local kept = {}
    for k, v in pairs(settings) do kept[k] = v end
    kept.total_frames = runtime.total_frames

    local needs = { features = {} }
    needs.encoder = encoder_of(args)
    if uses_setts(args) then needs.features[1] = "setts" end

    return {
        id       = random_id(),
        owner    = utils.getpid(),
        args     = args,
        input    = input,
        temp     = runtime.temp_file,
        needs    = needs,
        settings = kept
    }
end

local function mine(entry)
    return entry.owner == utils.getpid()
end

local function owner_gone(entry)
    if entry.owner == nil then return true end
    local age = daemon.client_age(entry.owner)
    return age == nil or age > dead_after
end

local function unclaimed(entry)
    return type(entry.claimed) ~= "number"
end

function M.claimable(entry)
    return entry.state == "done" and unclaimed(entry) and (mine(entry) or owner_gone(entry))
end

function M.mine_claimed(entry)
    return entry.state == "done" and entry.claimed == utils.getpid()
end

function M.busy(list)
    for _, entry in ipairs(list or {}) do
        if mine(entry) and entry.state ~= "failed" then return true end
        if mine(entry) and entry.state == "failed" and not notified[entry.id] then return true end
        if M.claimable(entry) then return true end
    end
    return false
end

function M.pending()
    local data = daemon.read("queue.json")
    return data and data.jobs or {}
end

function M.runtime_of(entry)
    local s = entry.settings or {}
    return { temp_file = entry.temp, total_frames = tonumber(s.total_frames), duration = (tonumber(s.mark_out) or 0) - (tonumber(s.mark_in) or 0) }
end

function M.wall_time(id)
    local at = started[id]
    if not at then return 0 end
    return mp.get_time() - at
end

local function ack(id)
    daemon.send("ack", { id = id })
    claiming[id] = nil
end

local function note_start(entry)
    if mine(entry) and entry.state ~= "waiting" and not started[entry.id] then started[entry.id] = mp.get_time() end
end

local function active_of(entry)
    return mine(entry) and (entry.state == "rendering" or entry.state == "paused")
end

function M.active(list)
    local total, at, found = 0, 0, nil
    for _, entry in ipairs(list or {}) do
        if mine(entry) and entry.state ~= "failed" then
            total = total + 1
            if not found and active_of(entry) then found, at = entry, total end
        end
    end
    return found, at, total
end

function M.tick(hooks)
    local list = M.pending()
    for _, entry in ipairs(list) do
        note_start(entry)
        if M.claimable(entry) then
            local at = claiming[entry.id]
            if not at or mp.get_time() - at >= claim_wait then
                claiming[entry.id] = mp.get_time()
                daemon.send("claim", { id = entry.id })
            end
        elseif M.mine_claimed(entry) and not finished[entry.id] then
            finished[entry.id] = true
            hooks.finish(entry, function() ack(entry.id) end)
        elseif mine(entry) and entry.state == "failed" and not notified[entry.id] then
            notified[entry.id] = true
            hooks.failed(entry, daemon.read("jobs/" .. entry.id .. ".json") or {})
        end
    end
    if hooks.progress then hooks.progress(M.active(list)) end
    if hooks.watched then hooks.watched() end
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
    daemon.send("submit", entry)
    M.watch(hooks)
    return entry
end

return M
