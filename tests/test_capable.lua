local t          = ...
local stub       = t.stub
local actions    = require 'src.actions'
local capable    = require 'src.capable'
local daemon     = require 'src.daemon'
local dev        = require 'src.dev'
local file_lines = require 'src.file_lines'
local jobs       = require 'src.daemon_jobs'
local lang       = require 'src.lang'
local live       = require 'src.daemon_devices'
local notify     = require 'src.notify'
local options    = require 'src.options'
local queue      = require 'src.queue'
local queue_edit = require 'src.queue_edit'
local render     = require 'src.render'
local state      = require 'src.state'
local build      = require 'src.build'

local function device(name, now, encoders, features)
    return { name = name, state = now, paired = name ~= "local", ffmpeg = encoders and "8.0" or nil, encoders = encoders or {}, features = features or { "setts", "drop" } }
end

local function row(name, on)
    return { name = name, addresses = name ~= "local" and { "10.0.0.1" } or {}, on = on ~= false }
end

local function sample()
    return {
        device("local", "idle", { "libsvtav1", "libx264", "h264_nvenc" }),
        device("laptop", "idle", { "libsvtav1", "av1_qsv", "hevc_qsv" }),
        device("phone", "offline", { "av1_nvenc", "hevc_qsv" }),
        device("nas", "off", { "av1_amf" })
    }
end

