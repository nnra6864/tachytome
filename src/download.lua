local mp       = require 'mp'
local utils    = require 'mp.utils'
local platform = require 'src.platform'
local cut_out  = require 'src.cut_out'
local lang     = require 'src.lang'

local M = {}

local pad_before  = 5
local pad_after   = 2
local can_suspend = platform.name ~= "windows"

function M.exe()
    local exe = mp.get_property_native("user-data/mpv/ytdl/path") or ""
    if exe ~= "" then return exe end
    return platform.find("yt-dlp")
end

function M.section(mark_in, mark_out)
    return math.max(0, mark_in - pad_before), mark_out and mark_out + pad_after
end

local function shell_quote(text)
    return '"' .. text:gsub("\\", "/"):gsub('"', '\\"') .. '"'
end

function M.command(d)
    local cmd  = { d.exe, "--no-warnings" }
    local keys = {}
    for param in pairs(d.raw or {}) do keys[#keys + 1] = param end
    table.sort(keys)
    for _, param in ipairs(keys) do
        cmd[#cmd + 1] = "--" .. param
        if d.raw[param] ~= "" or param == "proxy" then cmd[#cmd + 1] = d.raw[param] end
    end
    local tail = {
        "--no-playlist", "--fixup", "never",
        "--download-sections", string.format(d.to and "*%.3f-%.3f" or "*%.3f-inf", d.from, d.to),
        "--downloader-args", string.format("ffmpeg_o:-output_ts_offset %.3f -progress %s", d.from, shell_quote(d.progress_file)),
        "-o", d.base:gsub("%%", "%%%%") .. ".dl.%(ext)s",
        "--print", "after_move:title",
        "--print", "after_move:filepath",
        "--", (d.url:gsub("^ytdl://", ""))
    }
    for _, v in ipairs(tail) do cmd[#cmd + 1] = v end
    return cmd
end

function M.error_line(stderr)
    local last, err = nil, nil
    for line in (stderr or ""):gmatch("[^\r\n]+") do
        if line:match("%S") then last = line end
        local msg = line:match("^ERROR:%s*(.*)$")
        if msg then err = msg end
    end
    return err or last or lang.t("render_no_error")
end

local function run(args, done)
    return mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, result)
        done(result or { status = -1 })
    end)
end

local function rebase(base, file, on_done)
    local out = base .. (file:match("(%.[^%./\\]+)$") or ".mkv")
    run({ "ffprobe", "-v", "error", "-show_entries", "format=start_time", "-of", "csv=p=0", file }, function(probed)
        local start = tonumber((probed.stdout or ""):match("[%d%.%-]+")) or 0
        run({ "ffmpeg", "-v", "error", "-nostdin", "-y", "-i", file, "-map", "0", "-c", "copy", out }, function(res)
            os.remove(file)
            if res.status ~= 0 then return on_done(nil, M.error_line(res.stderr)) end
            on_done({ file = out, start = start })
        end)
    end)
end

local function wrap(args, pid_file)
    if not can_suspend or not pid_file then return args end
    local out = { "sh", "-c", 'echo $$ > "$1"; shift; exec "$@"', "tachytome", pid_file }
    for _, v in ipairs(args) do out[#out + 1] = v end
    return out
end

local function printed(stdout)
    local lines = {}
    for line in (stdout or ""):gmatch("[^\r\n]+") do
        if line:match("%S") then lines[#lines + 1] = line end
    end
    return lines[#lines], lines[#lines - 1]
end

function M.settings(settings, got)
    local out = {}
    for k, v in pairs(settings) do out[k] = v end
    out.download   = settings.input_file
    out.input_file = got.file
    out.mark_in    = settings.mark_in - got.start
    out.mark_out   = settings.mark_out and settings.mark_out - got.start
    out.cut_outs   = cut_out.moved_by(settings.cut_outs, -got.start)
    return out
end

function M.start(d, on_done)
    d.req = run(wrap(M.command(d), d.pid_file), function(result)
        os.remove(d.progress_file)
        if d.pid_file then os.remove(d.pid_file) end
        local file, title = printed(result.stdout)
        if d.cancelled then return on_done(nil) end
        if result.status ~= 0 or not file or not utils.file_info(file) then
            return on_done(nil, M.error_line(result.stderr), result.stderr)
        end
        d.rebasing = true
        rebase(d.base, file, function(got, err)
            if got then got.title = title end
            on_done(got, err)
        end)
    end)
end

return M
