local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local paths      = require 'src.paths'
local process    = require 'src.process'
local queue      = require 'src.queue'
local render     = require 'src.render'
local download   = require 'src.download'
local trash      = require 'src.trash'
local file_lines = require 'src.file_lines'
local theme      = require 'src.theme'
local notify     = require 'src.notify'
local lang       = require 'src.lang'
local join       = require 'src.join'

local M = {}

local can_suspend = platform.name ~= "windows"
local seq         = 0
local overlay     = mp.create_osd_overlay("ass-events")
local timer       = nil

M.exe = download.exe

local function dir()
    return utils.join_path(platform.get_state_dir(), "downloads")
end

function M.page(path)
    return paths.is_url(path) and mp.get_property("stream-open-filename") ~= path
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

local function remove_entry(d)
    for i, other in ipairs(queue.downloads) do
        if other == d then table.remove(queue.downloads, i) end
    end
    draw()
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
    local from, to = download.section(settings.mark_in, settings.mark_out)
    local d        = {
        id            = id,
        settings      = settings,
        duration      = to - from,
        exe           = download.exe(),
        url           = settings.input_file,
        from          = from,
        to            = to,
        base          = base,
        raw           = mp.get_property_native("options/ytdl-raw-options"),
        progress_file = base .. ".progress",
        pid_file      = base .. ".pid"
    }
    table.insert(queue.downloads, d)
    notify.show(lang.t("download_started", { name = settings.final_name }), true)
    if not timer then timer = mp.add_periodic_timer(0.5, poll) end
    draw()

    download.start(d, function(got, err, log)
        remove_entry(d)
        if d.cancelled then
            remove_files(id)
            return notify.show(lang.t("download_cancelled", { name = settings.final_name }), true)
        end
        if not got then return failed(d, err, log) end
        on_done(download.settings(settings, got))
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
