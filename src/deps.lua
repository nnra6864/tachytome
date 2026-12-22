local mp        = require 'mp'
local utils     = require 'mp.utils'
local platform  = require 'src.platform'
local notify    = require 'src.notify'
local lang      = require 'src.lang'
local ui_choice = require 'src.ui_choice'
local install   = require 'src.daemon_install'

local M = {}

local packages = {
    ffmpeg = { label = "FFmpeg", winget = "Gyan.FFmpeg",   pkg = "ffmpeg" },
    ytdlp  = { label = "yt-dlp", winget = "yt-dlp.yt-dlp", pkg = "yt-dlp" }
}

local managers = {
    { exe = "pacman",  args = { "pacman", "-S", "--needed", "--noconfirm" } },
    { exe = "apt-get", args = { "apt-get", "install", "-y" } },
    { exe = "dnf",     args = { "dnf", "install", "-y" } },
    { exe = "zypper",  args = { "zypper", "--non-interactive", "install" } }
}

local function has(exe)
    return platform.which(exe)
end

local function with(args, extra)
    local out = {}
    for _, a in ipairs(args) do out[#out + 1] = a end
    out[#out + 1] = extra
    return out
end

function M.command(name)
    local p = packages[name]
    if platform.name == "windows" then
        local args = { "winget", "install", "-e", "--id", p.winget, "--accept-package-agreements", "--accept-source-agreements" }
        return { "cmd", "/c", table.concat(args, " ") }, "winget install -e --id " .. p.winget
    end
    if platform.name == "macos" then return { "brew", "install", p.pkg }, "brew install " .. p.pkg end
    for _, m in ipairs(managers) do
        if has(m.exe) then
            local args = with(m.args, p.pkg)
            local text = "sudo " .. table.concat(args, " ")
            if has("pkexec") then return { "pkexec", (table.unpack or unpack)(args) }, text end
            return nil, text
        end
    end
    return nil, nil
end

function M.find(exe)
    local ok, found = platform.which(exe)
    if ok then return (found:match("[^\r\n]+")) end
    if platform.name == "windows" then
        local link = utils.join_path(os.getenv("LOCALAPPDATA") or "", "Microsoft\\WinGet\\Links\\" .. exe .. ".exe")
        if platform.file_exists(link) then return link end
    end
    return nil
end

function M.show_command(title, text, on_copy)
    ui_choice.show(title, "", {
        { label = lang.t("choice_copy") },
        { label = lang.t("choice_close") }
    }, 2, function(idx)
        if idx ~= 1 then return end
        if on_copy then on_copy() end
        if mp.set_property("clipboard/text", text) then
            notify.show(lang.t("dep_copied"), true)
        else
            notify.show(text, true)
        end
    end, { text })
end

local function manual(name, text)
    local p = packages[name]
    if not text then return notify.show(lang.t("dep_no_manager", { name = p.label }), true, "error") end
    M.show_command(lang.t("dep_manual", { name = p.label }), text)
end

local function ask(title, lines, on_yes, on_skip, prompt)
    ui_choice.show(title, prompt or lang.t("dep_install_prompt"), {
        { label = lang.t("choice_yes") },
        { label = lang.t("choice_no") }
    }, 2, function(idx)
        if idx == 1 then return on_yes() end
        if on_skip then on_skip() end
    end, lines)
end

function M.offer_daemon(on_done, on_skip, title)
    local updater = require 'src.updater'
    updater.remote(function(from)
        ask(title or lang.t("dep_daemon_missing"), { lang.t("dep_daemon_why"), install.repo_of(from).web .. " -> " .. install.path() }, function()
            notify.show(lang.t("dep_installing", { name = "tachytome-cli" }), true)
            install.install(from, function(ok, err)
                if not ok then
                    notify.show(lang.t("dep_failed", { name = "tachytome-cli" }), true, "error")
                    mp.msg.error(err or "")
                    return on_skip and on_skip()
                end
                notify.show(lang.t("dep_installed", { name = "tachytome-cli" }), true)
                on_done()
            end)
        end, on_skip, title and "")
    end)
end

function M.offer(name, title, on_installed, on_skip)
    local p          = packages[name]
    local args, text = M.command(name)
    if not args then return manual(name, text) end
    ask(title, { text }, function()
        notify.show(lang.t("dep_installing", { name = p.label }), true)
        mp.command_native_async({ name = "subprocess", args = args, playback_only = false, capture_stdout = true, capture_stderr = true }, function(ok, result)
            if ok and result and result.status == 0 then
                notify.show(lang.t("dep_installed", { name = p.label }), true)
                if on_installed then on_installed() end
                return
            end
            if result and result.status == 126 and args[1] == "pkexec" then
                if on_skip then on_skip() end
                return
            end
            mp.msg.error((result and result.stderr) or "")
            manual(name, text)
        end)
    end, on_skip)
end

return M
