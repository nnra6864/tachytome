local migrate   = require 'src.migrate'
local ui_choice = require 'src.ui_choice'
local notify    = require 'src.notify'
local updater   = require 'src.updater'
local lang      = require 'src.lang'

local M = {}

local function describe(plan)
    local lines = {}
    for _, line in ipairs(plan.lines) do
        lines[#lines + 1] = lang.t(line.key, { list = line.list and ui_choice.join(line.list) or "", count = line.count or 0 })
    end
    return table.concat(lines, "\n")
end

local function follow_latest()
    for _, step in ipairs(migrate.ran) do
        if step.follow_latest then return updater.follow_latest() end
    end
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
            return on_done()
        end
        local labels  = entry.plan.migrate_choices or { "choice_migrate" }
        local choices = {}
        for k, label in ipairs(labels) do choices[k] = { key = tostring(k), label = lang.t(label) } end
        choices[1].alt       = "ENTER"
        choices[#labels + 1] = { key = tostring(#labels + 1), label = lang.t("choice_skip") }
        choices[#labels + 2] = { key = tostring(#labels + 2), label = lang.t("choice_later") }
        ui_choice.show(lang.t("migrate_title", { version = entry.step.version }), describe(entry.plan), choices, #choices, function(idx)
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
        end)
    end
    run_step(1)
end

return M
