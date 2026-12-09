local easing      = require 'src.easing'
local keyframes   = require 'src.keyframes'
local filter_opts = require 'src.filter_opts'
local lang        = require 'src.lang'

local M = {}

M.kinds = {
    { key = "video",       atom = true, args = { { type = "text", name = "raw" } } },
    { key = "audio",       atom = true, args = { { type = "text", name = "raw" } } },
    { key = "fade",        atom = true, timed = true, args = { { type = "easing", optional = true } } },
    { key = "vfade",       atom = true, timed = true, args = { { type = "easing", optional = true } } },
    { key = "afade",       atom = true, timed = true, args = { { type = "easing", optional = true } } },
    { key = "ramp",        atom = true, timed = true, args = { { type = "number", name = "from", init = "0" }, { type = "number", name = "to", init = "20" }, { type = "number", name = "angle", optional = true, default = "0" }, { type = "easing", optional = true } } },
    { key = "blur",        atom = true, args = { { type = "number", name = "amount", init = "10" }, { type = "number", name = "angle", optional = true, default = "0" } } },
    { key = "tmix",        atom = true, args = { { type = "frames", init = "3" } } },
    { key = "vanimate",    atom = true, timed = true, args = { { type = "word", name = "filter" }, { type = "word", name = "option" }, { type = "number", name = "from", init = "0" }, { type = "number", name = "to", init = "1" }, { type = "easing", optional = true } } },
    { key = "aanimate",    atom = true, timed = true, args = { { type = "word", name = "filter" }, { type = "word", name = "option" }, { type = "number", name = "from", init = "0" }, { type = "number", name = "to", init = "1" }, { type = "easing", optional = true } } },
    { key = "tracks",      args = { { type = "tracks" } } },
    { key = "anchor",      args = { { type = "anchor", init = "end" } } },
    { key = "duration",    args = { { type = "duration" } } },
    { key = "param",       args = { { type = "word", name = "key" }, { type = "text", name = "default" } } },
    { key = "param_label", args = { { type = "param" }, { type = "text", name = "label" } } },
    { key = "label",       args = { { type = "text", name = "title" } } }
}

local by_key = {}
for _, k in ipairs(M.kinds) do by_key[k.key] = k end

local function keys_arg(init)
    return { type = "keyframes", init = init }
end

local fade_keys = keys_arg("0@start 1@0.5 1@-0.5 0@end")
local angle_arg = { type = "number", name = "angle", optional = true, default = "0" }

local keyed = {
    fade     = { keyframes = 1, args = { fade_keys } },
    vfade    = { keyframes = 1, args = { fade_keys } },
    afade    = { keyframes = 1, args = { fade_keys } },
    ramp     = { keyframes = 1, args = { keys_arg("20@start 0@0.5"), angle_arg } },
    vanimate = { keyframes = 3, args = { by_key.vanimate.args[1], by_key.vanimate.args[2], keys_arg("0@start 1@end") } },
    aanimate = { keyframes = 3, args = { by_key.aanimate.args[1], by_key.aanimate.args[2], keys_arg("0@start 1@end") } }
}

local keyed_kinds = {}
for key, spec in pairs(keyed) do
    keyed_kinds[key] = { key = key, atom = true, keyframes = spec.keyframes, args = spec.args }
end

