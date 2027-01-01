local mp    = require 'mp'
local utils = require 'mp.utils'

local M = {}

local cached_platform  = nil
local cached_state_dir = nil

function M.get_platform()
    if cached_platform then return cached_platform end
    local is_windows = package.config:sub(1,1) == '\\'
    if is_windows then
        cached_platform = "windows"
    else
        local uname = utils.subprocess({args = {"uname", "-s"}, cancellable = false})
        if uname.status == 0 and uname.stdout and uname.stdout:match("Darwin") then
            cached_platform = "macos"
        else
            cached_platform = "linux"
        end
    end
    return cached_platform
end

function M.get_state_dir()
    if cached_state_dir then return cached_state_dir end
    local platform = M.get_platform()
    local path = ""

    if platform == "windows" then
        path = os.getenv("LOCALAPPDATA") or ""
        if path == "" then path = os.getenv("APPDATA") or "" end
        if path == "" then path = (os.getenv("USERPROFILE") or "") .. "\\AppData\\Local" end
        path = utils.join_path(path, "tachytome")
    elseif platform == "macos" then
        path = utils.join_path(os.getenv("HOME") or "~", "Library/Application Support/tachytome")
    else
        path = os.getenv("XDG_STATE_HOME") or ""
        if path == "" then
            path = utils.join_path(os.getenv("HOME") or "~", ".local/state")
        end
        path = utils.join_path(path, "tachytome")
    end

    path = M.expand_path(path)
    M.ensure_dir(path)
    cached_state_dir = path
    return path
end

function M.expand_path(path)
    if not path then return "" end
    if path:match("^~") then
        local home = M.get_platform() == "windows" and os.getenv("USERPROFILE") or os.getenv("HOME")
        return path:gsub("^~", home or "~")
    end
    return path
end

function M.check_cmd(args)
    local res = utils.subprocess({args = args, cancellable = false})
    if res.status == 0 and res.stdout and res.stdout:match("%S") then
        return true, res.stdout:gsub("[\r\n]+$", "")
    end
    return false, nil
end

function M.which_args(exe, platform)
    if (platform or M.get_platform()) == "windows" then
        return {"cmd", "/c", "where", exe}
    end
    return {"sh", "-c", 'command -v "$1"', "sh", exe}
end

function M.which(exe, platform)
    return M.check_cmd(M.which_args(exe, platform))
end

function M.check_ffmpeg(platform)
    return M.which("ffmpeg", platform)
end

function M.check_trash(platform)
    if platform == "windows" or platform == "macos" then
        return true, "native"
    elseif platform == "linux" then
        if M.which("gio", platform) then return true, "gio trash" end
        if M.which("trash-put", platform) then return true, "trash-put" end
        if M.which("trash", platform) then return true, "trash" end
    end
    return false, nil
end

function M.ensure_dir(path)
    local info = utils.file_info(path)
    if info and info.is_dir then return end
    local platform = M.get_platform()
    if platform == "windows" then
        utils.subprocess({args = {"cmd", "/d", "/c", "mkdir", (path:gsub("/", "\\"))}, cancellable = false})
    else
        utils.subprocess({args = {"mkdir", "-p", path}, cancellable = false})
    end
end

function M.get_conf_dir()
    return mp.command_native({"expand-path", "~~/script-opts/tachytome"})
end

function M.file_exists(path)
    local f = io.open(path, "r")
    if not f then return false end
    f:close()
    return true
end

function M.find(exe)
    local ok, found = M.which(exe)
    if ok then return (found:match("[^\r\n]+")) end
    if M.get_platform() == "windows" then
        local link = utils.join_path(os.getenv("LOCALAPPDATA") or "", "Microsoft\\WinGet\\Links\\" .. exe .. ".exe")
        if M.file_exists(link) then return link end
    end
    return nil
end

function M.ps_quote(text)
    return "'" .. text:gsub("'", "''"):gsub("\226\128[\152-\155]", "%0%0") .. "'"
end

local function trash_args(file_path, trash_path)
    local platform = M.get_platform()
    if platform == "windows" then
        local ps_cmd = string.format("Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(%s, 'OnlyErrorDialogs', 'SendToRecycleBin')", M.ps_quote(file_path))
        return {"powershell", "-NoProfile", "-Command", ps_cmd}
    elseif platform == "macos" then
        return {"osascript", "-e", "on run argv", "-e", "set f to POSIX file (item 1 of argv) as alias", "-e", 'tell application "Finder" to delete f', "-e", "end run", file_path}
    elseif not trash_path then
        return nil
    elseif trash_path == "gio trash" then
        return {"gio", "trash", file_path}
    end
    return {trash_path, file_path}
end

local function trash_command(args)
    return {
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }
end

function M.trash_file(file_path, trash_path, callback)
    local args = file_path and trash_args(file_path, trash_path)
    if not args then
        if callback then callback(false) end
        return
    end
    mp.command_native_async(trash_command(args), function(success, result, error)
        local is_success = (result and result.status == 0)
        if callback then callback(is_success) end
    end)
end

function M.trash_file_sync(file_path, trash_path)
    local args = file_path and trash_args(file_path, trash_path)
    if not args then return false end
    local result = mp.command_native(trash_command(args))
    return result and result.status == 0 or false
end

M.name = M.get_platform()

return M
