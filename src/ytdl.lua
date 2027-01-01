local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local paths      = require 'src.paths'
local process    = require 'src.process'
local queue      = require 'src.queue'
local render     = require 'src.render'
local trash      = require 'src.trash'
local file_lines = require 'src.file_lines'
local theme      = require 'src.theme'
local notify     = require 'src.notify'
local lang       = require 'src.lang'
local deps       = require 'src.deps'
local join       = require 'src.join'
local cut_out    = require 'src.cut_out'

local M = {}

local pad_before  = 5
local pad_after   = 2
local can_suspend = platform.name ~= "windows"
local seq         = 0
local overlay     = mp.create_osd_overlay("ass-events")
local timer       = nil

local function dir()
    return utils.join_path(platform.get_state_dir(), "downloads")
end

function M.page(path)
    return paths.is_url(path) and mp.get_property("stream-open-filename") ~= path
end

function M.exe()
    local exe = mp.get_property_native("user-data/mpv/ytdl/path") or ""
    if exe ~= "" then return exe end
    return deps.find("yt-dlp")
end

function M.section(mark_in, mark_out)
    return math.max(0, mark_in - pad_before), mark_out + pad_after
end

local function shell_quote(text)
    return '"' .. text:gsub("\\", "/"):gsub('"', '\\"') .. '"'
end

