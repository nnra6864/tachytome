local mp         = require 'mp'
local utils      = require 'mp.utils'
local state      = require 'src.state'
local lang       = require 'src.lang'
local notify     = require 'src.notify'
local docs       = require 'src.docs'
local remote     = require 'src.remote'
local forge      = require 'src.forge'
local platform   = require 'src.platform'
local ver        = require 'src.version'
local updater    = require 'src.updater'
local ui_log     = require 'src.ui_log'
local view       = require 'src.view'
local file_lines = require 'src.file_lines'
local conf       = require 'src.conf'
local ui_choice  = require 'src.ui_choice'

local M = {}

local repo     = "nnra6864/tachytome"
local site     = "https://wiki.tachytome.nnstdios.com"
local hosts    = { ["github.com"] = true, ["git.nnstdios.com"] = true }
local official = remote.parse("https://github.com/" .. repo)
local inherit  = { list = true, dialog = true }
local screens  = {
    effects     = "effects.md#effects-list",
    join        = "join.md",
    cut_outs    = "cut-out.md",
    keyframes   = "effects.md#keyframes",
    effect_edit = "preset-manager.md#effect-editor",
    presets     = "preset-manager.md",
    layers      = "presets.md",
    queue       = "render-queue.md",
    configs     = "settings.md",
    devices     = "devices.md",
    settings    = "settings.md#config-editor",
    resolution  = "resolution.md#resolution-list",
    tracks      = "tracks.md#tracks-list",
    menu_edit   = "menus.md#menu-editor"
}
local targets   = nil
local used_path = utils.join_path(platform.get_state_dir(), "help_used")
local used      = nil
local picked    = false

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

local function site_url(ref, code, page, anchor)
    if ref ~= "master" and not ref:match("^%d+%.%d+%.%d+$") then return nil end
    local slug = page:gsub("%.md$", "")
    return site .. "/" .. ref .. "/" .. code .. "/" .. (slug == "index" and "" or slug .. "/") .. (anchor ~= "" and "#" .. anchor or "")
end

function M.urls(src, code, target)
    local page, anchor = target:match("^([^#]+)#?(.*)$")
    local file         = "wiki/" .. code .. "/" .. page
    local r            = src and remote.parse(src.url)
    local list         = {}
    local function add(url)
        if url then list[#list + 1] = url end
    end
    if not r then
        add(site_url(ver.current, code, page, anchor))
        add(forge.file("github", official, ver.current, "tag", file, anchor))
    else
        if src.ref and hosts[r.host] and r.path:lower() == repo then add(site_url(src.ref, code, page, anchor)) end
        for _, kind in ipairs(forge.kinds(r)) do
            if src.sha then add(forge.file(kind, r, src.sha, "commit", file, anchor)) end
        end
        for _, kind in ipairs(forge.kinds(r)) do
            if src.ref then add(forge.file(kind, r, src.ref, src.ref:match("^%d+%.%d+%.%d+$") and "tag" or "branch", file, anchor)) end
        end
    end
    add(site_url("master", code, page, anchor))
    return list
end

function M.url(src, code, target)
    return M.urls(src, code, target)[1]
end

local function opener(url)
    local os_name = platform.get_platform()
    if os_name == "windows" then return { "cmd", "/c", "start", "", url } end
    if os_name == "macos" then return { "open", url } end
    return { "xdg-open", url }
end

local function reachable(urls, i, on_done)
    if i > #urls then return on_done(urls[1]) end
    mp.command_native_async({ name = "subprocess", args = { "curl", "-fsL", "--max-time", "5", urls[i] }, playback_only = false, capture_stdout = true, capture_stderr = true }, function(ok, result)
        if ok and result and result.status == 0 then return on_done(urls[i]) end
        reachable(urls, i + 1, on_done)
    end)
end

local function browse(target, code)
    updater.source(function(src)
        reachable(M.urls(src, code, target), 1, function(url)
            mp.command_native_async({ name = "subprocess", args = opener(url), playback_only = false, detach = true }, function(ok, result)
                if ok and result and result.error_string ~= "init" then
                    notify.show(lang.t("help_opened"), true)
                else
                    notify.show(lang.t("help_open_failed", { url = url }), true, "error")
                end
            end)
        end)
    end)
end

local function view_in_mpv(target, on_close)
    local page, anchor = target:match("^([^#]+)#?(.*)$")
    local text, path   = docs.page(page)
    if not text then return notify.show(lang.t("help_missing", { page = page }), true, "warn") end
    local lines, title = docs.lines(text, anchor ~= "" and anchor or nil)
    ui_log.show(title or page, lines, path, on_close)
end

function M.undecided()
    return not picked and not conf.origin("help_viewer") and state.session.help_viewer == nil
end

local function ask(target, on_close)
    local viewers = { "browser", "mpv" }
    ui_choice.show(lang.t("help_ask"), lang.t("help_ask_later"), {
        { label = lang.t("help_ask_browser") },
        { label = lang.t("help_ask_mpv") },
        { label = lang.t("choice_cancel") }
    }, 3, function(idx)
        local viewer = viewers[idx]
        if not viewer then
            if on_close then on_close() end
            return
        end
        picked = true
        state.set("help_viewer", viewer)
        conf.write_option("help_viewer", viewer)
        M.open(target, on_close)
    end)
end

function M.open(target, on_close)
    M.used()
    if M.undecided() then return ask(target, on_close) end
    if state.opts.help_viewer == "mpv" then return view_in_mpv(target, on_close) end
    local _, _, code = docs.page(target:match("^[^#]+"))
    code = code or "en"
    browse(target, code)
    if on_close then on_close() end
end

view.help = M

return M
