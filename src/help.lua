local mp         = require 'mp'
local utils      = require 'mp.utils'
local state      = require 'src.state'
local lang       = require 'src.lang'
local notify     = require 'src.notify'
local docs       = require 'src.docs'
local remote     = require 'src.remote'
local platform   = require 'src.platform'
local ver        = require 'src.version'
local updater    = require 'src.updater'
local ui_log     = require 'src.ui_log'
local view       = require 'src.view'
local file_lines = require 'src.file_lines'

local M = {}

local repo    = "nnra6864/tachytome"
local inherit = { list = true, dialog = true }
local screens = {
    effects     = "effects.md#effects-list",
    keyframes   = "effects.md#keyframes",
    effect_edit = "preset-manager.md#effect-editor",
    presets     = "preset-manager.md",
    layers      = "presets.md",
    queue       = "render-queue.md",
    configs     = "settings.md",
    settings    = "settings.md#config-editor",
    resolution  = "resolution.md#resolution-list",
    tracks      = "tracks.md#tracks-list",
    menu_edit   = "menus.md#menu-editor"
}
local targets   = nil
local used_path = utils.join_path(platform.get_state_dir(), "help_used")
local used      = nil

function M.used()
    if used == nil then used = platform.file_exists(used_path) end
    if not used then
        used = true
        file_lines.write_text(used_path, "")
    end
end

function M.hint()
    local mode = state.opts.help_hint
    if mode == "show" then return true end
    if mode == "hide" then return false end
    if used == nil then used = platform.file_exists(used_path) end
    return not used
end

function M.screen(stack)
    for i = #stack, 1, -1 do
        local v = stack[i]
        if v.help ~= nil then return v.help or nil end
        if screens[v.owner] then return screens[v.owner] end
        if not inherit[v.owner] then return nil end
    end
    return nil
end

function M.action(name)
    if not targets then targets = docs.actions(docs.page("menus.md") or "") end
    return targets[name] or "menus.md#actions"
end

function M.submenu(name)
    M.action(name)
    return targets[name] or "menu.md#" .. docs.slug(name)
end

function M.url(src, code, target)
    local page, anchor = target:match("^([^#]+)#?(.*)$")
    local file         = "/wiki/" .. code .. "/" .. page .. (anchor ~= "" and "#" .. anchor or "")
    local r            = src and remote.parse(src.url)
    if not r then return "https://github.com/" .. repo .. "/blob/" .. ver.current .. file end
    if r.host == "github.com" then return r.web .. "/blob/" .. src.sha .. file end
    if r.host:find("gitlab", 1, true) then return r.web .. "/-/blob/" .. src.sha .. file end
    return r.web .. "/src/commit/" .. src.sha .. file
end

local function opener(url)
    local os_name = platform.get_platform()
    if os_name == "windows" then return { "cmd", "/c", "start", "", url } end
    if os_name == "macos" then return { "open", url } end
    return { "xdg-open", url }
end

local function browse(target, code)
    updater.source(function(src)
        local url = M.url(src, code, target)
        mp.command_native_async({ name = "subprocess", args = opener(url), playback_only = false, detach = true }, function(ok, result)
            if ok and result and result.error_string ~= "init" then
                notify.show(lang.t("help_opened"), true)
            else
                notify.show(lang.t("help_open_failed", { url = url }), true, "error")
            end
        end)
    end)
end

local function view_in_mpv(target, code, on_close)
    local page, anchor = target:match("^([^#]+)#?(.*)$")
    local text, path   = docs.page(page)
    if not text then return notify.show(lang.t("help_missing", { page = page }), true, "warn") end
    local lines, title = docs.lines(text, code == "en" and anchor ~= "" and anchor or nil)
    ui_log.show(title or page, lines, path, on_close)
end

function M.open(target, on_close)
    M.used()
    local _, _, code = docs.page(target:match("^[^#]+"))
    code = code or "en"
    if state.opts.help_viewer == "mpv" then return view_in_mpv(target, code, on_close) end
    browse(target, code)
    if on_close then on_close() end
end

view.help = M

return M
