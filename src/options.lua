local paths      = require 'src.paths'
local conf       = require 'src.conf'
local devices    = require 'src.devices'
local easing     = require 'src.easing'
local encoders   = require 'src.encoders'
local ffmpeg     = require 'src.ffmpeg'
local resolution = require 'src.resolution'
local text_edit  = require 'src.text_edit'
local menus      = require 'src.menus'
local lang       = require 'src.lang'
local docs       = require 'src.docs'
local screenshot = require 'src.screenshot'
local state      = require 'src.state'
local notify     = require 'src.notify'
local theme      = require 'src.theme'

local M = {}

M.encoders = encoders.list

function M.encoder(name)
    return encoders.get(name)
end

function M.use_encoder(name)
    local enc = encoders.get(name)
    state.set("video_encoder", name)
    state.set("quality", enc.quality)
    state.set("preset", enc.preset)
    notify.show(lang.t("encoder_recommended", { encoder = name, quality = enc.quality, preset = enc.preset }))
end

M.audio_encoders = { "copy", "opus", "aac", "mp3", "flac", "vorbis", "pcm" }

function M.encoder_names()
    return encoders.names()
end

function M.quality_label(e)
    if e.rate == "global" then return lang.t("quality_global") end
    return e.rate:upper()
end

function M.encoder_detail(e)
    if e.name == e.family then return lang.t("encoder_" .. e.family) end
    if lang.has("encoder_" .. e.name) then return lang.t("encoder_" .. e.name) end
    return lang.t("encoder_gpu", { family = e.family })
end

local inherit = {
    start_in_easing  = true,
    start_out_easing = true
}

