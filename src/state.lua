local paths = require 'src.paths'
local conf  = require 'src.conf'

local M = {
    config = {
        output_dir                    = "",
        lossless_cut                  = false,
        video_encoder                 = "av1",
        quality                       = 35,
        fps                           = "",
        preset                        = "4",
        keyframe_interval             = "",
        resolution_enabled            = false,
        resolution                    = "auto",
        resolution_mode               = "fit",
        scaler_down                   = "lanczos",
        scaler_up                     = "lanczos",
        pad_color                     = "black",
        accurate_cut                  = true,
        audio_encoder                 = "copy",
        audio_bitrate                 = "",
        tracks                        = "",
        tracks_type                   = "audio",
        effects_enabled               = false,
        effects_presets               = "",
        space_replacement             = "_",
        suffix                        = " Remuxed",
        container                     = "mkv",
        trash_source                  = true,
        join_next                     = "after",
        screenshot_save               = false,
        screenshot_dir                = "",
        screenshot_format             = "png",
        screenshot_subtitles          = true,
        screenshot_tag_colorspace     = true,
        screenshot_high_bit_depth     = true,
        screenshot_jpeg_quality       = 90,
        screenshot_jpeg_source_chroma = true,
        screenshot_png_compression    = 7,
        screenshot_png_filter         = 5,
        screenshot_webp_lossless      = false,
        screenshot_webp_quality       = 75,
        screenshot_webp_compression   = 4,
        screenshot_jxl_distance       = 0,
        screenshot_jxl_effort         = 5,
        screenshot_avif_encoder       = "libaom-av1",
        screenshot_avif_pixfmt        = "",
        screenshot_avif_opts          = "usage=allintra,crf=0,cpu-used=8",
        screenshot_sw                 = false,
        device_grace                  = 60,
        device_unreachable            = "next",
        show_stats_screen             = true,
        show_stats_terminal           = true,
        show_stats_with_menu          = false,
        stats_osd_time                = 8,
        stats_scope                   = "trashed",
        font                          = "",
        font_size                     = 16,
        small_font_size               = 10,
        glow_size                     = 2.5,
        glow_blur                     = 0.5,
        glow_color                    = "000000FF",
        text_color                    = "FFFFFF",
        dim_text_color                = "E6E6E6",
        value_color                   = "00FFFF",
        cursor_style                  = "bar",
        cursor_color                  = "",
        cursor_glow_size              = 2.5,
        cursor_glow_blur              = 0.5,
        cursor_glow_color             = "000000FF",
        cursor_text_color             = "",
        on_text                       = "ON",
        on_color                      = "00FF00",
        off_text                      = "OFF",
        off_color                     = "FF0000",
        flash_color                   = "00FFFF",
        warning_color                 = "FFFF00",
        error_color                   = "FF0000",
        flash_in_duration             = 0.1,
        flash_in_easing               = "ease_out_expo",
        flash_out_duration            = 0.5,
        flash_out_easing              = "ease_out_cubic",
        start_stagger                 = 0.03,
        start_in_duration             = 0.25,
        start_in_easing               = "ease_out_sine",
        start_out_duration            = 0.75,
        start_out_easing              = "ease_out_cubic",
        menu_path_separator           = "/",
        menu_path_display             = "short",
        menu_path_dir_length          = 3,
        file_path_display             = "short",
        file_path_dir_length          = 3,
        layer_preview                 = true,
        key_hints                     = true,
        help_viewer                   = "browser",
        help_hint                     = "auto",
        key_repeat_delay              = 250,
        key_repeat_rate               = 25,
        tips                          = true,
        selected_menu                 = "default",
        language                      = "auto",
        version                       = "latest",
        update_check                  = false
    },
    session            = {},
    opts               = {},
    custom_output_name = "",
    effects            = {},
    mark_in            = 0,
    mark_out           = 0,
    cut_outs           = {},
    cut_from           = nil,
    trash_path         = nil,
    ffmpeg_ok          = false,
    path_history       = {},
    ui_owner           = nil
}

local exclusive = {
    lossless_cut       = { "accurate_cut", "effects_enabled", "resolution_enabled" },
    accurate_cut       = { "lossless_cut" },
    effects_enabled    = { "lossless_cut" },
    resolution_enabled = { "lossless_cut" }
}

local tracked = setmetatable({}, { __mode = "k" })

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function refresh()
    for k in pairs(M.opts) do M.opts[k] = nil end
    for k, v in pairs(M.config) do M.opts[k] = v end
    for k, v in pairs(M.session) do M.opts[k] = v end
end

local function put(key, val)
    if val == M.config[key] then
        M.session[key] = nil
    else
        M.session[key] = val
    end
    M.opts[key] = val
end

function M.get(key)
    return M.opts[key]
end

function M.set(key, val)
    put(key, val)
    local changed = {}
    if val == true then
        for _, other in ipairs(exclusive[key] or {}) do
            if M.opts[other] then
                put(other, false)
                changed[#changed + 1] = other
            end
        end
    end
    return changed
end

function M.override(key, val)
    put(key, val)
end

function M.clear(key)
    M.session[key] = nil
    M.opts[key]    = M.config[key]
end

function M.normalize()
    if M.opts.effects_enabled or M.opts.resolution_enabled then put("lossless_cut", false) end
end

function M.track(values)
    tracked[values] = true
    return values
end

function M.snapshot()
    return M.track(copy(M.session))
end

function M.uses(key, rewrite)
    local function hit(val) return val ~= nil and rewrite(val) ~= val end
    collectgarbage()
    if hit(M.opts[key]) then return true end
    for values in pairs(tracked) do
        if hit(values[key] or M.config[key]) then return true end
    end
    return false
end

function M.rewrite(key, rewrite)
    local lists = { M.config, M.session, M.opts }
    for values in pairs(tracked) do lists[#lists + 1] = values end
    for _, values in ipairs(lists) do
        if values[key] then values[key] = rewrite(values[key]) end
    end
end

function M.restore(snap)
    M.session = copy(snap)
    refresh()
end

function M.load()
    conf.read_options(M.config)
    M.session = {}
    refresh()
    M.normalize()
end

paths.style = function() return M.opts.file_path_display, M.opts.file_path_dir_length end

M.load()
M.path_history = paths.read_history()

return M
