local daemon   = require 'src.daemon'
local devices  = require 'src.devices'
local encoders = require 'src.encoders'
local lang     = require 'src.lang'
local live     = require 'src.daemon_devices'
local state    = require 'src.state'

local M = {}

local order  = { "ready", "offline", "off", "unknown" }
local online = { idle = true, busy = true, paused = true }

function M.snapshot()
    local entries = (daemon.running() or daemon.binary()) and live.saved() or {}
    local here    = entries[devices.here]
    if not here or not here.ffmpeg then return nil end
    return { entries = entries, rows = live.list(), remote = live.remote() }
end

function M.learn()
    if daemon.running() or not daemon.binary() then return end
    daemon.ensure(function(up)
        if up then daemon.attach() end
    end)
end

local function has(list, name)
    for _, item in ipairs(list or {}) do
        if item == name then return true end
    end
    return false
end

local function meets(entry, needs)
    if needs.encoder and not has(entry.encoders, needs.encoder) then return false end
    for _, feature in ipairs(needs.features or {}) do
        if not has(entry.features, feature) then return false end
    end
    return true
end

local function state_of(row, entry, needs, remote)
    local here = row.name == devices.here
    if not here and not entry.paired then return nil end
    if entry.ffmpeg and not meets(entry, needs) then return nil end
    if not row.on or not (here or remote) then return entry.ffmpeg and "off" or nil end
    if not entry.ffmpeg then return "unknown" end
    return (here or online[entry.state]) and "ready" or "offline"
end

function M.find(needs, pinned, snapshot)
    snapshot = snapshot or M.snapshot()
    if not snapshot then return "unknown", {} end
    local found = {}
    for _, row in ipairs(snapshot.rows) do
        local entry = snapshot.entries[row.name]
        local now   = entry and (not pinned or pinned == row.name) and state_of(row, entry, needs, snapshot.remote)
        if now then
            found[now]                  = found[now] or {}
            found[now][#found[now] + 1] = row.name
        end
    end
    for _, now in ipairs(order) do
        if found[now] then return now, found[now] end
    end
    return "none", {}
end

local function encoder_name(codec)
    local enc = encoders.of_codec(codec)
    return enc and enc.name or codec
end

function M.none_text(needs, pinned, snapshot)
    local now = M.find({ encoder = needs.encoder }, pinned, snapshot)
    if now ~= "none" and now ~= "unknown" and has(needs.features, "drop") then return lang.t("cut_out_old_ffmpeg") end
    local name = needs.encoder and encoder_name(needs.encoder) or (needs.features or {})[1] or "ffmpeg"
    return lang.t(pinned and "render_error_device" or "render_error_encoder", { device = pinned, encoder = name })
end

function M.missing(needs, pinned)
    local snapshot = daemon.running() and M.snapshot()
    if not snapshot or M.find(needs, pinned, snapshot) ~= "none" then return nil end
    return M.none_text(needs, pinned, snapshot)
end

function M.encoders(snapshot, pinned)
    local out = {}
    for _, enc in ipairs(encoders.list) do
        local now, names = M.find({ encoder = encoders.codec_of(enc) }, pinned, snapshot)
        local here       = names[1] == devices.here
        for _, name in ipairs(names) do here = here or name == devices.here end
        out[enc.name] = { state = now, shown = not snapshot or now == "ready" or now == "offline", device = not here and names[1] or nil }
    end
    return out
end

function M.where(name, can, pinned)
    if can.state == "none" then return lang.t(pinned and "render_error_device" or "render_error_encoder", { device = pinned, encoder = name }) end
    if not can.device or can.state == "unknown" then return "" end
    if can.state == "ready" then return can.device end
    return can.device .. " " .. (can.state == "off" and state.opts.off_text or lang.t("devices_offline"))
end

function M.note(name)
    local enc = encoders.find(name)
    local can = enc and M.encoders(M.snapshot())[enc.name]
    return can and can.state ~= "ready" and M.where(enc.name, can) or ""
end

function M.waits(entry, snapshot)
    local needs = entry.needs or {}
    if not snapshot or not needs.encoder then return nil end
    local now, names = M.find(needs, entry.device, snapshot)
    if now ~= "offline" and now ~= "off" then return nil end
    return lang.t(now == "off" and "queue_waits_off" or "queue_waits", { device = table.concat(names, ", "), encoder = encoder_name(needs.encoder) })
end

return M
