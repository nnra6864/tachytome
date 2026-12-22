local mp         = require 'mp'
local migrate    = require 'src.migrate'
local file_lines = require 'src.file_lines'
local state      = require 'src.state'
local ui_choice  = require 'src.ui_choice'
local notify     = require 'src.notify'
local updater    = require 'src.updater'
local lang       = require 'src.lang'
local daemon     = require 'src.daemon'
local deps       = require 'src.deps'
local install    = require 'src.daemon_install'

local M = {}

local retry = 0.2

function M.describe(plan)
    local lines = {}
    for _, line in ipairs(plan.lines) do
        if line.list then
            local head = lang.t(line.key, { list = "", count = line.count or 0 }):gsub("[%s:,]*$", "")
            lines[#lines + 1] = head .. ":"
            for _, item in ipairs(line.list) do lines[#lines + 1] = "  " .. item end
        else
            lines[#lines + 1] = lang.t(line.key, { count = line.count or 0 })
        end
    end
    return lines
end

local function follow_latest()
    for _, step in ipairs(migrate.ran) do
        if step.follow_latest then return updater.follow_latest() end
    end
end

local function offer_daemon(on_done)
    if #migrate.ran == 0 or not install.arch() or daemon.binary() then return on_done() end
    if state.ui_owner then
        return mp.add_timeout(0.5, function() offer_daemon(on_done) end)
    end
    deps.offer_daemon(on_done, on_done, lang.t("dep_daemon_new"))
end

local function postpone(on_done)
    notify.show(lang.t("migrate_later"), true, "warn")
    on_done()
end

function M.run(on_reload, on_done)
    if migrate.state == "failed" then return postpone(on_done) end
    if migrate.state == "busy" then
        mp.add_timeout(retry, function()
            migrate.check()
            if not migrate.state and #migrate.pending == 0 then on_reload() end
            M.run(on_reload, on_done)
        end)
        return
    end

    local function elsewhere()
        migrate.finish()
        on_reload()
        notify.show(lang.t("migrate_elsewhere"), true)
        on_done()
    end

    local function run_step(i)
        if #migrate.pending > 0 and migrate.current() then return elsewhere() end
        local step = #migrate.pending > 0 and migrate.ran[i]
        if not step then
            if #migrate.pending > 0 then
                migrate.finish()
                on_reload()
            end
            follow_latest()
            return offer_daemon(on_done)
        end
        local plan = step.plan()
        if not plan then return run_step(i + 1) end

        local labels  = plan.migrate_choices or { "choice_migrate" }
        local lines   = M.describe(plan)
        local choices = {}
        for k, label in ipairs(labels) do choices[k] = { label = lang.t(label) } end
        choices[#labels + 1] = { label = lang.t("choice_skip") }
        choices[#labels + 2] = { label = lang.t("choice_later") }

        local function settle(choice)
            local status, next_i = migrate.settle(i, choice, function(fresh) return file_lines.same(M.describe(fresh), lines) end)
            if status == "busy" then return mp.add_timeout(retry, function() settle(choice) end) end
            if status == "elsewhere" then return elsewhere() end
            if status == "changed" then return run_step(i) end
            if status == "failed" then return postpone(on_done) end
            if choice then
                notify.show(lang.t(plan.done or step.done or "migrate_done"), true)
            else
                notify.show(lang.t(plan.skipped or step.skipped or "migrate_skipped"), true)
            end
            run_step(next_i)
        end

        ui_choice.show(lang.t("migrate_title", { version = step.version }), "", choices, #choices, function(idx)
            if idx < #choices then return settle(idx <= #labels and idx or nil) end
            if migrate.current() then return elsewhere() end
            postpone(on_done)
        end, lines)
    end
    run_step(1)
end

return M