local function with(entries, rows, fn, d)
    d = d or {}
    local was   = { read = daemon.read, running = daemon.running, binary = daemon.binary, ensure = daemon.ensure, show = notify.show }
    local files = { ["devices.json"] = { devices = entries }, ["remote.json"] = { on = d.remote ~= false }, ["queue.json"] = { jobs = d.jobs or {} } }
    d.shown = {}
    daemon.read    = function(name) return files[name] end
    daemon.running = function() return not d.down end
    daemon.binary  = function() return not d.missing and "tachytome" or nil end
    daemon.ensure  = function() d.ensured = (d.ensured or 0) + 1 end
    notify.show    = function(msg) d.shown[#d.shown + 1] = msg end
    file_lines.write_json(live.path, { version = 1, list = rows })
    local ok, err = xpcall(function() fn(d) end, debug.traceback)
    daemon.read, daemon.running, daemon.binary, daemon.ensure, notify.show = was.read, was.running, was.binary, was.ensure, was.show
    dev.enabled       = false
    queue_edit.device = nil
    os.remove(live.path)
    assert(ok, err)
end

local function rows()
    return { row("local"), row("laptop"), row("phone"), row("nas", false) }
end

local function find(codec, pinned, features)
    local now, names = capable.find({ encoder = codec, features = features }, pinned)
    return now .. ":" .. table.concat(names, ",")
end

local function has(text)
    t.ok(stub.text():find(text, 1, true), text .. " in " .. stub.text())
end

local function lacks(text)
    t.ok(not stub.text():find(text, 1, true), text .. " not in " .. stub.text())
end

t.test("devices that are ready come first, then offline ones, then those turned off", function()
    with(sample(), rows(), function()
        t.eq(find("libsvtav1"), "ready:local,laptop")
        t.eq(find("hevc_qsv"), "ready:laptop")
        t.eq(find("av1_nvenc"), "offline:phone")
        t.eq(find("av1_amf"), "off:nas")
        t.eq(find("hevc_amf"), "none:")
        t.eq(find("libsvtav1", "phone"), "none:")
        t.eq(find("av1_nvenc", "phone"), "offline:phone")
        t.eq(find(nil, nil, { "drop" }), "ready:local,laptop")
        t.eq(find(nil, nil, { "other" }), "none:")
    end)
end)

t.test("with remote off only this machine counts", function()
    with(sample(), rows(), function()
        t.eq(find("av1_qsv"), "off:laptop")
        t.eq(find("libx264"), "ready:local")
    end, { remote = false })
end)

t.test("nothing is ruled out before this machine was tested, without the daemon, or by a device nobody knows", function()
    with({ device("local", "idle") }, rows(), function()
        t.eq(find("hevc_amf"), "unknown:")
        t.eq(capable.encoders(nil).amd_h265, { state = "unknown", shown = true })
    end)
    with(sample(), rows(), function() t.eq(find("hevc_amf"), "unknown:") end, { missing = true, down = true })
    local entries = sample()
    entries[5]    = device("new", "offline")
    local list    = rows()
    list[5]       = row("new")
    with(entries, list, function()
        t.eq(find("hevc_amf"), "unknown:new")
        t.eq(capable.missing({ encoder = "hevc_amf" }), nil)
    end)
end)

t.test("the encoder list has what the devices can do and says where, ctrl+h shows the rest", function()
    with(sample(), rows(), function(d)
        state.opts.video_encoder = "av1"
        actions.select_encoder()
        for _, name in ipairs({ "av1", "nv_av1", "intel_av1", "intel_h265", "h264", "nv_h264" }) do has(name) end
        for _, name in ipairs({ "aom_av1", "amd_", "nv_h265", "intel_h264" }) do lacks(name) end
        has("laptop")
        has("phone offline")
        lacks("Ctrl+H")
        stub.press("ctrl+h")
        t.eq(d.shown, { lang.t("dev_on") })
        has("amd_av1")
        has("nas " .. state.opts.off_text)
        has("no device has nv_h265")
        stub.press("ctrl+h")
        lacks("amd_av1")
        stub.press("ESC")
        t.eq(state.ui_owner, nil)
        t.eq(d.ensured, nil)
    end)
end)

t.test("picking a shown encoder picks that one", function()
    with(sample(), rows(), function()
        state.opts.video_encoder = "av1"
        actions.select_encoder()
        stub.press("3")
        t.eq(state.opts.video_encoder, "intel_av1")
        options.use_encoder("av1")
    end)
end)

t.test("the selected encoder stays in the list when no device has it", function()
    with(sample(), rows(), function()
        state.opts.video_encoder = "amd_h265"
        actions.select_encoder()
        has("no device has amd_h265")
        lacks("amd_h264")
        stub.press("ESC")
        state.opts.video_encoder = "av1"
    end)
end)

t.test("a stopped daemon is started for the encoder list, its last results show meanwhile", function()
    with(sample(), rows(), function(d)
        state.opts.video_encoder = "av1"
        actions.select_encoder()
        lacks("amd_av1")
        stub.press("ESC")
        t.eq(d.ensured, 1)
    end, { down = true })
end)

t.test("dev mode shows the menu's hidden rows too, and every screen can turn it off", function()
    local menu = require 'src.menu'
    with(sample(), rows(), function()
        menu.open()
        lacks("Space Replacement")
        stub.press("ctrl+h")
        has("Space Replacement")
        stub.press("ctrl+h")
        lacks("Space Replacement")
        stub.press("t")
    end)
    menu.close()
end)

t.test("option tips say where an encoder is when it isn't here", function()
    with(sample(), rows(), function()
        t.eq(capable.note("av1"), "")
        t.eq(capable.note("intel_av1"), "")
        t.eq(capable.note("nv_av1"), "phone " .. lang.t("devices_offline"))
        t.eq(capable.note("amd_av1"), "nas " .. state.opts.off_text)
        t.eq(capable.note("amd_h264"), "no device has amd_h264")
        local tips = options.describe("video_encoder", "amd_h264")
        t.eq(tips[#tips], "no device has amd_h264")
    end)
end)

t.test("a cut no device can render isn't queued, one that can wait is", function()
    local job     = build.job
    local entries = sample()
    entries[2]    = device("laptop", "idle", { "av1_qsv" }, { "setts" })
    with(entries, rows(), function(d)
        local codec, filter = nil, nil
        build.job = function(settings)
            return { settings = settings, runtime = { args = { "ffmpeg", "-i", "/v/a.mkv", "-c:v", codec, "-bsf:v", filter or "null", "/out/a.mkv" }, output_arg_index = 8, losses = { losses = {} } } }
        end
        local function start(name, bsf, pinned)
            codec, filter = name, bsf
            local placed  = false
            d.shown       = {}
            render.start({ input_file = "/v/a.mkv", output_file = stub.config_home .. "/capable.mkv", final_name = "capable.mkv", mark_in = 1, mark_out = 5, device = pinned }, { place = function() placed = true end })
            return placed, d.shown[1]
        end
        local function refused(text, ...)
            local placed, msg = start(...)
            t.eq(placed, false)
            t.eq(msg, text)
        end
        t.eq(start("libsvtav1"), true)
        t.eq(start("av1_nvenc"), true)
        t.eq(start("av1_amf"), true)
        refused("no device has nv_h265", "hevc_nvenc")
        refused("phone doesn't have av1", "libsvtav1", nil, "phone")
        refused(lang.t("cut_out_old_ffmpeg"), "av1_qsv", "noise=amount=0:drop=1,setts=ts=1")
    end)
    build.job = job
end)

t.test("cut-outs need a device that can drop packets, unless the daemon is too old to know", function()
    local args = { "ffmpeg", "-c:v", "copy", "-bsf:v", "noise=amount=0:drop=between(t\\,1\\,2),setts=ts=1" }
    with(sample(), rows(), function() t.eq(jobs.needs(args), { features = { "setts", "drop" } }) end)
    with({ device("local", "idle") }, rows(), function() t.eq(jobs.needs(args).features, { "setts", "drop" }) end)
    with({ device("local", "idle", { "libx264" }, { "setts" }) }, rows(), function() t.eq(jobs.needs(args).features, { "setts" }) end)
end)

t.test("a waiting render says which device it waits for", function()
    with(sample(), rows(), function()
        local snapshot = capable.snapshot()
        local function waits(codec, pinned) return capable.waits({ needs = { encoder = codec }, device = pinned }, snapshot) end
        t.eq(waits("libx264"), nil)
        t.eq(waits("av1_nvenc"), "waiting for phone, it has nv_av1")
        t.eq(waits("av1_amf"), "turn on nas, it has amd_av1")
        t.eq(waits("hevc_qsv", "phone"), "waiting for phone, it has intel_h265")
        t.eq(waits(nil), nil)
        t.eq(capable.waits({ needs = { encoder = "av1_nvenc" } }, nil), nil)
        local list = require('src.queue_daemon').rows()
        t.eq(list[1].waits, "waiting for phone, it has nv_av1")
        require('src.queue_manager').show()
        has("waiting for phone, it has nv_av1")
        stub.press("ESC")
    end, { jobs = { { id = "a", owner = 7, state = "waiting", needs = { encoder = "av1_nvenc" }, settings = { input_file = "/v/a.mkv", output_file = "/out/a.mkv", final_name = "a.mkv" } } } })
end)
