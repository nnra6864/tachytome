local M = { muted = false }

local sources = {}
local order   = {}

function M.clear(source)
    sources[source] = nil
end

function M.add(source, key, vars, fix)
    if not sources[source] then
        sources[source] = {}
        local known = false
        for _, name in ipairs(order) do
            if name == source then known = true end
        end
        if not known then order[#order + 1] = source end
    end
    local list = sources[source]
    list[#list + 1] = { key = key, vars = vars, fix = fix }
end

function M.list()
    local out = {}
    for _, name in ipairs(order) do
        for _, w in ipairs(sources[name] or {}) do out[#out + 1] = w end
    end
    return out
end

return M
