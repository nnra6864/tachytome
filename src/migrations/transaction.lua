local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local process    = require 'src.process'
local file_lines = require 'src.file_lines'

local M = {}

local own_pid      = utils.getpid()
local journal_path = utils.join_path(platform.get_state_dir(), "migration.json")
local lock_path    = utils.join_path(platform.get_state_dir(), "migration.lock")
local max_age      = 60
local files        = nil

local function claim(tmp)
    if platform.get_platform() == "windows" then return os.rename(tmp, lock_path) == true end
    local res = mp.command_native({ name = "subprocess", args = { "ln", tmp, lock_path }, playback_only = false, capture_stdout = true, capture_stderr = true })
    if res and res.status == 0 then return true end
    return not utils.file_info(lock_path) and os.rename(tmp, lock_path) == true
end

local function alive(owner)
    if type(owner) ~= "table" or owner.pid == own_pid then return false end
    local age = os.time() - (tonumber(owner.time) or 0)
    return age >= 0 and age < max_age and process.process_comm(tonumber(owner.pid)) ~= nil
end

function M.lock()
    local tmp = string.format("%s-%d", lock_path, own_pid)
    if not file_lines.write_json(tmp, { pid = own_pid, time = os.time() }) then return "failed" end
    local status = "busy"
    for _ = 1, 2 do
        if claim(tmp) then
            status = "ok"
            break
        end
        local owner = file_lines.read_json(lock_path)
        if alive(owner) then break end
        if owner then os.remove(lock_path) end
    end
    os.remove(tmp)
    return status
end

function M.unlock()
    os.remove(lock_path)
end

function M.backup(path)
    local text = file_lines.read_text(path)
    if not text then return nil end
    local bak = path .. ".bak"
    local n   = 1
    local old = file_lines.read_text(bak)
    while old and old ~= text do
        n   = n + 1
        bak = path .. ".bak" .. n
        old = file_lines.read_text(bak)
    end
    if not old and not file_lines.write_text(bak, text) then return nil end
    return bak
end

local function record(path, text)
    if not files then return true end
    local entry = nil
    for _, e in ipairs(files) do
        if e.path == path then entry = e end
    end
    if not entry then
        entry = { path = path }
        if utils.file_info(path) then
            entry.bak = M.backup(path)
            if not entry.bak then return false end
        end
        files[#files + 1] = entry
    end
    entry.before = entry.text
    entry.text   = text
    return file_lines.write_json(journal_path, files)
end

function M.write(path, lines)
    local text = #lines > 0 and table.concat(lines, "\n") .. "\n" or ""
    return record(path, text) and file_lines.write_text(file_lines.resolve(path), text)
end

function M.remove(path)
    if not utils.file_info(path) then return true end
    if files then
        if not record(path, nil) then return false end
    elseif not M.backup(path) then
        return false
    end
    local ok, err = os.remove(path)
    if not ok then mp.msg.warn("Failed to remove " .. path .. ": " .. tostring(err)) end
    return ok == true
end

local function forget()
    files = nil
    if not utils.file_info(journal_path) then return true end
    return os.remove(journal_path) == true or file_lines.write_json(journal_path, {})
end

local function restore(entry)
    local now = file_lines.read_text(entry.path)
    local old = entry.bak and file_lines.read_text(entry.bak)
    if entry.bak and not old then return true end
    local edited = now and now ~= old and now ~= entry.text and now ~= entry.before
    if edited and not M.backup(entry.path) then return false end
    if old then
        if not file_lines.write_text(file_lines.resolve(entry.path), old) then return false end
        os.remove(entry.bak)
        return true
    end
    if not now then return true end
    return os.remove(entry.path) == true
end

local function undo(list)
    local ok = true
    for i = #list, 1, -1 do ok = restore(list[i]) and ok end
    if not ok then
        files = nil
        mp.msg.error("Failed to undo the migration, trying again on the next start")
        return false
    end
    return forget()
end

function M.begin()
    files = {}
end

function M.commit()
    local list = files
    if forget() then return true end
    files = list
    return false
end

function M.rollback()
    return undo(files or {})
end

function M.interrupted()
    return utils.file_info(journal_path) ~= nil
end

function M.recover()
    local list = file_lines.read_json(journal_path)
    if type(list) ~= "table" then return true end
    return undo(list)
end

return M
