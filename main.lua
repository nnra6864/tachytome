local mp = require 'mp'

local script_dir = mp.get_script_directory()
if script_dir then package.path = package.path .. ";" .. script_dir .. "/src/?.lua" end

local loaded = nil

local function load()
    if loaded then return loaded end

    local warnings     = require 'src.warnings'
    warnings.muted     = true
    local platform     = require 'src.platform'
    local paths        = require 'src.paths'
    local source       = require 'src.source'
    local probe        = require 'src.probe'
    require 'src.migrate'
    local state        = require 'src.state'
    local actions      = require 'src.actions'
    local menu         = require 'src.menu'
    local notify       = require 'src.notify'
    local recovery     = require 'src.recovery'
    local effects      = require 'src.effects'
    local resolution   = require 'src.resolution'
    local autocrop     = require 'src.autocrop'
    local tracks       = require 'src.tracks'
    local ui_confirm   = require 'src.ui_confirm'
    local ui_migrate   = require 'src.ui_migrate'
    local ui           = require 'src.ui'
    local lang         = require 'src.lang'
    local screenshot   = require 'src.screenshot'
    local config_apply = require 'src.config_apply'
    local queue_edit   = require 'src.queue_edit'
    local packs        = require 'src.packs'
    local welcome      = require 'src.welcome'

    local os_name = platform.name
    local trash_ok, trash_path = platform.check_trash(os_name)
    state.trash_path           = trash_path
    state.ffmpeg_ok            = platform.check_ffmpeg(os_name)

    local function check_dependencies()
        if state.ffmpeg_ok then return end

        if os_name == "linux" then
            notify.show(lang.t("ffmpeg_missing_linux"), true, "error")
            return
        end

        ui_confirm.show(lang.t("ffmpeg_missing"), lang.t("ffmpeg_install_prompt"), function()
            notify.show(lang.t("ffmpeg_installing"), true)
            local args = {}
            if os_name == "windows" then
                args = {"cmd", "/c", "winget install -e --id Gyan.FFmpeg --accept-package-agreements --accept-source-agreements"}
            elseif os_name == "macos" then
                args = {"sh", "-c", "brew install ffmpeg"}
            end
            mp.command_native_async({
                name = "subprocess",
                args = args,
                playback_only = false,
                capture_stdout = true,
                capture_stderr = true
            }, function(success, result, error)
                if result and result.status == 0 then
                    notify.show(lang.t("ffmpeg_installed"), true)
                else
                    notify.show(lang.t("ffmpeg_install_failed"), true, "error")
                    print(result and result.stderr or error)
                end
            end)
        end, function()
            notify.show(lang.t("ffmpeg_install_skip"), true, "warn")
        end)
    end

    local function reload()
        state.load()
        packs.check()
        config_apply.reapply()
        effects.reload()
        resolution.reload()
        tracks.reload()
        lang.load()
        menu.reload()
    end

    lang.on_change(menu.refresh)
    autocrop.listen("menu", menu.refresh)
    probe.listen_keyframes("menu", menu.refresh)

    warnings.muted = false
    reload()
    ui_migrate.run(reload, check_dependencies)

    local function check_orphans()
        if state.opts.output_dir ~= "" then
            recovery.check_orphan_temp_files(platform.expand_path(state.opts.output_dir))
        end
    end

    local function file_loaded()
        state.mark_in            = 0
        state.mark_out           = mp.get_property_number("duration", 0)
        state.custom_output_name = ""
        tracks.reset()

        local loaded_path = mp.get_property("path")
        if loaded_path then
            source.remember(loaded_path)
            recovery.check_orphan_temp_files(paths.source_dir(loaded_path))
            check_orphans()
            probe.probe_keyframe_interval(loaded_path, menu.refresh)
        end
        ui.file_loaded()
        menu.refresh()
        queue_edit.file_loaded()
        welcome.file_loaded()
    end

    check_orphans()

    loaded = {
        menu        = menu,
        actions     = actions,
        screenshot  = screenshot,
        file_loaded = file_loaded
    }
    return loaded
end

mp.register_event("file-loaded", function() load().file_loaded() end)

mp.add_key_binding("t", "menu", function() load().menu.open() end)
mp.add_key_binding(nil, "goto", function() local m = load() m.menu.run(m.actions.goto_prompt) end)
mp.add_key_binding(nil, "trash", function() local m = load() m.menu.run(m.actions.trash_source) end)
mp.add_key_binding(nil, "screenshot", function() load().screenshot.take() end)

mp.add_timeout(0, load)
