local mp         = require 'mp'
local utils      = require 'mp.utils'
local daemon     = require 'src.daemon'
local devices    = require 'src.devices'
local encoders   = require 'src.encoders'
local file_lines = require 'src.file_lines'
local platform   = require 'src.platform'
local state      = require 'src.state'

local M = {}

M.path = utils.join_path(platform.get_state_dir(), "device_list.json")

local pair_wait   = 30
local rename_wait = 3

local request_ends = { declined = true, expired = true, lost = true }

local op        = nil
local cancelled = nil
local hosting   = nil
local dropped   = nil
local warned    = {}
local paused    = {}

local function fields(list)
    return { list = list, grace = math.floor(state.opts.device_grace), unreachable = state.opts.device_unreachable }
end

daemon.devices = function()
    return fields(M.list()), table.concat({ file_lines.read_text(M.path) or "", state.opts.device_grace, state.opts.device_unreachable }, "\n")
end

function M.list()
    local data = file_lines.read_json(M.path)
    return devices.clean(type(data) == "table" and data.list)
end

function M.commit(list, force)
    local ok = file_lines.write_json(M.path, { version = 1, list = list })
    daemon.sync(force)
    return ok
end

function M.entries()
    local data = daemon.running() and daemon.read("devices.json") or {}
    local out  = {}
    for _, entry in ipairs(data.devices or {}) do out[entry.name] = entry end
    return out
end

local names = nil

