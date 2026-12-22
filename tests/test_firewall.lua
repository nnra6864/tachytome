local t          = ...
local stub       = t.stub
local state      = require 'src.state'
local daemon     = require 'src.daemon'
local file_lines = require 'src.file_lines'
local firewall   = require 'src.firewall'

local ufw_script = 'printf "%s\\n" "[tachytome]" "title=Tachytome" "description=Renders for paired machines" "ports=23800/tcp" > /etc/ufw/applications.d/tachytome && ufw allow tachytome'

local function with(sys, fn)
    local ran = {}
    local was = { sub = stub.subprocess, conf = firewall.ufw_conf, profile = firewall.ufw_profile, read = daemon.read }
    stub.subprocess = function(args)
        if args[1] == "sh" then return { status = sys[args[5]] and 0 or 1, stdout = sys[args[5]] and "/usr/bin/" .. args[5] or "", stderr = "" } end
        if args[1] == "systemctl" then return { status = sys.firewalld and 0 or 3, stdout = sys.firewalld and "active\n" or "inactive\n", stderr = "" } end
        if args[1] == "pkexec" then
            ran[#ran + 1] = args
            return { status = sys.status or 0, stdout = "", stderr = "" }
        end
    end
    firewall.ufw_conf    = stub.tmp .. "/ufw.conf"
    firewall.ufw_profile = stub.tmp .. "/ufw_profile"
    daemon.read          = function() return { port = sys.port or 23800 } end
    if sys.ufw then file_lines.write_text(firewall.ufw_conf, "# ENABLED=no\nENABLED=" .. sys.ufw .. "\nLOGLEVEL=low\n") end
    local ok, err = pcall(fn, ran)
    while state.ui_owner do stub.press("ESC") end
    os.remove(firewall.ufw_conf)
    os.remove(firewall.ufw_profile)
    os.remove(firewall.record)
    stub.subprocess, firewall.ufw_conf, firewall.ufw_profile, daemon.read = was.sub, was.conf, was.profile, was.read
    assert(ok, err)
end

t.test("the firewall rule is only offered when a firewall is on and has no rule yet", function()
    with({ pkexec = true }, function()
        firewall.offer()
        t.eq(state.ui_owner, nil)
    end)
    with({ ufw = "no", pkexec = true }, function()
        firewall.offer()
        t.eq(state.ui_owner, nil)
    end)
    with({ ufw = "yes", pkexec = true }, function()
        file_lines.write_text(firewall.ufw_profile, "[tachytome]\n")
        firewall.offer()
        t.eq(state.ui_owner, nil)
    end)
end)

t.test("the ufw rule is added once accepted and never without", function()
    with({ ufw = "yes", pkexec = true }, function(ran)
        firewall.offer()
        t.ok(stub.text():find("ufw allow tachytome", 1, true), stub.text())
        stub.press("n")
        t.eq(ran, {})
        t.eq(file_lines.read_text(firewall.record), nil)
        firewall.offer()
        stub.press("y")
        t.eq(ran, { { "pkexec", "sh", "-c", firewall.script("ufw", 23800) } })
        t.eq(file_lines.read_text(firewall.record), "ufw 23800\n")
    end)
    t.eq(firewall.script("ufw", 23800), ufw_script)
end)

t.test("don't ask again is remembered", function()
    with({ ufw = "yes", pkexec = true }, function(ran)
        firewall.offer()
        stub.press("3")
        firewall.offer()
        t.eq(state.ui_owner, nil)
        t.eq(ran, {})
    end)
end)

t.test("firewalld gets the daemon's port and is asked once", function()
    with({ firewalld = true, ["firewall-cmd"] = true, pkexec = true, port = 23900 }, function(ran)
        firewall.offer()
        stub.press("y")
        t.ok(ran[1][4]:find("--add-port=23900/tcp", 1, true), ran[1][4])
        t.eq(file_lines.read_text(firewall.record), "firewalld 23900\n")
        firewall.offer()
        t.eq(state.ui_owner, nil)
    end)
end)

t.test("closing the password prompt changes nothing, without pkexec the command is shown", function()
    with({ ufw = "yes", pkexec = true, status = 126 }, function()
        firewall.offer()
        stub.press("y")
        t.eq(state.ui_owner, nil)
        t.eq(file_lines.read_text(firewall.record), nil)
    end)
    with({ ufw = "yes" }, function(ran)
        firewall.offer()
        stub.press("y")
        t.eq(ran, {})
        stub.press("1")
        t.eq(stub.props["clipboard/text"], "sudo sh -c '" .. ufw_script .. "'")
    end)
end)
