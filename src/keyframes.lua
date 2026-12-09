local easing = require 'src.easing'

local M = {}

local function param_key(text)
    return text:match("^{([%w_]+)}$")
end

local function parse_value(text)
    local num = tonumber(text)
    if num then return { n = num } end
    local key = param_key(text)
    if key then return { param = key } end
    return nil
end

local function parse_time(text)
    if text == "start" then return { from = "start", n = 0 } end
    if text == "end" then return { from = "end", n = 0 } end
    local from = "start"
    if text:sub(1, 1) == "-" then
        from = "end"
        text = text:sub(2)
    end
    local pct = text:match("^(.-)%%$")
    if pct and from == "start" and tonumber(pct) then return { from = "pct", n = tonumber(pct) } end
    local num = tonumber(text)
    if num and num >= 0 then return { from = from, n = num } end
    local key = param_key(text)
    if key then return { from = from, param = key } end
    return nil
end

local function parse_curve(text)
    if param_key(text) then return { param = param_key(text) } end
    if easing.parse(text) then return { name = text } end
    return nil
end

function M.tokens(text)
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    local out = {}
    local i   = 1
    while i <= #words do
        local tok = words[i]
        while tok:find("(", 1, true) and not tok:match("%)$") and i < #words do
            i   = i + 1
            tok = tok .. " " .. words[i]
        end
        out[#out + 1] = tok
        i = i + 1
    end
    return out
end

function M.is_keyframe(token)
    return token:match("^[^@]+@[^@]+$") ~= nil
end

function M.parse(text)
    local keys  = {}
    local curve = nil
    for _, tok in ipairs(M.tokens(text or "")) do
        if M.is_keyframe(tok) then
            local v, t  = tok:match("^(.-)@(.+)$")
            local value = parse_value(v)
            local at    = parse_time(t)
            if not value or not at then return nil, tok end
            if #keys > 0 then keys[#keys].curve = curve end
            keys[#keys + 1] = { value = value, at = at }
            curve = nil
        else
            if curve or #keys == 0 then return nil, tok end
            curve = parse_curve(tok)
            if not curve then return nil, tok end
        end
    end
    if curve or #keys == 0 then return nil, text end
    return keys
end

function M.check_value(text)
    return parse_value(text) ~= nil
end

function M.check_time(text)
    return parse_time(text) ~= nil
end

function M.check_curve(text)
    return parse_curve(text) ~= nil
end

function M.split(text)
    if not M.parse(text) then return nil end
    local out = {}
    for _, tok in ipairs(M.tokens(text)) do
        if M.is_keyframe(tok) then
            local v, t = tok:match("^(.-)@(.+)$")
            out[#out + 1] = { value = v, time = t }
        else
            out[#out].curve = tok
        end
    end
    return out
end

function M.join(rows)
    local parts = {}
    for i, row in ipairs(rows) do
        parts[#parts + 1] = row.value .. "@" .. row.time
        if row.curve and rows[i + 1] then parts[#parts + 1] = row.curve end
    end
    return table.concat(parts, " ")
end

function M.params(keys)
    local out = {}
    for _, k in ipairs(keys) do
        if k.value.param then out[#out + 1] = k.value.param end
        if k.at.param then out[#out + 1] = k.at.param end
        if k.curve and k.curve.param then out[#out + 1] = k.curve.param end
    end
    return out
end

function M.resolve(keys, duration, vars)
    vars = vars or {}
    local points = {}
    local prev   = 0
    for _, k in ipairs(keys) do
        local value = k.value.n
        if k.value.param then value = tonumber(vars[k.value.param]) end
        if not value then return nil, k.value.param end

        local n = k.at.n
        if k.at.param then n = tonumber(vars[k.at.param]) end
        if not n then return nil, k.at.param end
        local t = n
        if k.at.from == "end" then t = duration - n end
        if k.at.from == "pct" then t = duration * n / 100 end
        t    = math.max(prev, math.min(duration, math.max(0, t)))
        prev = t

        local fn = nil
        if k.curve then
            local name = k.curve.name
            if k.curve.param then name = vars[k.curve.param] end
            fn = easing.parse(name)
            if not fn then return nil, k.curve.param or name end
        end
        points[#points + 1] = { t = t, v = value, fn = fn }
    end
    return points
end

function M.value(points, t)
    local first = points[1]
    if t < first.t then return first.v end
    for i = #points, 1, -1 do
        local p = points[i]
        if t >= p.t then
            local nxt = points[i + 1]
            if not nxt or nxt.t <= p.t then return p.v end
            local u  = (t - p.t) / (nxt.t - p.t)
            local fn = p.fn or easing.parse("linear")
            return p.v + (nxt.v - p.v) * fn(u)
        end
    end
    return first.v
end

function M.segments(points)
    local out = {}
    for i = 1, #points - 1 do
        local a = points[i]
        local b = points[i + 1]
        if b.t > a.t then
            out[#out + 1] = {
                st   = a.t,
                d    = b.t - a.t,
                from = a.v,
                to   = b.v,
                fn   = a.fn or easing.parse("linear")
            }
        end
    end
    return out
end

return M
