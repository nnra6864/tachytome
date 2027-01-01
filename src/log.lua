local mp       = require 'mp'
local lang     = require 'src.lang'
local warnings = require 'src.warnings'

local M = {}

function M.warn(key, vars)
    mp.msg.warn(lang.t(key, vars))
end

function M.info(key, vars)
    mp.msg.info(lang.t(key, vars))
end

function M.config(source, key, vars)
    warnings.add(source, key, vars)
    if not warnings.muted then M.warn(key, vars) end
end

return M
