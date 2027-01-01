local M = {}

function M.text_len(s)
    return select(2, s:gsub("[^\128-\191]", ""))
end

function M.shorten(name, length)
    length = math.floor(length or 0)
    if length < 1 then return name end
    local dot = name:match("^%.") or ""
    local out = {}
    for char in name:sub(#dot + 1):gmatch("[^\128-\191][\128-\191]*") do
        if #out == length then break end
        out[#out + 1] = char
    end
    return dot .. table.concat(out)
end

function M.format_bytes(bytes)
    if not bytes or bytes == 0 then return "0B" end
    if bytes < 0 then return "-" .. M.format_bytes(-bytes) end
    if bytes < 1024 then return bytes .. "B" end
    if bytes < 1048576 then return string.format("%.2fKB", bytes / 1024) end
    if bytes < 1073741824 then return string.format("%.2fMB", bytes / 1048576) end
    return string.format("%.2fGB", bytes / 1073741824)
end

function M.format_fps(val)
    local s = string.format("%.3f", val)
    if s:find(".", 1, true) then s = s:gsub("0+$", ""):gsub("%.$", "") end
    return s
end

function M.format_time(seconds)
    local ms = math.floor(seconds * 1000 + 0.5)
    local h  = math.floor(ms / 3600000)
    local m  = math.floor((ms % 3600000) / 60000)
    local s  = (ms % 60000) / 1000
    return string.format("%02d:%02d:%06.3f", h, m, s)
end

function M.format_short(seconds)
    local s = math.floor((seconds or 0) + 0.5)
    if s >= 3600 then return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60) end
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

function M.format_length(seconds)
    local cs = math.floor((seconds or 0) * 100 + 0.5)
    if cs < 6000 then return string.format("%.2fs", cs / 100) end
    if cs < 360000 then return string.format("%d:%05.2f", math.floor(cs / 6000), cs % 6000 / 100) end
    return string.format("%d:%02d:%05.2f", math.floor(cs / 360000), math.floor(cs % 360000 / 6000), cs % 6000 / 100)
end

function M.format_duration(seconds)
    seconds = seconds or 0
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = math.floor(seconds % 60)
    return string.format("%02d:%02d:%02d", h, m, s)
end

return M
