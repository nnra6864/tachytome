local mp         = require 'mp'
local utils      = require 'mp.utils'
local daemon     = require 'src.daemon'
local deps       = require 'src.deps'
local file_lines = require 'src.file_lines'
local lang       = require 'src.lang'
local notify     = require 'src.notify'
local platform   = require 'src.platform'
local ui_choice  = require 'src.ui_choice'

local M = {}

M.ufw_conf    = "/etc/ufw/ufw.conf"
M.ufw_profile = "/etc/ufw/applications.d/tachytome"
M.record      = utils.join_path(platform.get_state_dir(), "firewall")

local default_port = 23800
local never        = "never\n"

local function port()
    local n = tonumber((daemon.read("daemon.json") or {}).port)
    return n and n >= 1 and n <= 65535 and math.floor(n) or default_port
end

local function has_ufw()
    local text = file_lines.read_text(M.ufw_conf)
    return text ~= nil and ("\n" .. text):find("\n%s*ENABLED=[\"']?yes") ~= nil
end

local function has_firewalld()
    return platform.check_cmd({ "systemctl", "is-active", "firewalld" }) and platform.which("firewall-cmd")
end

local tools = {
    ufw = {
        shown  = "ufw allow tachytome",
        done   = function() return platform.file_exists(M.ufw_profile) end,
        script = 'printf "%%s\\n" "[tachytome]" "title=Tachytome" "description=Renders for paired machines" "ports=%d/tcp" > ' .. M.ufw_profile .. " && ufw allow tachytome"
    },
    firewalld = {
        shown  = "firewall-cmd --permanent --add-service=tachytome",
        done   = function() return platform.file_exists(M.record) end,
        script = "firewall-cmd --permanent --new-service=tachytome; "
            .. "firewall-cmd --permanent --service=tachytome --add-port=%d/tcp && "
            .. "firewall-cmd --permanent --add-service=tachytome && "
            .. "firewall-cmd --add-port=%d/tcp"
    }
}

function M.active()
    if platform.name ~= "linux" then return nil end
    return has_ufw() and "ufw" or has_firewalld() and "firewalld" or nil
end

function M.script(name, n)
    return string.format(tools[name].script, n, n)
end

function M.offer()
    local name = M.active()
    if not name or tools[name].done() or file_lines.read_text(M.record) == never then return end
    local n      = port()
    local script = M.script(name, n)
    local text   = "sudo sh -c '" .. script .. "'"
    local function record()
        file_lines.write_text(M.record, name .. " " .. n .. "\n")
    end
    local function manual()
        deps.show_command(lang.t("firewall_manual"), text, record)
    end
    local function add()
        if not platform.which("pkexec") then return manual() end
        mp.command_native_async({ name = "subprocess", args = { "pkexec", "sh", "-c", script }, playback_only = false, capture_stdout = true, capture_stderr = true }, function(ok, result)
            if ok and result and result.status == 0 then
                record()
                return notify.show(lang.t("firewall_added", { name = name, port = n }), true)
            end
            if result and result.status == 126 then return notify.show(lang.t("firewall_skipped"), true, "warn") end
            mp.msg.error((result and result.stderr) or "")
            manual()
        end)
    end
    ui_choice.show(lang.t("firewall_title", { name = name, port = n }), "", {
        { label = lang.t("choice_yes") },
        { label = lang.t("choice_no") },
        { label = lang.t("choice_never") }
    }, 2, function(idx)
        if idx == 1 then
            add()
        elseif idx == 3 then
            file_lines.write_text(M.record, never)
        end
    end, { lang.t("firewall_why"), tools[name].shown })
end

return M
