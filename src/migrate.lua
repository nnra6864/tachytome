local mp         = require 'mp'
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local conf       = require 'src.conf'
local version    = require 'src.version'
local tx         = require 'src.migrations.transaction'

local M = {
    pending = {},
    ran     = {},
    state   = nil
}

conf.hold = true

local steps = {
    require 'src.migrations.2_0_0',
    require 'src.migrations.3_0_0'
}

local version_path = utils.join_path(platform.get_state_dir(), "version")

local function read_version()
    local f = io.open(version_path, "r")
    if not f then return nil end
    local val = (f:read("*l") or ""):match("^%s*(.-)%s*$")
    f:close()
    if val == "" then return nil end
    return val
end

function M.current()
    return read_version() == version.current
end

function M.finish()
    conf.hold = false
    if not M.current() then file_lines.write_text(version_path, version.current .. "\n") end
end

local function scan()
    local stored = read_version()
    local due    = false
    for _, step in ipairs(steps) do
        if stored then
            due = version.compare(step.version, stored) > 0 and version.compare(step.version, version.current) <= 0
        elseif not due then
            due = step.detect()
        end
        if due then
            step.prepare()
            M.ran[#M.ran + 1] = step
            if step.plan() then M.pending[#M.pending + 1] = step end
        end
    end
    if #M.pending == 0 then M.finish() end
end

function M.check()
    conf.hold = true
    M.pending = {}
    M.ran     = {}
    M.state   = nil
    if M.current() then return M.finish() end

    local locked = tx.lock()
    if locked == "busy" then
        M.state = "busy"
        return
    end
    if tx.recover() then
        scan()
    else
        M.state = "failed"
    end
    if locked == "ok" then tx.unlock() end
end

local function asks(step)
    for _, s in ipairs(M.pending) do
        if s == step then return true end
    end
    return false
end

local function run(i, plan, choice)
    local step = M.ran[i]
    if not choice then return step.skip(plan) and i + 1 end
    if not step.apply(plan, choice) then return nil end
    i = i + 1
    while M.ran[i] and not asks(M.ran[i]) do
        local follow = M.ran[i].plan()
        if follow and not M.ran[i].apply(follow) then return nil end
        i = i + 1
    end
    return i
end

local function settle(i, choice, agreed)
    if not tx.recover() then return "failed" end
    if M.current() then return "elsewhere" end
    local plan = M.ran[i].plan()
    if not plan or not agreed(plan) then return "changed" end
    tx.begin()
    local ok, next_i = pcall(run, i, plan, choice)
    if ok and next_i and tx.commit() then return "done", next_i end
    if not ok then mp.msg.error(next_i) end
    tx.rollback()
    return "failed"
end

function M.settle(i, choice, agreed)
    local locked = tx.lock()
    if locked ~= "ok" then return locked end
    local ok, status, next_i = pcall(settle, i, choice, agreed)
    tx.unlock()
    if ok then return status, next_i end
    mp.msg.error(status)
    return "failed"
end

M.check()

return M
