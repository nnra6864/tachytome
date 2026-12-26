local mp        = require 'mp'
local lang      = require 'src.lang'
local live      = require 'src.daemon_devices'
local notify    = require 'src.notify'
local state     = require 'src.state'
local text_edit = require 'src.text_edit'
local ui_choice = require 'src.ui_choice'

local M = {}

local tick_every  = 0.5
local result_wait = 3
local key_guard   = 0.5

local ends = { declined = true, expired = true, lost = true, failed = true }

local run_menu = nil
local timer    = nil
local current  = nil
local ending   = nil

local function answer(yes)
    local request = current.request
    current.yes    = yes
    current.dialog = nil
    live.answer(request, yes)
    if yes then notify.show(lang.t("devices_request_waiting", { name = request.name }), true) end
end

local function show(back)
    local asked   = current
    local request = asked.request
    local lines   = {
        lang.t("devices_request_check", { name = request.name }),
        lang.t(request.incoming and "devices_request_renders" or "devices_request_there")
    }
    asked.opened       = true
    asked.was_answered = request.answered
    asked.back         = back
    asked.dialog       = ui_choice.show(lang.t(request.incoming and "devices_request_in" or "devices_request_out", { name = request.name, number = request.number }), "", {
        { label = lang.t("choice_yes") },
        { label = lang.t("choice_no") }
    }, 2, function(idx)
        if current == asked then answer(idx == 1) end
        if back then back() end
    end, lines, key_guard)
end

local function open()
    if state.ui_owner == "menu" and run_menu then return run_menu(show) end
    show()
end

local function close()
    local dialog = current.dialog
    if not dialog then return end
    current.dialog = nil
    dialog:close(current.back)
end

local function finish()
    local open_here = current.dialog ~= nil
    close()
    if current.request.incoming and (current.yes or open_here) then
        ending = { before = current.before, name = current.request.name, yes = current.yes, at = mp.get_time() }
    end
    current = nil
end

local function report()
    local last = live.host_result(ending.before)
    if not last then
        if mp.get_time() - ending.at > result_wait then ending = nil end
        return
    end
    local done = ending
    ending     = nil
    if last.ok then
        if done.yes then notify.show(lang.t("devices_paired", { name = last.name }), true) end
    elseif ends[last.error] then
        local own = last.error == "declined" and not done.yes
        notify.show(lang.t(own and "devices_request_no" or "devices_pair_" .. last.error, { name = done.name }), true, "warn")
    end
end

local function track()
    local request = live.request()
    if current and (not request or request.id ~= current.request.id) then finish() end
    if request and not current then current = { before = live.last_mark() } end
    if current then current.request = request end
end

local function tick()
    track()
    if ending then report() end
    if not current then return end
    local request = current.request
    if current.dialog and request.answered and not current.was_answered then return close() end
    if current.opened or request.answered or text_edit.typing() then return end
    if request.incoming or live.asking() then open() end
end

function M.reopen()
    track()
    if not current then return false end
    if not current.dialog then open() end
    return true
end

function M.start(run)
    run_menu = run
    if not timer then timer = mp.add_periodic_timer(tick_every, tick) end
end

return M