local choices = {
    container          = paths.containers,
    screenshot_format  = screenshot.formats,
    cursor_style       = text_edit.cursor_styles,
    tracks_type        = { "audio", "video" },
    help_viewer        = { "browser", "mpv" },
    help_hint          = { "auto", "show", "hide" },
    menu_path_display  = { "full", "short", "last" },
    file_path_display  = { "absolute", "full", "short", "last" },
    stats_scope        = { "trashed", "all" },
    device_unreachable = { "next", "stop" },
    resolution_mode    = resolution.modes,
    scaler_down        = resolution.scalers,
    scaler_up          = resolution.scalers,
    flash_in_easing    = easing.names,
    flash_out_easing   = easing.names,
    start_in_easing    = easing.names,
    start_out_easing   = easing.names,
    selected_menu      = function() return menus.names() end,
    language           = function()
        local codes = { "auto" }
        for _, code in ipairs(lang.available()) do codes[#codes + 1] = code end
        return codes
    end
}

function M.choices(key)
    local list = choices[key]
    if type(list) == "function" then return list() end
    return list
end

local function is_easing(key)
    return choices[key] == easing.names
end

function M.typed(key)
    return key == "container" or key == "language" or is_easing(key)
end

M.ranges = {
    fps                         = { min = 1, max = 1000, empty = true },
    font_size                   = { min = 1 },
    small_font_size             = { min = 1 },
    glow_size                   = { min = 0 },
    glow_blur                   = { min = 0, max = 1 },
    cursor_glow_size            = { min = 0 },
    cursor_glow_blur            = { min = 0, max = 1 },
    stats_osd_time              = { min = 0 },
    flash_in_duration           = { min = 0 },
    flash_out_duration          = { min = 0 },
    start_stagger               = { min = 0 },
    start_in_duration           = { min = -1 },
    start_out_duration          = { min = -1 },
    menu_path_dir_length        = { min = 1 },
    file_path_dir_length        = { min = 1 },
    key_repeat_delay            = { min = 0 },
    key_repeat_rate             = { min = 0 },
    device_grace                = { min = 0, max = 86400 },
    screenshot_jpeg_quality     = { min = 0, max = 100 },
    screenshot_png_compression  = { min = 0, max = 9 },
    screenshot_png_filter       = { min = 0, max = 5 },
    screenshot_webp_quality     = { min = 0, max = 100 },
    screenshot_webp_compression = { min = 0, max = 6 },
    screenshot_jxl_distance     = { min = 0, max = 15 },
    screenshot_jxl_effort       = { min = 1, max = 9 }
}

M.ffmpeg_colors = { pad_color = true }

local colors = {
    text_color        = {},
    dim_text_color    = {},
    value_color       = {},
    on_color          = {},
    off_color         = {},
    flash_color       = {},
    warning_color     = {},
    error_color       = {},
    glow_color        = { alpha = true },
    cursor_color      = { empty = true },
    cursor_glow_color = { alpha = true },
    cursor_text_color = { empty = true }
}

local function hex_ok(val, alpha)
    local h = val:gsub("^#", "")
    return h:find("^%x+$") ~= nil and (#h == 6 or (alpha and #h == 8))
end

local function list_of(key)
    if key == "video_encoder" then return M.encoder_names() end
    if key == "audio_encoder" then return M.audio_encoders end
    if key == "selected_menu" or is_easing(key) then return nil end
    return M.choices(key)
end

local function contains(list, val)
    for _, item in ipairs(list) do
        if item == val then return true end
    end
    return false
end

local families = { "av1", "h265", "h264" }

function M.describe(key, encoder)
    local out = {}
    for _, line in ipairs(docs.option(key)) do out[#out + 1] = line end
    local e = M.encoder(encoder)
    if key == "video_encoder" then
        for _, family in ipairs(families) do out[#out + 1] = string.format("  %-5s %s", family, lang.t("encoder_" .. family)) end
    elseif key == "quality" then
        out[#out + 1] = lang.t("value_set", { label = e.name, value = lang.t("hint_quality", { label = M.quality_label(e), min = e.min, max = e.max, range = M.range_hint(e), recommended = e.quality }) })
    elseif key == "preset" then
        out[#out + 1] = lang.t("preset_list", { encoder = e.name, list = table.concat(e.presets, ", "), recommended = e.preset })
    end
    return out
end

function M.name(key)
    return lang.field("opt_" .. key, "name") or key
end

function M.value_name(key, val)
    if not val then return val end
    if type(conf.default(key)) == "boolean" and (val == "yes" or val == "no") then return val == "yes" and state.opts.on_text or state.opts.off_text end
    return lang.field("opt_" .. key, "values", val) or val
end

function M.shown(key, val)
    if val == "" then return "\"\"" end
    return M.value_name(key, val)
end

function M.value_text(key, val)
    local swatch = key:find("_color$") and theme.swatch(val, M.ffmpeg_colors[key] and ffmpeg.color_hex(val) or nil)
    if swatch then return swatch end
    if type(conf.default(key)) == "boolean" and (val == "yes" or val == "no") then return string.format("%s%s", theme.c(val == "yes" and "on_color" or "off_color"), theme.escape(M.shown(key, val))) end
    return string.format("%s%s", theme.c("value_color"), theme.escape(M.shown(key, val)))
end

function M.section(key)
    local id = conf.section(key)
    return id and lang.t("section_" .. id)
end

function M.range_hint(range)
    if range.max then return lang.t("hint_range", { min = range.min, max = range.max }) end
    return lang.t("hint_min", { min = range.min })
end

function M.hint(key)
    if M.ranges[key] then return M.range_hint(M.ranges[key]) end
    if is_easing(key) then return lang.t("hint_easing") end
    if key == "devices" then return lang.t("hint_devices") end
    return nil
end

function M.valid(key, val, encoder)
    val         = tostring(val)
    local range = M.ranges[key]
    if range then
        if range.empty and val == "" then return true end
        local n = tonumber(val)
        if n and n >= range.min and (not range.max or n <= range.max) then return true end
        return false, M.range_hint(range)
    end
    if is_easing(key) then
        if (inherit[key] and val == "") or easing.parse(val) then return true end
        return false, lang.t("hint_easing")
    end
    local color = colors[key]
    if color then
        if (color.empty and val == "") or hex_ok(val, color.alpha) then return true end
        return false, lang.t(color.alpha and "reason_hex_alpha" or "reason_hex")
    end
    if M.ffmpeg_colors[key] then
        if ffmpeg.color_hex(val) then return true end
        return false, lang.t("reason_ffmpeg_color")
    end
    local e = encoder and encoders.find(encoder)
    if key == "quality" and e then
        local n = tonumber(val)
        if n and n == math.floor(n) and n >= e.min and n <= e.max then return true end
        return false, lang.t("reason_encoder", { encoder = e.name, list = M.range_hint(e) })
    end
    if key == "preset" and e then
        if contains(e.presets, val) then return true end
        return false, lang.t("reason_encoder", { encoder = e.name, list = table.concat(e.presets, ", ") })
    end
    if key == "devices" then
        if select(2, devices.parse(val)) then return true end
        return false, lang.t("hint_devices")
    end
    if key == "video_encoder" and encoders.find(val) then return true end
    if key == "language" and val:match("^%a[%w_-]*$") then return true end
    local list = list_of(key)
    if not list or contains(list, val) then return true end
    if (key == "container" or key == "language") and val == "" then return true end
    return false, lang.t("reason_choices", { list = table.concat(list, ", ") })
end

function M.fallback(key, encoder)
    return M.encoder(encoder)[key]
end

conf.validate = M.valid
conf.fallback = M.fallback

return M
