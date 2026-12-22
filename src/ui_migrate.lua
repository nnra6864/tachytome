local mp        = require 'mp'
local migrate   = require 'src.migrate'
local state     = require 'src.state'
local ui_choice = require 'src.ui_choice'
local notify    = require 'src.notify'
local updater   = require 'src.updater'
local lang      = require 'src.lang'
local daemon    = require 'src.daemon'
local deps      = require 'src.deps'
local install   = require 'src.daemon_install'

local M = {}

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

function M.run(on_reload, on_done)
    local function run_step(i)
        local entry = migrate.pending[i]
        if not entry then
            if #migrate.pending > 0 then
                migrate.finish()
                on_reload()
            end
            follow_latest()
            return offer_daemon(on_done)
        end
        local labels  = entry.plan.migrate_choices or { "choice_migrate" }
        local choices = {}
        for k, label in ipairs(labels) do choices[k] = { label = lang.t(label) } end
        choices[#labels + 1] = { label = lang.t("choice_skip") }
        choices[#labels + 2] = { label = lang.t("choice_later") }
        ui_choice.show(lang.t("migrate_title", { version = entry.step.version }), "", choices, #choices, function(idx)
            if idx == #choices then
                notify.show(lang.t("migrate_later"), true, "warn")
                return on_done()
            end
            if idx <= #labels then
                entry.step.apply(entry.plan, idx)
                notify.show(lang.t(entry.plan.done or entry.step.done or "migrate_done"), true)
            else
                entry.step.skip(entry.plan)
                notify.show(lang.t(entry.plan.skipped or entry.step.skipped or "migrate_skipped"), true)
            end
            run_step(i + 1)
        end, M.describe(entry.plan))
    end
    run_step(1)
end

return M
