local lang = require 'src.lang'

local M = {}

function M.any(report)
    return #report.losses > 0 or #(report.dropped or {}) > 0
end

local function name_of(loss)
    local name = lang.t(loss.key)
    if #loss.details > 0 then name = name .. " (" .. table.concat(loss.details, ", ") .. ")" end
    return name
end

function M.lines(report)
    local lines = {}
    if #report.losses > 0 then
        lines[1] = lang.t("loss_unsupported", { container = report.container })
        for _, loss in ipairs(report.losses) do lines[#lines + 1] = name_of(loss) end
        if #report.supported > 0 then
            lines[#lines + 1] = ""
            lines[#lines + 1] = lang.t("loss_supported")
            for _, ext in ipairs(report.supported) do lines[#lines + 1] = ext end
        end
    end
    if #(report.dropped or {}) > 0 then
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = lang.t("loss_encoder", { encoder = report.encoder })
        for _, loss in ipairs(report.dropped) do lines[#lines + 1] = name_of(loss) end
    end
    return lines
end

function M.drops_hdr10plus(report)
    for _, loss in ipairs(report.dropped or {}) do
        if loss.key == "loss_hdr10plus" then return true end
    end
    return false
end

local function flag_before(args, value)
    for i = 2, #args do
        if args[i] == value then return (args[i - 1]:gsub("^%-", "")) end
    end
end

function M.encoder_line(enc)
    local args = enc.args("q", "p")
    return string.format("%s: %s %s, %s %s", enc.name, flag_before(args, "q"):upper(), enc.quality, flag_before(args, "p"), enc.preset)
end

return M
