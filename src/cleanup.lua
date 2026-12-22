local utils      = require 'mp.utils'
local conf       = require 'src.conf'
local file_lines = require 'src.file_lines'
local lang       = require 'src.lang'
local notify     = require 'src.notify'
local paths      = require 'src.paths'
local platform   = require 'src.platform'
local ui_choice  = require 'src.ui_choice'

local M = {}

M.record = utils.join_path(platform.get_state_dir(), "config_warnings")

local asked = nil

local function key_of(list)
    local out = {}
    for _, w in ipairs(list) do out[#out + 1] = w.fix.missing and "configs " .. w.fix.missing or w.fix.path .. " " .. w.fix.text end
    return table.concat(out, "\n")
end

local function describe(list)
    local lines = {}
    for _, w in ipairs(list) do
        local vars = {}
        for k, v in pairs(w.vars) do vars[k] = v end
        if w.fix.missing then vars.path = paths.display_path(vars.path) end
        if w.fix.path then vars.where = paths.display_path(w.fix.path) .. ":" .. w.fix.first end
        lines[#lines + 1] = lang.t(w.key, vars)
        local more = w.fix.path and w.fix.last - w.fix.first or 0
        if more > 0 then lines[#lines + 1] = "  " .. lang.t("cleanup_block", { first = w.fix.first, last = w.fix.last }) end
    end
    return lines
end

function M.offer(on_done)
    local list = conf.fixes()
    if #list == 0 then return false end
    local key = key_of(list)
    if key == asked or file_lines.read_text(M.record) == key then return false end
    asked = key
    ui_choice.show(lang.t("cleanup_title"), "", {
        { label = lang.t("choice_remove") },
        { label = lang.t("choice_keep") },
        { label = lang.t("choice_never") }
    }, 2, function(idx)
        if idx == 3 then file_lines.write_text(M.record, key) end
        if idx ~= 1 then return on_done(false) end
        if conf.remove_invalid(list) then
            notify.show(lang.t("cleanup_done"), true)
        else
            notify.show(lang.t("cleanup_failed"), true, "error")
        end
        on_done(true)
    end, describe(list))
    return true
end

return M