M.add_kinds = {}
for _, k in ipairs(M.kinds) do M.add_kinds[#M.add_kinds + 1] = keyed_kinds[k.key] or k end

local function split_keyed(kind, rest)
    local spec   = keyed_kinds[kind.key]
    local tokens = keyframes.tokens(rest)
    local first  = spec.keyframes
    if not tokens[first] or not keyframes.is_keyframe(tokens[first]) then return nil end
    local last = first
    for i = first, #tokens do
        if keyframes.is_keyframe(tokens[i]) then last = i end
    end
    local args = {}
    for i = 1, first - 1 do args[i] = tokens[i] end
    args[first] = table.concat(tokens, " ", first, last)
    for i = last + 1, #tokens do args[#args + 1] = tokens[i] end
    return spec, args
end

local builtin_vars = { d = true, st = true, duration = true }
local audio_kinds  = { fade = true, afade = true, aanimate = true, audio = true }

function M.kind(key)
    return by_key[key]
end

function M.add_kind(key)
    return keyed_kinds[key] or by_key[key]
end

function M.valid_name(name)
    return name:match("^[^%s/=#,\"]+$") ~= nil
end

function M.join_parens(words, first)
    local out = words[first]
    if not out then return nil, first end
    local i = first
    while out:find("(", 1, true) and not out:match("%)$") and i < #words do
        i   = i + 1
        out = out .. " " .. words[i]
    end
    return out, i
end

function M.arg_list(words, first, max)
    local args = {}
    local i    = first
    while i <= #words and #args < max do
        local val
        val, i = M.join_parens(words, i)
        args[#args + 1] = val
        i = i + 1
    end
    return args
end

function M.keyed(text)
    local kind = M.split(text)
    return kind ~= nil and kind.keyframes ~= nil
end

function M.split(text)
    local head = text:match("^(%S+)")
    local kind = head and by_key[head]
    if not kind then return nil end
    local rest = text:match("^%S+%s+(.-)%s*$") or ""
    if keyed_kinds[kind.key] then
        local spec, args = split_keyed(kind, rest)
        if spec then return spec, args end
    end
    local tag  = kind.key == "param_label" and rest:match("^(%[[^%]]+%])%s+")
    local args = {}
    if tag then rest = rest:sub(#rest:match("^%[[^%]]+%]%s+") + 1) end
    local last = kind.args[#kind.args]
    if last.type == "text" or last.type == "tracks" then
        local words = {}
        for w in rest:gmatch("%S+") do words[#words + 1] = w end
        local fixed = #kind.args - 1
        for i = 1, fixed do args[i] = words[i] end
        local tail = rest
        for _ = 1, fixed do tail = tail:match("^%S+%s*(.*)$") or "" end
        if tail ~= "" then args[#kind.args] = tag and tag .. " " .. tail or tail end
    elseif kind.args[1].type == "easing" then
        if rest ~= "" then args[1] = rest end
    else
        local words = {}
        for w in rest:gmatch("%S+") do words[#words + 1] = w end
        args = M.arg_list(words, 1, #kind.args)
    end
    return kind, args
end

function M.format(kind, args)
    local parts = { kind.key }
    local count = 0
    local tag   = kind.key == "param_label" and args[2] and args[2]:match("^(%[[^%]]+%])%s+")
    if tag then
        parts[2] = tag
        args     = { args[1], args[2]:sub(#args[2]:match("^%[[^%]]+%]%s+") + 1) }
    end
    for i, a in ipairs(kind.args) do
        if args[i] and args[i] ~= "" then count = i end
        if not a.optional and not args[i] then count = math.max(count, i) end
    end
    for i = 1, count do
        local val = args[i]
        if not val or val == "" then val = kind.args[i].default or "" end
        parts[#parts + 1] = val
    end
    return table.concat(parts, " ")
end

local function segments(text)
    local out   = {}
    local depth = 0
    local quote = false
    local first = 1
    for i = 1, #text do
        local c = text:sub(i, i)
        if c == "'" then
            quote = not quote
        elseif not quote and c == "[" then
            depth = depth + 1
        elseif not quote and c == "]" then
            depth = math.max(0, depth - 1)
        elseif not quote and depth == 0 and (c == "," or c == ";") then
            out[#out + 1] = { first = first, last = i - 1 }
            first = i + 1
        end
    end
    out[#out + 1] = { first = first, last = #text }
    return out
end

function M.raw_keys(text)
    local found = {}
    for n, seg in ipairs(segments(text)) do
        local part = text:sub(seg.first, seg.last)
        local base = seg.first - 1
        local lead, filter, id, args = part:match("^(%s*)([%w_]+)@?([%w_]*)=()")
        if filter then
            for at, option, keys, stop in part:gmatch("()([%w_]+)=%[([^%]]*@[^%]]*)%]()") do
                if at == args or part:sub(at - 1, at - 1) == ":" then
                    found[#found + 1] = {
                        segment  = n,
                        filter   = filter,
                        id       = id ~= "" and id or nil,
                        option   = option,
                        keys     = keys,
                        name_end = base + #lead + #filter,
                        first    = base + at + #option + 1,
                        last     = base + stop - 1
                    }
                end
            end
        end
    end
    local total = 0
    for _ in text:gmatch("%[[^%]]*@[^%]]*%]") do total = total + 1 end
    return found, total == #found
end

function M.check_raw(text)
    local found, all = M.raw_keys(text)
    if not all then return false end
    for _, f in ipairs(found) do
        if not keyframes.parse(f.keys) or not filter_opts.runtime(f.filter, f.option) then return false end
    end
    return true
end

local function has_var(value)
    return value:find("{[%w_]+}") ~= nil
end

local function unknown_var(value, params)
    for key in value:gmatch("{([%w_]+)}") do
        if not builtin_vars[key] and not params[key] then return key end
    end
    return nil
end

function M.check_value(arg, value, params)
    value = value or ""
    if value == "" then return arg.optional end
    local var = unknown_var(value, params)
    if var then return false, var end
    if arg.type == "easing" then return easing.parse(value) ~= nil or has_var(value) end
    if arg.type == "keyframes" then return keyframes.parse(value) ~= nil end
    if arg.type == "number" then return tonumber(value) ~= nil or has_var(value) end
    if arg.type == "frames" then
        local n = tonumber(value)
        return (n ~= nil and n >= 2 and n == math.floor(n)) or has_var(value)
    end
    if arg.type == "duration" then
        local n = tonumber(value)
        return n ~= nil and n > 0
    end
    if arg.type == "anchor" then return value == "start" or value == "end" end
    if arg.type == "tracks" then return M.targets(value) ~= nil end
    if arg.type == "word" then return value:match("^%S+$") ~= nil end
    if arg.name == "raw" then return M.check_raw(value) end
    if arg.type == "param" then return params[value] ~= nil end
    return true
end

function M.params(texts)
    local out = {}
    for _, text in ipairs(texts) do
        local key = text:match("^param%s+(%S+)%s+%S")
        if key then out[key] = true end
    end
    return out
end

function M.param_labels(texts)
    local by_param = {}
    for _, text in ipairs(texts) do
        local kind, args = M.split(text)
        if kind and kind.key == "param_label" and args[1] and args[2] then
            local entry     = by_param[args[1]] or { labels = { [""] = args[1] } }
            local tag, rest = lang.tag(args[2])
            if not tag then entry.key, rest = lang.label_text(args[2]) end
            if rest ~= "" then entry.labels[tag or ""] = rest end
            by_param[args[1]] = entry
        end
    end
    local out = {}
    for param, entry in pairs(by_param) do out[param] = lang.label(entry.labels, entry.key) end
    return out
end

function M.curve_params(texts)
    local out = {}
    for _, text in ipairs(texts) do
        local key, default = text:match("^param%s+(%S+)%s+(.-)%s*$")
        if key and easing.parse(default) then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

function M.check(text, params)
    if text == "" or text:match("^#") then return true end
    local kind, args = M.split(text)
    if not kind then return false end
    for i, arg in ipairs(kind.args) do
        if not M.check_value(arg, args[i], params) then return false, i end
    end
    return true
end

function M.duration(texts)
    for i = #texts, 1, -1 do
        local d = texts[i]:match("^duration%s+(%S+)$")
        if d then return d, i end
    end
    return nil
end

function M.targets(text)
    local parts = {}
    local cur   = ""
    local quote = false
    for c in (text or ""):gmatch(".") do
        if c == "\"" then quote = not quote end
        if c == "," and not quote then
            parts[#parts + 1] = cur
            cur               = ""
        else
            cur = cur .. c
        end
    end
    if quote then return nil end
    parts[#parts + 1] = cur

    local out = {}
    for _, part in ipairs(parts) do
        part       = part:match("^%s*(.-)%s*$")
        local name = part:match("^\"([^\"]+)\"$") or part:match("^[^%s\"]+$")
        if part:match("^%d+$") then
            if tonumber(part) < 1 then return nil end
            out[#out + 1] = { n = tonumber(part) }
        elseif name then
            out[#out + 1] = { name = name }
        else
            return nil
        end
    end
    return out
end

function M.tracks(texts)
    for i = #texts, 1, -1 do
        if texts[i]:match("^tracks%s") then return texts[i], i end
    end
    return nil
end

function M.has_audio(texts)
    for _, text in ipairs(texts) do
        local kind = M.split(text)
        if kind and audio_kinds[kind.key] then return true end
    end
    return false
end

function M.has_atom(texts)
    for _, text in ipairs(texts) do
        local kind = M.split(text)
        if kind and kind.atom then return true end
    end
    return false
end

return M