function M.encoder_names(entry)
    if not names then
        names = {}
        for _, enc in ipairs(encoders.list) do names[enc.args("0", enc.preset)[2]] = enc.name end
    end
    local has = {}
    for _, codec in ipairs(entry.encoders or {}) do
        if names[codec] then has[names[codec]] = true end
    end
    local out = {}
    for _, enc in ipairs(encoders.list) do
        if has[enc.name] then out[#out + 1] = enc.name end
    end
    return out
end

local function known()
    local out = {}
    for name, entry in pairs(M.entries()) do out[name] = entry.paired or nil end
    return out
end

local function pairing()
    return daemon.read("pairing.json") or {}
end

local function mark(last)
    if not last then return "" end
    return table.concat({ tostring(last.at), tostring(last.name), tostring(last.address), tostring(last.ok), tostring(last.error) }, "\n")
end

function M.last_mark()
    return mark(pairing().last)
end

function M.host_result(before)
    local last = pairing().last
    if last and last.address == nil and mark(last) ~= before then return last end
end

local function result_of(pair, data)
    local last = data.last
    if last and last.address ~= nil and mark(last) ~= pair.before then return last end
end

local function restart()
    op.before = mark(pairing().last)
    op.since  = mp.get_time()
    op.asking = false
end

local function next_address()
    restart()
    op.i = op.i + 1
    if cancelled then
        op.held = true
        return
    end
    daemon.send(op.code and "pair" or "ask", { address = op.addresses[op.i], code = op.code })
end

function M.pending()
    return op and op.kind, op and op.name
end

function M.pair(row, code)
    op = { kind = "pair", name = row.name, code = code, addresses = row.addresses, i = 0, known = known() }
    next_address()
end

function M.ask(row)
    M.pair(row, nil)
end

function M.request()
    return daemon.running() and pairing().request or nil
end

function M.asking()
    return op ~= nil and op.kind == "pair" and not op.code and not op.asking
end

function M.answer(request, yes)
    daemon.send("ask_answer", { id = request.id, yes = yes })
    if not request.incoming and M.asking() then op.refused = not yes end
end

local function tick_cancelled()
    local data    = pairing()
    local last    = result_of(cancelled, data)
    local request = data.request
    if last then
        if last.ok and not cancelled.known[last.name] then daemon.send("unpair", { name = last.name }) end
        if last.error == "name_taken" and data.taken then
            daemon.send("pair_drop")
            dropped = mark(last)
        end
        cancelled = nil
    elseif request and not request.incoming and not cancelled.code then
        if cancelled.answered ~= request.id then daemon.send("ask_answer", { id = request.id, yes = false }) end
        cancelled.answered = request.id
        cancelled.since    = mp.get_time()
    elseif mp.get_time() - cancelled.since > pair_wait then
        cancelled = nil
    end
    if cancelled or not op or not op.held then return end
    op.held = false
    op.i    = op.i - 1
    next_address()
end

function M.cancel(name)
    if not op or op.kind ~= "pair" or op.name ~= name then return end
    local pair = op
    op         = nil
    if pair.held then return end
    if pair.asking then
        daemon.send(pair.key and "unpair" or "pair_drop", pair.key and { name = pair.key } or nil)
        dropped = M.last_mark()
        return
    end
    pair.known[name] = nil
    pair.since       = mp.get_time()
    cancelled        = pair
    tick_cancelled()
end

function M.waits()
    return op ~= nil or cancelled ~= nil
end

function M.keep(to, replaced)
    restart()
    op.replaced = replaced
    daemon.send("pair_keep", { to = to })
end

function M.drop()
    daemon.send("pair_drop")
    dropped = M.last_mark()
    op = nil
end

local function adopted(plan)
    if plan.rename then
        daemon.send("devices", fields(devices.without(plan.list, plan.name)))
        daemon.send("rename", { name = op.key, to = plan.name })
    end
    M.commit(plan.list, true)
    op = nil
    return { kind = "paired", name = plan.name }
end

local function settle(key)
    op.key     = key
    local plan = devices.adopt(M.list(), { name = op.name, key = key, address = op.addresses[op.i], known = op.known, replaced = op.replaced })
    if not plan.replace then return adopted(plan) end
    op.asking = true
    return { kind = "replace", name = plan.name }
end

function M.replace(yes)
    if not yes then
        daemon.send("unpair", { name = op.key })
        op = nil
        return nil
    end
    daemon.send("unpair", { name = op.name })
    return adopted({ list = M.list(), name = op.name, rename = true })
end

local function fail(error)
    local address = op.addresses[op.i]
    local name    = op.name or address
    local refused = op.refused
    op            = nil
    if refused then return nil end
    return { kind = "failed", name = name, error = error, port = error == "unreachable" and devices.own_port(address) or nil }
end

local function tick_pair()
    if op.asking or op.held then return nil end
    local data = pairing()
    local last = result_of(op, data)
    if not last then
        if data.request and not op.code then op.since = mp.get_time() end
        if mp.get_time() - op.since > pair_wait then return fail("unreachable") end
        return nil
    end
    if last.ok then return settle(last.name) end
    if last.error == "unreachable" and op.i < #op.addresses and not data.taken then return next_address() end
    if last.error ~= "name_taken" or not data.taken then return fail(last.error) end
    local row = op.name and devices.find(M.list(), op.name)
    if row and not op.known[row.name] and not op.tried and not devices.has_default_name(row) then
        op.tried = true
        return M.keep(row.name)
    end
    op.asking = true
    return { kind = "taken", name = data.taken.name }
end

function M.rename(name, to)
    op = { kind = "rename", name = name, since = mp.get_time() }
    daemon.send("rename", { name = name, to = to })
end

local function tick_rename()
    local entries = M.entries()
    local list    = M.list()
    local row     = devices.find(list, op.name)
    local from    = op.name
    if row and next(entries) and not entries[from] then
        for name in pairs(entries) do
            if not devices.find(list, name) then
                row.name = name
                op       = nil
                M.commit(list, true)
                return { kind = "renamed", from = from, to = name }
            end
        end
    end
    if row and mp.get_time() - op.since <= rename_wait then return nil end
    op = nil
    return { kind = "rename_failed", name = from }
end

function M.remote()
    return (daemon.read("remote.json") or {}).on == true
end

function M.set_remote(on)
    daemon.send("remote", { on = on })
end

function M.show_code()
    hosting = { before = mark(pairing().last), since = mp.get_time() }
    daemon.send("pair_code")
end

function M.code()
    if not daemon.running() then return nil end
    local data = pairing()
    local left = data.code and (data["until"] or 0) - os.time() or 0
    if left > 0 then return data.code, left end
end

local function tick_host()
    local last = M.host_result(hosting.before)
    if last and request_ends[last.error] then
        hosting.before = mark(last)
    elseif last then
        hosting = nil
        if last.ok then return { kind = "host", name = last.name } end
        if last.error == "off" then return nil end
        return { kind = "host_failed", error = last.error }
    end
    if not M.code() and mp.get_time() - hosting.since > rename_wait then hosting = nil end
end

function M.tick()
    local event = nil
    if cancelled then tick_cancelled() end
    if op and op.kind == "pair" then
        event = tick_pair()
    elseif op then
        event = tick_rename()
    end
    if not event and hosting then event = tick_host() end
    return event
end

function M.resume()
    if op and op.asking then
        op.asking = false
        if op.key then return settle(op.key) end
        local taken = pairing().taken
        if taken then
            op.asking = true
            return { kind = "taken", name = taken.name }
        end
        op = nil
    end
    local taken = not M.waits() and daemon.running() and pairing().taken
    if not taken or M.last_mark() == dropped then return nil end
    op = { kind = "pair", addresses = { taken.address }, i = 1, known = known(), asking = true }
    for _, row in ipairs(M.list()) do
        for _, address in ipairs(row.addresses) do
            if address == taken.address then op.name = row.name end
        end
    end
    return { kind = "taken", name = taken.name }
end

function M.unreachable(waits_for)
    local out, ready = {}, false
    local entries    = M.entries()
    for name, entry in pairs(entries) do
        ready = ready or entry.state == "idle" or entry.state == "busy"
        if not entry.warning then warned[name] = nil end
    end
    for name, entry in pairs(entries) do
        if entry.warning and not warned[name] then
            local waits, pinned = waits_for(name)
            if waits then
                warned[name]  = true
                out[#out + 1] = { name = name, has_next = ready and not pinned, version = entry.warning ~= "unreachable" and entry.warning or nil }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function M.paused(waits_for)
    local out, ready = {}, false
    local entries    = M.entries()
    for name, entry in pairs(entries) do
        ready = ready or entry.state == "idle" or entry.state == "busy"
        if entry.state ~= "paused" then paused[name] = nil end
    end
    for name, entry in pairs(entries) do
        if entry.state == "paused" and not paused[name] then
            local waits, pinned = waits_for(name)
            if waits and (pinned or not ready) then
                paused[name]  = true
                out[#out + 1] = name
            end
        end
    end
    table.sort(out)
    return out
end

return M
