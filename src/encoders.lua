local M = {}

local svt   = {}
local aom   = {}
local x26x  = { "placebo", "veryslow", "slower", "slow", "medium", "fast", "faster", "veryfast", "superfast", "ultrafast" }
local nv    = { "p7", "p6", "p5", "p4", "p3", "p2", "p1" }
local amd   = { "quality", "balanced", "speed" }
local intel = { "veryslow", "slower", "slow", "medium", "fast", "faster", "veryfast" }
for i = 0, 13 do svt[#svt + 1] = tostring(i) end
for i = 0, 6 do aom[#aom + 1] = tostring(i) end

local function append(args, list)
    for _, v in ipairs(list) do args[#args + 1] = v end
    return args
end

local function profile(args, name)
    if name then append(args, { "-profile:v", name }) end
    return args
end

local function software(codec)
    return function(q, preset)
        return { "-c:v", codec, "-preset", preset, "-crf", q }
    end
end

local function libaom(q, preset)
    return { "-c:v", "libaom-av1", "-cpu-used", preset, "-crf", q, "-b:v", "0", "-row-mt", "1" }
end

local function nvenc(codec, prof, tune)
    return function(q, preset)
        local args = profile({ "-c:v", codec, "-preset", preset }, prof)
        return append(args, { "-tune", tune, "-rc", "vbr", "-cq", q, "-b:v", "0", "-spatial-aq", "1", "-temporal-aq", "1", "-b_ref_mode", "middle", "-rc-lookahead", "32", "-multipass", "fullres" })
    end
end

local function amf(codec, prof)
    return function(q, preset)
        local args = profile({ "-c:v", codec, "-usage", "transcoding", "-quality", preset }, prof)
        return append(args, { "-rc", "cqp", "-qp_i", q, "-qp_p", q, "-preanalysis", "1" })
    end
end

local function qsv(codec, prof)
    return function(q, preset)
        local args = profile({ "-c:v", codec, "-preset", preset }, prof)
        return append(args, { "-global_quality", q, "-extbrc", "1", "-look_ahead_depth", "32" })
    end
end

M.list = {
    { name = "av1",        family = "av1",  codec = "av1",  rate = "crf",    quality = 35, min = 0, max = 63, preset = "4",        presets = svt,   pix_fmt = "yuv420p10le", odd_sizes = true,  metadata = true,  hdr10plus = false, params = { "-svtav1-params", "tune=0:scd=1" }, args = software("libsvtav1") },
    { name = "aom_av1",    family = "av1",  codec = "av1",  rate = "crf",    quality = 32, min = 0, max = 63, preset = "5",        presets = aom,   pix_fmt = "yuv420p10le", odd_sizes = true,  metadata = true,  hdr10plus = true,  params = {},                                 args = libaom },
    { name = "nv_av1",     family = "av1",  codec = "av1",  rate = "cq",     quality = 25, min = 0, max = 63, preset = "p7",       presets = nv,    pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = nvenc("av1_nvenc", nil, "hq") },
    { name = "amd_av1",    family = "av1",  codec = "av1",  rate = "cq",     quality = 25, min = 0, max = 51, preset = "quality",  presets = amd,   pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = amf("av1_amf") },
    { name = "intel_av1",  family = "av1",  codec = "av1",  rate = "global", quality = 25, min = 1, max = 51, preset = "veryslow", presets = intel, pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = qsv("av1_qsv") },
    { name = "h265",       family = "h265", codec = "hevc", rate = "crf",    quality = 20, min = 0, max = 51, preset = "slower",   presets = x26x,  pix_fmt = "yuv420p10le", odd_sizes = false, metadata = true,  hdr10plus = false, params = { "-x265-params", "aq-mode=3" },     args = software("libx265") },
    { name = "nv_h265",    family = "h265", codec = "hevc", rate = "cq",     quality = 20, min = 0, max = 51, preset = "p7",       presets = nv,    pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = nvenc("hevc_nvenc", "main10", "uhq") },
    { name = "amd_h265",   family = "h265", codec = "hevc", rate = "cq",     quality = 20, min = 0, max = 51, preset = "quality",  presets = amd,   pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = amf("hevc_amf", "main10") },
    { name = "intel_h265", family = "h265", codec = "hevc", rate = "global", quality = 20, min = 1, max = 51, preset = "veryslow", presets = intel, pix_fmt = "p010le",      odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = qsv("hevc_qsv", "main10") },
    { name = "h264",       family = "h264", codec = "h264", rate = "crf",    quality = 20, min = 0, max = 51, preset = "slower",   presets = x26x,  pix_fmt = "yuv420p",     odd_sizes = false, metadata = true,  hdr10plus = false, params = { "-x264-params", "aq-mode=3" },     args = software("libx264") },
    { name = "nv_h264",    family = "h264", codec = "h264", rate = "cq",     quality = 20, min = 0, max = 51, preset = "p7",       presets = nv,    pix_fmt = "yuv420p",     odd_sizes = true,  metadata = false, hdr10plus = false, params = {},                                 args = nvenc("h264_nvenc", "high", "hq") },
    { name = "amd_h264",   family = "h264", codec = "h264", rate = "cq",     quality = 20, min = 0, max = 51, preset = "quality",  presets = amd,   pix_fmt = "yuv420p",     odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = amf("h264_amf", "high") },
    { name = "intel_h264", family = "h264", codec = "h264", rate = "global", quality = 20, min = 1, max = 51, preset = "veryslow", presets = intel, pix_fmt = "nv12",        odd_sizes = false, metadata = false, hdr10plus = false, params = {},                                 args = qsv("h264_qsv", "high") }
}

local by_name = {}
for _, e in ipairs(M.list) do by_name[e.name] = e end

function M.find(name)
    return by_name[tostring(name):lower()]
end

function M.get(name)
    return M.find(name) or by_name.av1
end

function M.names()
    local names = {}
    for i, e in ipairs(M.list) do names[i] = e.name end
    return names
end

function M.codec_of(e)
    return e.args("0", e.preset)[2]
end

local by_codec = {}
for _, e in ipairs(M.list) do by_codec[M.codec_of(e)] = e end

function M.of_codec(codec)
    return by_codec[codec]
end

function M.clamp(e, quality)
    return math.min(e.max, math.max(e.min, tonumber(quality) or 30))
end

function M.args(e, quality, preset)
    local q    = tostring(M.clamp(e, quality))
    local args = e.args(q, tostring(preset))
    append(args, { "-pix_fmt", e.pix_fmt })
    append(args, e.params)
    if e.metadata then append(args, { "-metadata", "TACHYTOME_PRESET=" .. tostring(preset) }) end
    return args, q
end

return M