function M.command(exe, url, from, to, base, progress, raw)
    local cmd  = { exe, "--no-warnings" }
    local keys = {}
    for param in pairs(raw or {}) do keys[#keys + 1] = param end
    table.sort(keys)
    for _, param in ipairs(keys) do
        cmd[#cmd + 1] = "--" .. param
        if raw[param] ~= "" or param == "proxy" then cmd[#cmd + 1] = raw[param] end
    end
    local tail = {
        "--no-playlist", "--fixup", "never",
        "--download-sections", string.format("*%.3f-%.3f", from, to),
        "--downloader-args", string.format("ffmpeg_o:-output_ts_offset %.3f -progress %s", from, shell_quote(progress)),
        "-o", base:gsub("%%", "%%%%") .. ".dl.%(ext)s",
        "--print", "after_move:filepath",
        "--", (url:gsub("^ytdl://", ""))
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

local function remove_files(id)
    local folder = dir()
    for _, name in ipairs(utils.readdir(folder, "files") or {}) do
        if name:sub(1, #id + 1) == id .. "." then os.remove(utils.join_path(folder, name)) end
    end
end

local function draw()
    if #queue.downloads == 0 then
        overlay:remove()
        if timer then timer:kill(); timer = nil end
        return
    end
    local lines = {}
    for _, d in ipairs(queue.downloads) do
        local name = d.settings.final_name:match("^(.*)%.[^%.]+$") or d.settings.final_name
        lines[#lines + 1] = lang.t("download_progress", { name = theme.escape(name), progress = theme.escape(M.progress_text(d)) })
    end
    overlay.data = string.format("%s%s%s%s%s", theme.align(9), theme.f(true), theme.a("66"), queue.is_rendering and "\\N" or "", table.concat(lines, "\\N"))
    overlay:update()
end

function M.progress_text(d)
    return render.progress_text(d) or lang.t("queue_progress", { percent = 0 })
end

local function poll()
    for _, d in ipairs(queue.downloads) do
        local f = io.open(d.progress_file, "rb")
        if f then
            local size = f:seek("end")
            if size and size > 0 then
                f:seek("set", math.max(0, size - 2048))
                local percent, eta = render.read_progress(f:read("*all"), { duration = d.duration })
                if percent then d.percent, d.eta = percent, eta end
            end
            f:close()
        end
    end
    draw()
end

local function run(args, done)
    mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, result)
        done(result or { status = -1 })
    end)
end

local function remove_entry(d)
    for i, other in ipairs(queue.downloads) do
        if other == d then table.remove(queue.downloads, i) end
    end
    draw()
end

local function rebase(d, file, on_done)
    local base = utils.join_path(dir(), d.id)
    local out  = base .. (file:match("(%.[^%./\\]+)$") or ".mkv")
    run({ "ffprobe", "-v", "error", "-show_entries", "format=start_time", "-of", "csv=p=0", file }, function(probed)
        local start = tonumber((probed.stdout or ""):match("[%d%.%-]+")) or 0
        run({ "ffmpeg", "-v", "error", "-nostdin", "-y", "-i", file, "-map", "0", "-c", "copy", out }, function(res)
            os.remove(file)
            if res.status ~= 0 then return on_done(nil, M.error_line(res.stderr)) end
            on_done(out, start)
        end)
    end)
end

local function failed(d, err, log)
    remove_files(d.id)
    notify.show(lang.t("download_failed", { name = d.settings.final_name, error = err }), true, "error")
    if log and log ~= "" then mp.msg.error(log) end
end

function M.cancel(d)
    if d.cancelled then return end
    d.cancelled = true
    local f   = io.open(d.pid_file, "r")
    local pid = f and tonumber(f:read("*l"))
    if f then f:close() end
    if pid and can_suspend and not d.rebasing then return process.signal_pid(pid, "INT") end
    if d.req and not d.rebasing then mp.abort_async_command(d.req) end
end

function M.start(settings, on_done)
    platform.ensure_dir(dir())
    seq = seq + 1
    local id       = string.format("%d-%d-%d", queue.own_pid, process.instance, seq)
    local base     = utils.join_path(dir(), id)
    local from, to = M.section(settings.mark_in, settings.mark_out)
    local d        = {
        id            = id,
        settings      = settings,
        duration      = to - from,
        progress_file = base .. ".progress",
        pid_file      = base .. ".pid"
    }
    local args = M.command(M.exe(), settings.input_file, from, to, base, d.progress_file, mp.get_property_native("options/ytdl-raw-options"))
    if can_suspend then
        local wrapped = { "sh", "-c", 'echo $$ > "$1"; shift; exec "$@"', "tachytome", d.pid_file }
        for _, v in ipairs(args) do wrapped[#wrapped + 1] = v end
        args = wrapped
    end
    table.insert(queue.downloads, d)
    notify.show(lang.t("download_started", { name = settings.final_name }), true)
    if not timer then timer = mp.add_periodic_timer(0.5, poll) end
    draw()

    d.req = mp.command_native_async({
        name           = "subprocess",
        args           = args,
        playback_only  = false,
        capture_stdout = true,
        capture_stderr = true
    }, function(_, result)
        result = result or { status = -1 }
        os.remove(d.progress_file)
        os.remove(d.pid_file)
        local file = nil
        for line in (result.stdout or ""):gmatch("[^\r\n]+") do
            if line:match("%S") then file = line end
        end
        if d.cancelled then
            remove_entry(d)
            remove_files(id)
            return notify.show(lang.t("download_cancelled", { name = settings.final_name }), true)
        end
        if result.status ~= 0 or not file or not utils.file_info(file) then
            remove_entry(d)
            return failed(d, M.error_line(result.stderr), result.stderr)
        end
        d.rebasing = true
        rebase(d, file, function(out, start)
            remove_entry(d)
            if d.cancelled then
                remove_files(id)
                return notify.show(lang.t("download_cancelled", { name = settings.final_name }), true)
            end
            if not out then return failed(d, start) end
            local s = {}
            for k, v in pairs(settings) do s[k] = v end
            s.download   = settings.input_file
            s.input_file = out
            s.mark_in    = settings.mark_in - start
            s.mark_out   = settings.mark_out - start
            s.cut_outs   = cut_out.moved_by(settings.cut_outs, -start)
            on_done(s)
        end)
    end)
end

local function set_aside()
    local pids, texts = {}, {}
    local state_dir   = platform.get_state_dir()
    local function add(path)
        if utils.file_info(path) then texts[#texts + 1] = file_lines.read_text(path) or false end
    end
    add(utils.join_path(utils.join_path(state_dir, "daemon"), "queue.json.bad"))
    for _, name in ipairs(utils.readdir(state_dir, "files") or {}) do
        local pid = tonumber(name:match("^queue%-(%d+)%.json%.bad$"))
        if pid then
            pids[pid] = true
            add(utils.join_path(state_dir, name))
        end
    end
    return function(pid, name)
        if pids[pid] then return true end
        for _, text in ipairs(texts) do
            if not text or text:find(name, 1, true) then return true end
        end
        return false
    end
end

local function clean_dir(folder)
    local files = utils.readdir(folder, "files")
    if not files or #files == 0 then return end
    local alive = {}
    local aside = set_aside()
    for _, name in ipairs(files) do
        local pid = tonumber(name:match("^(%d+)%-"))
        if pid and pid ~= queue.own_pid then
            if alive[pid] == nil then alive[pid] = process.mpv_alive(pid) end
            local path = utils.join_path(folder, name)
            if not alive[pid] and not aside(pid, name) and not trash.in_use(path) then os.remove(path) end
        end
    end
end

function M.clean()
    clean_dir(dir())
    clean_dir(join.dir())
end

return M
