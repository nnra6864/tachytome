local utils = require 'mp.utils'

local M = {}

local cache = {}

function M.options(filter)
    if cache[filter] then return cache[filter] end
    local res  = utils.subprocess({ args = { "ffmpeg", "-hide_banner", "-h", "filter=" .. filter }, cancellable = false })
    local opts = {}
    for line in (res.stdout or ""):gmatch("[^\r\n]+") do
        local name, flags = line:match("^%s+([%w_]+)%s+<[^>]+>%s+(%S+)")
        if name then opts[name] = flags:find("T", 1, true) ~= nil end
    end
    cache[filter] = opts
    return opts
end

function M.runtime(filter, option)
    return M.options(filter)[option] == true
end

return M
