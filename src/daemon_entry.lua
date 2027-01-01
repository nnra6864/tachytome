local paths   = require 'src.paths'
local source  = require 'src.source'
local extract = require 'src.extract'

local M = {}

local function header_lines(text)
    local lines = {}
    for line in (text or ""):gmatch("[^\r\n]+") do lines[#lines + 1] = line end
    return lines
end

local function is_url(path)
    return path:lower():match("^https?://") ~= nil
end

local function encoder_of(args)
    for i = 2, #args do
        if args[i - 1] == "-c:v" then return args[i] ~= "copy" and args[i] or nil end
    end
end

local function uses(args, filter)
    for _, v in ipairs(args) do
        if type(v) == "string" and v:find(filter, 1, true) then return true end
    end
    return false
end

function M.needs(args)
    local needs = { encoder = encoder_of(args), features = {} }
    if uses(args, "setts=") then needs.features[1] = "setts" end
    if uses(args, "noise=amount=0:drop=") then needs.features[#needs.features + 1] = "drop" end
    return needs
end

function M.finish(settings, duration)
    local sources = {}
    for i, clip in ipairs(settings.joined or {}) do
        sources[i] = { path = paths.absolute(clip.path), size = clip.size, mtime = clip.mtime, duration = clip.duration }
    end
    if not settings.joined then
        local path = settings.download or settings.input_file
        sources[1] = { path = paths.absolute(path), size = math.floor(tonumber(settings.input_size) or 0), duration = settings.input_duration }
    end
    return {
        output        = paths.absolute(settings.output_file),
        trash         = settings.trash_path,
        trash_sources = settings.trash_source and true or false,
        sources       = sources,
        duration      = duration
    }
end

function M.of(job)
    local runtime  = job.runtime
    local settings = job.settings
    local args     = {}
    local headers  = nil
    for i, v in ipairs(runtime.args) do args[i] = v end
    for i = 2, #args do
        if args[i - 1] == "-headers" then
            headers = args[i]
            args[i] = "{headers}"
        end
    end
    local input_file = paths.absolute(source.file(settings.input_file))
    for i = 2, #args do
        if args[i - 1] == "-i" and args[i]:sub(1, 5) ~= "data:" then args[i] = "{input}" end
    end
    args[runtime.output_arg_index] = "{output}"

    local input = { path = input_file }
    if is_url(input_file) then input = { url = input_file, headers = header_lines(headers) } end

    local kept = {}
    for k, v in pairs(settings) do kept[k] = v end
    kept.total_frames = runtime.total_frames
    kept.length       = settings.cut_outs and runtime.duration or nil
    kept.extract      = input.path and extract.report(settings.input_file, runtime.losses, tonumber(settings.input_duration)) or nil

    return {
        args     = args,
        input    = input,
        temp     = runtime.temp_file,
        needs    = M.needs(args),
        device   = settings.device,
        reads    = input.path and paths.key(input.path),
        writes   = settings.output_file and paths.key(settings.output_file),
        can_cut  = kept.extract and true or nil,
        cut_ext  = kept.extract and extract.ext(kept.extract),
        finish   = settings.output_file and M.finish(settings, runtime.duration),
        settings = kept
    }
end

return M
