local t          = ...
local stub       = t.stub
local mp         = require 'mp'
local daemon     = require 'src.daemon'
local devices    = require 'src.devices'
local live       = require 'src.daemon_devices'
local file_lines = require 'src.file_lines'
local firewall   = require 'src.firewall'
local deps       = require 'src.deps'
local state      = require 'src.state'

local sample = "local,desktop@192.168.1.20|100.64.0.5,!laptop@10.0.0.5:23801"

local function row(name, addresses, on)
    return { name = name, addresses = addresses or {}, on = on ~= false }
end

local function parse(text)
    local raw = {}
    for entry in text:gmatch("[^,]+") do
        local off, name, addresses = entry:match("^(!?)([^@]+)@?(.*)$")
        local out                  = {}
        for address in addresses:gmatch("[^|]+") do out[#out + 1] = address end
        raw[#raw + 1] = row(name, out, off == "")
    end
    return devices.clean(raw)
end

local function format(list)
    local out = {}
    for i, r in ipairs(list) do out[i] = (r.on and "" or "!") .. r.name .. (#r.addresses > 0 and "@" .. table.concat(r.addresses, "|") or "") end
    return table.concat(out, ",")
end

local function listed()
    return format(live.list())
end

t.test("the device list is kept in the state dir, local is always in it", function()
    live.commit(parse(sample))
    t.eq(live.list(), { row("local"), row("desktop", { "192.168.1.20", "100.64.0.5" }), row("laptop", { "10.0.0.5:23801" }, false) })
    os.remove(live.path)
    t.eq(live.list(), { row("local") })
    file_lines.write_text(live.path, "{nope")
    t.eq(live.list(), { row("local") })
    os.remove(live.path)
end)

t.test("bad devices are left out", function()
    local bad = { "x", row("desktop"), row("desk top", { "1.2.3.4" }), row("a", { "b:0" }), row("a", { "b:70000" }), row("a", { "b:x" }), row("a", { "b/c" }), row("", { "b" }), { name = "a" }, { addresses = { "b" } } }
    t.eq(devices.clean(bad), { row("local") })
    t.eq(devices.clean({ row("a", { "b" }), row("a", { "c" }), row("local", { "1.2.3.4" }, false) }), { row("a", { "b" }), row("local", {}, false) })
    t.eq(devices.clean("nope"), { row("local") })
    for _, good in ipairs({ "1.2.3.4", "desktop.lan:23801", "[fe80::1]:23801", "[::1]", "fe80::1" }) do t.ok(devices.address_ok(good), good) end
    t.eq(devices.addresses("a, b,a,"), { "a", "b" })
    t.eq(devices.addresses(" , "), nil)
    t.eq(devices.addresses("a|b"), nil)
end)

t.test("a new device is called by its address", function()
    t.eq(devices.default_name("192.168.1.20:23801", {}), "192.168.1.20")
    t.eq(devices.default_name("192.168.1.20:23801", { row("192.168.1.20") }), "192.168.1.20-23801")
    t.eq(devices.default_name("192.168.1.20", { row("192.168.1.20") }), nil)
    t.eq(devices.default_name("[fe80::1]", {}), "fe80-1")
    t.eq(devices.default_name("local", {}), "device")
    t.ok(devices.has_default_name(row("192.168.1.20", { "192.168.1.20" })))
    t.ok(not devices.has_default_name(row("desk", { "192.168.1.20" })))
end)

local function adopt(text, p)
    p.known    = p.known or {}
    local plan = devices.adopt(parse(text), p)
    return plan.list and format(plan.list), plan
end

t.test("a paired device takes its own name unless the row was named", function()
    t.eq(adopt("local,10.0.0.1@10.0.0.1", { name = "10.0.0.1", key = "desktop", address = "10.0.0.1" }), "local,desktop@10.0.0.1")
    local text, plan = adopt("local,desk@10.0.0.1", { name = "desk", key = "desktop", address = "10.0.0.1" })
    t.eq(text, "local,desk@10.0.0.1")
    t.eq({ plan.rename, plan.name }, { true, "desk" })
    t.eq(adopt("local", { name = "gone", key = "desktop", address = "10.0.0.1" }), "local,desktop@10.0.0.1")
end)

t.test("a device paired before gets the new address instead of a second row", function()
    local known = { desktop = true }
    t.eq(adopt("local,desktop@10.0.0.1,100.1.1.1@100.1.1.1", { name = "100.1.1.1", key = "desktop", address = "100.1.1.1", known = known }), "local,desktop@10.0.0.1|100.1.1.1")
    t.eq(adopt("local,desktop@10.0.0.1,100.1.1.1@100.1.1.1", { name = "100.1.1.1", key = "desktop", address = "100.1.1.1", known = known, replaced = true }), "local,desktop@100.1.1.1")
end)

t.test("a name an unpaired row has isn't taken over, a paired row asks", function()
    local text, plan = adopt("local,desktop@10.0.0.1,b@10.0.0.2", { name = "b", key = "desktop", address = "10.0.0.2" })
    t.eq(text, "local,desktop@10.0.0.1,b@10.0.0.2")
    t.eq({ plan.rename, plan.name }, { true, "b" })
    local _, ask = adopt("local,b@10.0.0.2", { name = "b", key = "desktop", address = "10.0.0.2", known = { b = true } })
    t.ok(ask.replace)
end)

local function with_daemon(text, fn)
    local was   = { read = daemon.read, send = daemon.send, running = daemon.running, sync = daemon.sync, ensure = daemon.ensure, attach = daemon.attach, time = mp.get_time, offer = firewall.offer, ask = deps.offer_daemon, timer = mp.add_periodic_timer }
    local d     = { sent = {}, files = { ["devices.json"] = { devices = {} }, ["remote.json"] = { on = true } }, now = 0 }
    local timer = nil
    daemon.read    = function(name) return d.files[name] end
    daemon.send    = function(kind, fields) d.sent[#d.sent + 1] = { type = kind, fields = fields } end
    daemon.running = function() return not d.down end
    daemon.sync    = function() d.sent[#d.sent + 1] = { type = "sync", fields = daemon.devices() } end
    daemon.ensure  = function(done) done(not d.down) end
    daemon.attach  = function() end
    firewall.offer = function() d.offered = (d.offered or 0) + 1 end
    deps.offer_daemon = function() d.asked = (d.asked or 0) + 1 end
    mp.get_time    = function() return d.now end
    mp.add_periodic_timer = function(_, cb)
        timer = cb
        return { kill = function() timer = nil end }
    end
    function d.tick() if timer then timer() end end
    function d.types()
        local out = {}
        for i, s in ipairs(d.sent) do out[i] = s.type end
        d.sent = {}
        return out
    end
    function d.last(last, extra)
        last.at = (d.at or 0) + 1
        d.at    = last.at
        d.files["pairing.json"] = { last = last, taken = extra }
    end
    file_lines.write_json(live.path, { version = 1, list = parse(text) })
    local ok, err = pcall(fn, d)
    d.now = 1000
    d.files["pairing.json"] = {}
    for _ = 1, 3 do
        live.tick()
        d.now = d.now + 1000
    end
    if live.pending() then live.drop() end
    daemon.read, daemon.send, daemon.running, daemon.sync = was.read, was.send, was.running, was.sync
    firewall.offer = was.offer
    deps.offer_daemon = was.ask
    daemon.ensure, daemon.attach, mp.get_time, mp.add_periodic_timer = was.ensure, was.attach, was.time, was.timer
    os.remove(live.path)
    assert(ok, err)
end

local function type_in(text)
    for c in text:gmatch(".") do stub.press(c) end
    stub.press("ENTER")
end

local function has(text)
    t.ok(stub.text():find(text, 1, true), text .. " in " .. stub.text())
end

local function leave(d)
    stub.press("ESC")
    d.tick()
    t.eq(state.ui_owner, nil)
end

t.test("pairing tries the next address and names the device", function()
    with_daemon("local,10.0.0.1@10.0.0.1|100.1.1.1", function(d)
        live.pair(live.list()[2], "123456")
        t.eq(d.sent[1].fields, { address = "10.0.0.1", code = "123456" })
        d.last({ ok = false, error = "unreachable", address = "10.0.0.1", name = "" })
        t.eq(live.tick(), nil)
        t.eq(d.sent[2].fields.address, "100.1.1.1")
        t.eq(live.tick(), nil)
        d.last({ ok = true, address = "100.1.1.1", name = "desktop" })
        t.eq(live.tick(), { kind = "paired", name = "desktop" })
        t.eq(listed(), "local,desktop@10.0.0.1|100.1.1.1")
        t.eq(live.pending(), nil)
    end)
end)

t.test("pairing a named device renames its key between two device lists", function()
    with_daemon("local,desk@10.0.0.1", function(d)
        live.pair(live.list()[2], "123456")
        d.last({ ok = true, address = "10.0.0.1", name = "desktop" })
        t.eq(live.tick().name, "desk")
        t.eq(#d.sent[2].fields.list, 1)
        t.eq(d.sent[3].fields, { name = "desktop", to = "desk" })
        t.eq(#d.sent[4].fields.list, 2)
        t.eq(d.types(), { "pair", "devices", "rename", "sync" })
    end)
end)

t.test("pairing gives up without an answer and says why it failed", function()
    with_daemon("local,desk@10.0.0.1", function(d)
        live.pair(live.list()[2], "123456")
        d.now = 31
        t.eq(live.tick(), { kind = "failed", name = "desk", error = "unreachable" })
        live.pair(live.list()[2], "123456")
        d.last({ ok = false, error = "wrong_code", address = "10.0.0.1", name = "" })
        t.eq(live.tick().error, "wrong_code")
    end)
end)

t.test("a device out of reach on its own port says to check that port", function()
    with_daemon("local,desk@10.0.0.1:23801,lap@10.0.0.2:23800", function(d)
        live.pair(live.list()[2], "123456")
        d.last({ ok = false, error = "unreachable", address = "10.0.0.1:23801", name = "" })
        t.eq(live.tick(), { kind = "failed", name = "desk", error = "unreachable", port = "23801" })
        live.pair(live.list()[3], "123456")
        d.last({ ok = false, error = "unreachable", address = "10.0.0.2:23800", name = "" })
        t.eq(live.tick(), { kind = "failed", name = "lap", error = "unreachable" })
    end)
end)

t.test("the screen lists devices, adds, toggles, moves and deletes them", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local", function(d)
        d.files["devices.json"].devices = { { name = "local", state = "idle", encoders = { "libsvtav1", "libx264", "other" } } }
        ui_devices.show()
        t.eq(state.ui_owner, "devices")
        has("local " .. state.opts.on_text .. " idle")
        has("Encoders: av1, h264")
        stub.press("n")
        type_in("10.0.0.1, desk.lan")
        t.eq(listed(), "local,10.0.0.1@10.0.0.1|desk.lan")
        t.eq(d.sent[#d.sent], { type = "ask", fields = { address = "10.0.0.1" } })
        has("pairing...")
        d.last({ ok = false, error = "busy", address = "10.0.0.1", name = "" })
        d.tick()
        has("Address: 10.0.0.1, desk.lan")
        d.files["devices.json"].devices[2] = { name = "10.0.0.1", state = "unpaired" }
        d.tick()
        has("unpaired")
        stub.press("TAB")
        t.eq(listed(), "local,!10.0.0.1@10.0.0.1|desk.lan")
        stub.press("K")
        t.eq(listed(), "!10.0.0.1@10.0.0.1|desk.lan,local")
        stub.press("r")
        type_in("desk")
        t.eq(listed(), "!desk@10.0.0.1|desk.lan,local")
        stub.press("d")
        stub.press("ENTER")
        t.eq(listed(), "local")
        stub.press("d")
        t.eq(state.ui_owner, "devices")
        leave(d)
    end)
end)

t.test("a taken name asks, Esc gives the new key up, overwriting replaces the old device", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,desktop@10.0.0.1,10.0.0.2@10.0.0.2", function(d)
        d.files["devices.json"].devices = { { name = "desktop", state = "idle", paired = true }, { name = "10.0.0.2", state = "unpaired" } }
        ui_devices.show()
        local function try()
            stub.press("P")
            type_in("123456")
            has("pairing...")
            d.last({ ok = false, error = "name_taken", address = "10.0.0.2", name = "desktop" }, { name = "desktop", address = "10.0.0.2" })
            d.tick()
            t.eq(state.ui_owner, "dialog")
            has("desktop is already paired")
        end
        stub.press("DOWN")
        stub.press("DOWN")
        try()
        d.types()
        d.files["pairing.json"].taken = nil
        stub.press("ESC")
        t.eq(d.types(), { "pair_drop" })
        t.eq(state.ui_owner, "devices")
        try()
        d.sent = {}
        d.files["pairing.json"].taken = nil
        stub.press("2")
        t.eq(d.sent[1].fields, { to = "desktop" })
        d.last({ ok = true, address = "10.0.0.2", name = "desktop" })
        d.tick()
        t.eq(listed(), "local,desktop@10.0.0.2")
        leave(d)
    end)
end)

t.test("cancelling the new name asks again, a new one keeps the key under it", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,desktop@10.0.0.1,10.0.0.2@10.0.0.2", function(d)
        d.files["devices.json"].devices = { { name = "desktop", state = "idle", paired = true } }
        ui_devices.show()
        stub.press("DOWN")
        stub.press("DOWN")
        stub.press("P")
        type_in("123456")
        d.last({ ok = false, error = "name_taken", address = "10.0.0.2", name = "desktop" }, { name = "desktop", address = "10.0.0.2" })
        d.tick()
        stub.press("ENTER")
        t.eq(state.ui_owner, "input")
        stub.press("ESC")
        t.eq(state.ui_owner, "dialog")
        stub.press("ENTER")
        d.sent = {}
        type_in("tower")
        t.eq(d.sent[1].fields, { to = "tower" })
        d.last({ ok = true, address = "10.0.0.2", name = "tower" })
        d.tick()
        t.eq(listed(), "local,desktop@10.0.0.1,tower@10.0.0.2")
        leave(d)
    end)
end)

t.test("renaming a paired device waits for the daemon, empty takes the name it gives", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,desk@10.0.0.1", function(d)
        local list = { { name = "local", state = "idle" }, { name = "desk", state = "idle", paired = true } }
        d.files["devices.json"].devices = list
        ui_devices.show()
        stub.press("DOWN")
        stub.press("r")
        stub.press("ENTER")
        t.eq(d.sent[#d.sent].fields, { name = "desk", to = "" })
        d.tick()
        t.eq(listed(), "local,desk@10.0.0.1")
        stub.press("TAB")
        t.eq(listed(), "local,desk@10.0.0.1")
        list[2].name = "desktop"
        d.tick()
        t.eq(listed(), "local,desktop@10.0.0.1")
        stub.press("r")
        type_in("other")
        d.now = 10
        d.tick()
        t.eq(listed(), "local,desktop@10.0.0.1")
        t.eq(live.pending(), nil)
        leave(d)
    end)
end)

t.test("c shows this machine's code and says who paired", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local", function(d)
        ui_devices.show()
        stub.press("c")
        t.eq(d.sent[#d.sent].type, "pair_code")
        d.files["pairing.json"] = { code = "424242", ["until"] = os.time() + 90 }
        d.tick()
        has("424242")
        d.last({ ok = true, name = "laptop" })
        t.eq(live.tick(), { kind = "host", name = "laptop" })
        d.tick()
        t.ok(not stub.text():find("424242", 1, true))
        leave(d)
    end)
end)

t.test("without the daemon the list says so and pairing doesn't start", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,desk@10.0.0.1", function(d)
        d.down       = true
        local daemon = require 'src.daemon'
        local binary = daemon.binary
        daemon.binary = function() return "/usr/bin/tachytome" end
        ui_devices.show()
        has("daemon didn't start")
        stub.press("ESC")
        daemon.binary = function() return nil end
        ui_devices.show()
        daemon.binary = binary
        has("daemon isn't installed")
        t.eq(d.asked, 1)
        stub.press("DOWN")
        stub.press("p")
        t.eq(state.ui_owner, "devices")
        t.eq(#d.sent, 0)
        leave(d)
    end)
end)

t.test("with remote off nothing pairs and R turns it on", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,desk@10.0.0.1", function(d)
        d.files["devices.json"].devices = { { name = "local", state = "idle" }, { name = "desk", state = "offline" } }
        d.files["remote.json"] = nil
        ui_devices.show()
        has("Remote is off")
        has("idle")
        t.ok(not stub.text():find("offline", 1, true))
        stub.press("DOWN")
        stub.press("p")
        stub.press("c")
        t.eq(state.ui_owner, "devices")
        t.eq(#d.sent, 0)
        stub.press("R")
        t.eq(d.sent[1], { type = "remote", fields = { on = true } })
        d.files["remote.json"] = { on = true }
        d.tick()
        has("offline")
        t.ok(not stub.text():find("Remote is off", 1, true))
        stub.press("R")
        t.eq(d.sent[2].fields, { on = false })
        t.eq(d.offered, 1)
        leave(d)
    end)
end)

t.test("opening Devices with remote on checks the firewall, with remote off it doesn't", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local", function(d)
        ui_devices.show()
        t.eq(d.offered, 1)
        leave(d)
        d.files["remote.json"] = { on = false }
        ui_devices.show()
        t.eq(d.offered, 1)
        leave(d)
    end)
end)

local function requests(d, fn)
    local ui_request = require 'src.ui_request'
    local tick       = nil
    local was        = mp.add_periodic_timer
    mp.add_periodic_timer = function(_, cb)
        tick = cb
        return { kill = function() end }
    end
    ui_request.start(function(show)
        d.menu         = "closed"
        state.ui_owner = nil
        show(function() d.menu = "back" end)
    end)
    mp.add_periodic_timer = was
    d.poll = tick or d.poll
    fn()
end

local request_tick = nil

local function with_requests(text, fn)
    with_daemon(text, function(d)
        requests(d, function()
            request_tick = d.poll or request_tick
            d.poll       = function()
                d.now = d.now + 1
                request_tick()
            end
        end)
        function d.request(id, incoming, answered)
            local last = (d.files["pairing.json"] or {}).last
            d.files["pairing.json"] = { last = last, request = id and { id = id, name = "desktop", number = "042042", incoming = incoming, answered = answered or false } }
        end
        fn(d)
        d.request(nil)
        for _ = 1, 6 do d.poll() end
        t.eq(state.ui_owner, nil)
    end)
end

t.test("a request opens over whatever is on, no and yes answer it, and it says who paired", function()
    with_requests("local", function(d)
        d.request("a", true)
        d.poll()
        has("desktop wants to pair, number: 042042")
        stub.press("y")
        t.eq(#d.sent, 0)
        d.now = d.now + 1
        stub.press("n")
        t.eq(d.sent[1], { type = "ask_answer", fields = { id = "a", yes = false } })
        t.eq(state.ui_owner, nil)
        d.request("a", true, true)
        d.poll()
        t.eq(state.ui_owner, nil)
        d.last({ ok = false, error = "declined", name = "desktop" })
        d.poll()
        t.ok(not stub.text():find("said no", 1, true))
        d.request("b", true)
        d.poll()
        d.now = d.now + 1
        stub.press("ENTER")
        t.eq(d.sent[2].fields, { id = "b", yes = true })
        has("Waiting for desktop")
        d.last({ ok = true, name = "desktop" })
        d.poll()
        has("Paired with desktop")
    end)
end)

t.test("a request waits while you type and closes once it's answered elsewhere", function()
    local ui_input = require 'src.ui_input'
    with_requests("local", function(d)
        ui_input.show({ title = "Name" })
        d.request("c", true)
        d.poll()
        t.eq(state.ui_owner, "input")
        stub.press("ESC")
        d.poll()
        t.eq(state.ui_owner, "dialog")
        d.request("c", true, true)
        d.poll()
        t.eq(state.ui_owner, nil)
        d.request("d", true)
        d.poll()
        t.eq(state.ui_owner, "dialog")
        d.last({ ok = false, error = "expired", name = "desktop" })
        d.poll()
        t.eq(state.ui_owner, nil)
        has("wasn't paired in time")
        d.request("h", true)
        d.poll()
        d.last({ ok = false, error = "declined", name = "desktop" })
        d.poll()
        has("Not paired with desktop")
        t.ok(not stub.text():find("said no", 1, true))
        t.eq(#d.sent, 0)
    end)
end)

t.test("a request over the main menu brings the menu back", function()
    with_requests("local", function(d)
        state.ui_owner = "menu"
        d.request("e", true)
        d.poll()
        t.eq(d.menu, "closed")
        t.eq(state.ui_owner, "dialog")
        d.now = d.now + 1
        stub.press("n")
        t.eq(d.menu, "back")
    end)
end)

t.test("asking shows the number here too, p opens it again to take the yes back", function()
    local ui_devices = require 'src.ui_devices'
    with_requests("local,10.0.0.1@10.0.0.1", function(d)
        d.request("f", false)
        d.poll()
        t.eq(state.ui_owner, nil)
        d.request(nil)
        d.poll()
        ui_devices.show()
        stub.press("DOWN")
        stub.press("p")
        t.eq(d.sent[1], { type = "ask", fields = { address = "10.0.0.1" } })
        d.request("g", false)
        d.poll()
        has("Pair with desktop? Number: 042042")
        d.now = d.now + 1
        stub.press("y")
        t.eq(state.ui_owner, "devices")
        d.request("g", false, true)
        d.now = d.now + 60
        d.tick()
        d.poll()
        has("pairing...")
        stub.press("p")
        d.poll()
        t.eq(state.ui_owner, "dialog")
        d.now = d.now + 1
        stub.press("n")
        t.eq(d.sent[3].fields, { id = "g", yes = false })
        d.last({ ok = false, error = "declined", address = "10.0.0.1", name = "desktop" })
        d.tick()
        d.poll()
        t.eq(live.pending(), nil)
        t.ok(not stub.text():find("said no", 1, true))
        stub.press("p")
        d.last({ ok = true, address = "10.0.0.1", name = "desktop" })
        d.tick()
        has("Paired with desktop")
        t.eq(listed(), "local,desktop@10.0.0.1")
        leave(d)
    end)
end)

t.test("deleting a device while it pairs says no for this machine", function()
    local ui_devices = require 'src.ui_devices'
    with_requests("local,10.0.0.1@10.0.0.1", function(d)
        ui_devices.show()
        stub.press("DOWN")
        stub.press("p")
        d.request("k", false, true)
        d.tick()
        has("pairing...")
        d.types()
        stub.press("d")
        has("Stops pairing with it too")
        t.eq(#d.sent, 0)
        stub.press("ENTER")
        t.eq(listed(), "local")
        t.eq(d.sent[1], { type = "ask_answer", fields = { id = "k", yes = false } })
        t.eq(live.pending(), nil)
        d.tick()
        t.eq(d.types(), { "ask_answer", "sync" })
        d.last({ ok = false, error = "declined", address = "10.0.0.1", name = "desktop" })
        d.tick()
        d.poll()
        t.eq(live.waits(), false)
        t.ok(not stub.text():find("said no", 1, true))
        leave(d)
    end)
end)

t.test("deleting another device goes on pairing", function()
    local ui_devices = require 'src.ui_devices'
    with_daemon("local,a@10.0.0.1,b@10.0.0.2", function(d)
        ui_devices.show()
        live.ask(live.list()[2])
        stub.press("DOWN")
        stub.press("DOWN")
        stub.press("d")
        stub.press("ENTER")
        t.eq(listed(), "local,a@10.0.0.1")
        t.eq({ live.pending() }, { "pair", "a" })
        leave(d)
    end)
end)

t.test("a cancelled pairing is undone however far it got, and the next one waits for it", function()
    with_daemon("local,a@10.0.0.1,b@10.0.0.2", function(d)
        live.ask(live.list()[2])
        live.cancel("b")
        t.eq({ live.pending() }, { "pair", "a" })
        live.cancel("a")
        t.eq(d.types(), { "ask" })
        live.ask(live.list()[3])
        d.files["pairing.json"] = { request = { id = "m", name = "desktop", number = "042042", incoming = false, answered = false } }
        live.tick()
        live.tick()
        t.eq(d.types(), { "ask_answer" })
        d.last({ ok = false, error = "declined", address = "10.0.0.1", name = "desktop" })
        t.eq(live.tick(), nil)
        t.eq(d.sent, { { type = "ask", fields = { address = "10.0.0.2" } } })
        live.cancel("b")
        d.last({ ok = true, address = "10.0.0.2", name = "laptop" })
        live.tick()
        t.eq(d.sent[2], { type = "unpair", fields = { name = "laptop" } })
        d.types()

        live.pair(live.list()[2], "123456")
        live.cancel("a")
        d.last({ ok = false, error = "name_taken", address = "10.0.0.1", name = "desktop" }, { name = "desktop", address = "10.0.0.1" })
        live.tick()
        t.eq(d.types(), { "pair", "pair_drop" })
        t.eq(live.resume(), nil)

        d.files["devices.json"].devices = { { name = "desktop", state = "idle", paired = true } }
        live.pair(live.list()[2], "123456")
        live.cancel("a")
        d.last({ ok = true, address = "10.0.0.1", name = "desktop" })
        live.tick()
        t.eq(d.types(), { "pair" })
        t.eq(live.waits(), false)
    end)
end)

t.test("a declined request leaves the shown code alone", function()
    with_daemon("local", function(d)
        live.show_code()
        d.last({ ok = false, error = "declined", name = "desktop" })
        t.eq(live.tick(), nil)
        d.last({ ok = true, name = "desktop" })
        t.eq(live.tick(), { kind = "host", name = "desktop" })
    end)
end)

t.test("a device given up on isn't asked about again before the daemon forgets it", function()
    with_daemon("local", function(d)
        d.last({ ok = false, error = "name_taken", address = "10.0.0.9", name = "desktop" }, { name = "desktop", address = "10.0.0.9" })
        t.eq(live.resume().kind, "taken")
        live.drop()
        t.eq(live.resume(), nil)
    end)
end)

t.test("an unreachable device is reported once a render waits for it, once each time it goes away", function()
    with_daemon("local", function(d)
        local entry = { name = "desk", state = "offline", warning = "unreachable" }
        local waits, pinned = false, false
        local function ask() return live.unreachable(function() return waits, pinned end) end
        d.files["devices.json"].devices = { entry }
        t.eq(ask(), {})
        waits = true
        t.eq(ask(), { { name = "desk", has_next = false } })
        t.eq(ask(), {})
        entry.warning = nil
        t.eq(ask(), {})
        entry.warning = "unreachable"
        d.files["devices.json"].devices[2] = { name = "local", state = "idle" }
        t.eq(ask(), { { name = "desk", has_next = true } })
        entry.warning = nil
        ask()
        entry.warning, pinned = "unreachable", true
        t.eq(ask(), { { name = "desk", has_next = false } })
        entry.warning = nil
        ask()
    end)
end)

t.test("a device whose version doesn't match says which side to update", function()
    with_daemon("local", function(d)
        d.files["devices.json"].devices = { { name = "desk", state = "offline", warning = "too_old" } }
        t.eq(live.unreachable(function() return true, false end), { { name = "desk", has_next = false, version = "too_old" } })
        d.files["devices.json"].devices = {}
        live.unreachable(function() return false end)
    end)
end)

t.test("a paused device is reported once when a render has nowhere else to go", function()
    with_daemon("local", function(d)
        local here, desk    = { name = "local", state = "paused" }, { name = "desk", state = "idle" }
        local waits, pinned = true, false
        local function ask() return live.paused(function() return waits, pinned end) end
        d.files["devices.json"].devices = { here, desk }
        t.eq(ask(), {})
        desk.state, waits = "offline", false
        t.eq(ask(), {})
        waits = true
        t.eq(ask(), { "local" })
        t.eq(ask(), {})
        here.state = "idle"
        t.eq(ask(), {})
        here.state, desk.state, pinned = "paused", "idle", true
        t.eq(ask(), { "local" })
        here.state = "idle"
        ask()
    end)
end)
