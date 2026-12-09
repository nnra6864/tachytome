local notify       = require 'src.notify'
local state        = require 'src.state'
local easing       = require 'src.easing'
local preset_files = require 'src.preset_files'
local lang         = require 'src.lang'
local file_lines   = require 'src.file_lines'
local effect_lines = require 'src.effect_lines'
local keyframes    = require 'src.keyframes'

local M = {}

local TWEEN_RATE   = 30
local MAX_TWEENS   = 120
local GAIN_RATE    = 60
local MAX_GAINS    = 120
local GAIN_STEP    = 1 / 256
local BLACK_FRAMES = 2
local AUDIO_CHUNK  = 256
local MAX_BLUR     = 1024
local MAX_TMIX     = 1023

local store = nil

local function next_name(ctx)
    ctx.count = ctx.count + 1
    return "fx" .. ctx.count
end

local function clamp(v, lo, hi)
    if lo and v < lo then return lo end
    if hi and v > hi then return hi end
    return v
end

local function tween_value(tw, u)
    return clamp(tw.from + (tw.to - tw.from) * tw.fn(u), tw.min, tw.max)
end

local function track(ctx, text, lo, hi)
    local keys, bad = keyframes.parse(text)
    local points    = nil
    if keys then points, bad = keyframes.resolve(keys, ctx.duration) end
    if not points then
        notify.show(lang.t("effects_keyframe", { name = ctx.effect, value = bad }), false, "warn")
        return nil
    end
    local segs = {}
    for i = 1, #points - 1 do
        local a = points[i]
        local b = points[i + 1]
        segs[#segs + 1] = {
            st   = ctx.offset + a.t,
            d    = b.t - a.t,
            from = clamp(a.v, lo, hi),
            to   = clamp(b.v, lo, hi),
            fn   = a.fn or easing.parse("linear"),
            min  = lo,
            max  = hi
        }
    end
    return {
        init  = clamp(points[1].v, lo, hi),
        first = ctx.offset + points[1].t,
        segs  = segs,
        start = ctx.offset,
        stop  = ctx.offset + ctx.duration
    }
end

local function tween_cmds(tw, target, option)
    local n    = math.max(1, math.min(MAX_TWEENS, math.ceil(tw.d * TWEEN_RATE)))
    local cmds = {}
    local prev = tween_value(tw, 0)
    for i = 1, n do
        local val = tween_value(tw, i / n)
        cmds[#cmds + 1] = string.format("%.4f-%.4f [expr] %s %s %.6g*(1-TI)+%.6g*TI",
            tw.st + (i - 1) * tw.d / n, tw.st + i * tw.d / n, target, option, prev, val)
        prev = val
    end
    cmds[#cmds + 1] = string.format("%.4f [enter] %s %s %.6g", tw.st + tw.d, target, option, tw.to)
    return table.concat(cmds, ";")
end

local function track_cmds(tr, target, option)
    local cmds = {}
    for _, seg in ipairs(tr.segs) do
        if seg.from ~= seg.to then
            if seg.d > 0 then
                cmds[#cmds + 1] = tween_cmds(seg, target, option)
            else
                cmds[#cmds + 1] = string.format("%.4f [enter] %s %s %.6g", seg.st, target, option, seg.to)
            end
        end
    end
    return table.concat(cmds, ";")
end

local function track_enable(tr, idle)
    local spans = {}
    local function add(a, b)
        if b <= a then return end
        local last = spans[#spans]
        if last and last.b >= a then
            last.b = math.max(last.b, b)
        else
            spans[#spans + 1] = { a = a, b = b }
        end
    end
    local at    = tr.start
    local value = tr.init
    for _, seg in ipairs(tr.segs) do
        if value ~= idle then add(at, seg.st) end
        if seg.from ~= idle or seg.to ~= idle then add(seg.st, seg.st + seg.d) end
        at    = seg.st + seg.d
        value = seg.to
    end
    if value ~= idle then add(at, tr.stop) end
    if #spans == 0 then return nil end

    local parts = {}
    for _, span in ipairs(spans) do
        local conds = {}
        if span.a > tr.start then conds[#conds + 1] = string.format("gte(t,%.4f)", span.a) end
        if span.b < tr.stop then conds[#conds + 1] = string.format("lt(t,%.4f)", span.b) end
        if #conds == 0 then return "" end
        parts[#parts + 1] = table.concat(conds, "*")
    end
    return string.format(":enable='%s'", table.concat(parts, "+"))
end

local function blur_filter(name, angle, amount)
    local axis = angle % 180
    if axis == 0 then
        return string.format("gblur@%s=sigma=%.6g:sigmaV=0", name, amount), "gblur@" .. name, "sigma"
    end
    if axis == 90 then
        return string.format("gblur@%s=sigma=0:sigmaV=%.6g", name, amount), "gblur@" .. name, "sigmaV"
    end
    return string.format("dblur@%s=angle=%.6g:radius=%.6g", name, angle % 360, amount), "dblur@" .. name, "radius"
end

local function gain_exprs(gain, full_range)
    local luma = full_range and "val*%.4f" or "(val-minval)*%.4f+minval"
    return string.format(luma, gain),
        string.format("(val-(maxval+minval)/2)*%.4f+(maxval+minval)/2", gain)
end

local function gain_enter(t, gain, target, full_range)
    local y, c = gain_exprs(gain, full_range)
    return string.format("%.4f [enter] %s y %s,[enter] %s u %s,[enter] %s v %s", t, target, y, target, c, target, c)
end

local function gain_cmds(tw, target, full_range)
    local n    = math.max(1, math.min(MAX_GAINS, math.ceil(tw.d * GAIN_RATE)))
    local cmds = {}
    local last = tween_value(tw, 0)
    for i = 1, n do
        local gain = tween_value(tw, i / n)
        if i == n or math.abs(gain - last) >= GAIN_STEP then
            cmds[#cmds + 1] = gain_enter(tw.st + i * tw.d / n, gain, target, full_range)
            last = gain
        end
    end
    return table.concat(cmds, ";")
end

local function hold_black(ctx, tr)
    for _, seg in ipairs(tr.segs) do
        if seg.d > 0 and seg.from ~= seg.to and (seg.from == 0 or seg.to == 0) then
            local hold = math.min(ctx.frame * BLACK_FRAMES, seg.d / 2)
            seg.d = seg.d - hold
            if seg.from == 0 then seg.st = seg.st + hold end
        end
    end
end

local function with_cmds(filter, cmds, prefix)
    if cmds == "" then return filter end
    return string.format("%s=c='%s',%s", prefix, cmds, filter)
end

local atom_builders = {}

function atom_builders.vfade(ctx, args)
    local tr = track(ctx, args[1], 0)
    if not tr then return end
    hold_black(ctx, tr)
    local enable = track_enable(tr, 1)
    if not enable then return end

    local target = "lutyuv@" .. next_name(ctx)
    local y, c   = gain_exprs(tr.init, ctx.full_range)
    local cmds   = {}
    for _, seg in ipairs(tr.segs) do
        if seg.from ~= seg.to then
            if seg.d > 0 then
                cmds[#cmds + 1] = gain_cmds(seg, target, ctx.full_range)
            else
                cmds[#cmds + 1] = gain_enter(seg.st, seg.to, target, ctx.full_range)
            end
        end
    end
    ctx.vf[#ctx.vf + 1] = with_cmds(string.format("%s=y=%s:u=%s:v=%s%s", target, y, c, c, enable),
        table.concat(cmds, ";"), "sendcmd")
end

function atom_builders.afade(ctx, args)
    local tr = track(ctx, args[1], 0)
    if not tr then return end
    local enable = track_enable(tr, 1)
    if not enable then return end

    local target = "volume@" .. next_name(ctx)
    local cmds   = track_cmds(tr, target, "volume")
    local filter = with_cmds(string.format("%s=%.6g%s", target, tr.init, enable), cmds, "asendcmd")
    if cmds ~= "" then filter = string.format("asetnsamples=n=%d:p=0,%s", AUDIO_CHUNK, filter) end
    ctx.af[#ctx.af + 1] = filter
end

function atom_builders.ramp(ctx, args)
    local tr = track(ctx, args[1], 0, MAX_BLUR)
    if not tr then return end
    local enable = track_enable(tr, 0)
    if not enable then return end

    local filter, target, option = blur_filter(next_name(ctx), tonumber(args[2]) or 0, tr.init)
    ctx.vf[#ctx.vf + 1] = with_cmds(filter .. enable, track_cmds(tr, target, option), "sendcmd")
end

function atom_builders.blur(ctx, args)
    local amount = math.min(MAX_BLUR, tonumber(args[1]) or 0)
    if amount <= 0 then return end
    local filter = blur_filter(next_name(ctx), tonumber(args[2]) or 0, amount)
    if ctx.d > 0 then
        filter = filter .. string.format(":enable='gte(t,%.4f)*lt(t,%.4f)'", ctx.st, ctx.st + ctx.d)
    end
    ctx.vf[#ctx.vf + 1] = filter
end

function atom_builders.tmix(ctx, args)
    local frames = math.floor(tonumber(args[1]) or 0)
    if frames >= 2 then
        ctx.vf[#ctx.vf + 1] = string.format("tmix=frames=%d", math.min(frames, MAX_TMIX))
    end
end

local function keyed_cmds(tr, target, option)
    local cmds = track_cmds(tr, target, option)
    if tr.first <= tr.start then return cmds end
    local hold = string.format("%.4f [enter] %s %s %.6g", tr.start, target, option, tr.init)
    if cmds == "" then return hold end
    return hold .. ";" .. cmds
end

local function animate_cmds(ctx, args)
    local tr = track(ctx, args[3])
    if not tr then return nil end
    return keyed_cmds(tr, args[1], args[2])
end

local function raw_filter(ctx, text, sender)
    local found = effect_lines.raw_keys(text)
    if #found == 0 then return text end
    local pieces = {}
    local cmds   = {}
    local ids    = {}
    local pos    = 1
    for _, f in ipairs(found) do
        local tr = track(ctx, f.keys)
        if not tr then return nil end
        local id = f.id or ids[f.segment]
        if not id then
            id                  = next_name(ctx)
            ids[f.segment]      = id
            pieces[#pieces + 1] = text:sub(pos, f.name_end) .. "@" .. id
            pos                 = f.name_end + 1
        end
        pieces[#pieces + 1] = text:sub(pos, f.first - 1) .. string.format("%.6g", tr.init)
        pos                 = f.last + 1

        local c = keyed_cmds(tr, f.filter .. "@" .. id, f.option)
        if c ~= "" then cmds[#cmds + 1] = c end
    end
    pieces[#pieces + 1] = text:sub(pos)
    return with_cmds(table.concat(pieces), table.concat(cmds, ";"), sender)
end

function atom_builders.vanimate(ctx, args)
    local cmds = animate_cmds(ctx, args)
    if cmds and cmds ~= "" then ctx.vf[#ctx.vf + 1] = string.format("sendcmd=c='%s'", cmds) end
end

function atom_builders.aanimate(ctx, args)
    local cmds = animate_cmds(ctx, args)
    if cmds and cmds ~= "" then ctx.af[#ctx.af + 1] = string.format("asendcmd=c='%s'", cmds) end
end

function atom_builders.video(ctx, args)
    local filter = raw_filter(ctx, args[1], "sendcmd")
    if filter then ctx.vf[#ctx.vf + 1] = filter end
end

function atom_builders.audio(ctx, args)
    local filter = raw_filter(ctx, args[1], "asendcmd")
    if filter then ctx.af[#ctx.af + 1] = filter end
end

local function fill(template, vars)
    return (template:gsub("{([%w_]+)}", function(k)
        if vars[k] ~= nil then return tostring(vars[k]) end
        return "{" .. k .. "}"
    end))
end

function M.preset(id)
    return store.find(id:lower())
end

function M.all()
    return store.all()
end

function M.list()
    return store.list()
end

function M.instance(name)
    for _, inst in ipairs(state.effects) do
        if inst.name == name then return inst end
    end
    return nil
end

function M.snapshot()
    local copy = {}
    for _, inst in ipairs(state.effects) do
        local params = {}
        for k, v in pairs(inst.params) do params[k] = v end
        copy[#copy + 1] = { name = inst.name, params = params, lines = inst.lines }
    end
    return copy
end

function M.build_filters(instances, duration, offset, media)
    local ctx = {
        vf         = {},
        af         = {},
        af_tracks  = {},
        count      = 0,
        full_range = media.full_range,
        frame      = media.fps and 1 / media.fps or 0,
        duration   = duration,
        offset     = offset
    }

    for _, inst in ipairs(instances) do
        local p = M.resolve(inst)
        if p then
            ctx.effect = p.id
            ctx.d      = math.min(tonumber(inst.params.d) or p.d or 0, duration)

            local vars = {
                d        = string.format("%.3f", ctx.d),
                duration = string.format("%.3f", duration)
            }
            for _, prm in ipairs(p.params) do
                vars[prm.key] = inst.params[prm.key] or prm.default
            end

            local first = #ctx.af + 1
            for _, atom in ipairs(p.atoms) do
                local rel = atom.anchor == "end" and math.max(0, duration - ctx.d) or 0

                ctx.st  = offset + rel
                vars.st = string.format("%.3f", ctx.st)

                local args = {}
                for _, raw in ipairs(atom.args) do args[#args + 1] = fill(raw, vars) end
                atom_builders[atom.type](ctx, args)
            end
            for i = first, #ctx.af do ctx.af_tracks[i] = p.tracks end
        end
    end

    return ctx.vf, ctx.af, ctx.af_tracks
end

local function add_atom(current, atom_type, args, timed)
    current.atoms[#current.atoms + 1] = { type = atom_type, args = args, anchor = current.anchor, timed = timed }
end

local function old_keys(current, from, to, curve)
    local first = from .. "@start"
    local last  = to .. "@{d}"
    if current.anchor == "end" then
        first = from .. "@-{d}"
        last  = to .. "@end"
    end
    if curve and curve ~= "" then return first .. " " .. curve .. " " .. last end
    return first .. " " .. last
end

local function add_old_fade(current, atom_type, curve)
    local from = current.anchor == "end" and "1" or "0"
    local to   = current.anchor == "end" and "0" or "1"
    if atom_type == "afade" and not curve then
        curve = current.anchor == "end" and "ease_in_sine" or "ease_out_sine"
    end
    add_atom(current, atom_type, { old_keys(current, from, to, curve) }, true)
end

local function finish_effect(current, upsert)
    if #current.atoms == 0 then
        notify.config("eff", "warn_empty", { name = current.name, where = current.where })
        return
    end
    local by_key = {}
    for _, prm in ipairs(current.params) do
        prm.labels      = { [""] = prm.key }
        by_key[prm.key] = prm
    end
    for _, pl in ipairs(current.param_labels) do
        local prm = by_key[pl.key]
        if prm then
            if pl.tag == "" then prm.label_key = pl.ref end
            if pl.text ~= "" then prm.labels[pl.tag] = pl.text end
        else
            notify.config("eff", "warn_unknown_param", { name = current.name, key = pl.key, where = pl.where })
        end
    end
    for _, atom in ipairs(current.atoms) do
        if atom.timed then current.d = current.d or 1 end
    end
    upsert(current)
end

local function parse_lines(lines, file, place, states, upsert)
    local current = nil
    for n, line in ipairs(lines) do
        local where   = place(n)
        local content = preset_files.strip(line)
        local state_name, on = nil, nil
        if not current then state_name, on = preset_files.state(content, file) end
        if state_name then
            states[#states + 1] = { name = state_name, on = on, file = file, line = n, where = where }
        elseif content ~= "" then
            local words = {}
            for w in content:gmatch("%S+") do words[#words + 1] = w end
            local head = words[1]

            if current then
                if head == "end" and #words == 1 then
                    current.last = n
                    finish_effect(current, upsert)
                    current = nil
                elseif head == "label" and #words > 1 then
                    local tag, text = lang.tag(content:match("^%s*label%s+(.+)$"))
                    if tag then
                        current.labels[tag] = text
                    else
                        local ref, rest = lang.label_text(text)
                        current.label_key = ref
                        if rest ~= "" then current.labels[""] = rest end
                    end
                elseif head == "param_label" and #words > 2 then
                    local tag, rest = lang.tag(content:match("^%s*param_label%s+(.+)$"))
                    local key, text = rest:match("^(%S+)%s+(.+)$")
                    if key then
                        local ref = nil
                        if not tag then ref, text = lang.label_text(text) end
                        current.param_labels[#current.param_labels + 1] = { key = key, tag = tag or "", text = text, ref = ref, where = where }
                    else
                        notify.config("eff", "warn_invalid_line", { where = where, line = content })
                    end
                elseif head == "anchor" and (words[2] == "start" or words[2] == "end") then
                    current.anchor = words[2]
                elseif head == "duration" and tonumber(words[2]) and tonumber(words[2]) > 0 then
                    current.d = tonumber(words[2])
                elseif head == "param" and words[2] and words[3] then
                    local val = content:match("^%s*param%s+%S+%s+(.-)%s*$")
                    current.params[#current.params + 1] = { key = words[2], default = tonumber(val) or val }
                elseif effect_lines.keyed(content) then
                    local kind, args = effect_lines.split(content)
                    if not keyframes.parse(args[kind.keyframes]) then
                        notify.config("eff", "warn_invalid_line", { where = where, line = content })
                    elseif head == "fade" then
                        add_atom(current, "vfade", args)
                        add_atom(current, "afade", args)
                    else
                        add_atom(current, head, args)
                    end
                elseif head == "fade" then
                    local curve = content:match("^%s*fade%s+(.-)%s*$")
                    add_old_fade(current, "vfade", curve)
                    add_old_fade(current, "afade", curve)
                elseif (head == "vfade" or head == "afade") then
                    add_old_fade(current, head, content:match("^%s*" .. head .. "%s+(.-)%s*$"))
                elseif head == "ramp" and #words >= 3 then
                    local args = effect_lines.arg_list(words, 2, 4)
                    add_atom(current, "ramp", { old_keys(current, args[1], args[2], args[4]), args[3] }, true)
                elseif head == "blur" and #words >= 2 then
                    add_atom(current, "blur", effect_lines.arg_list(words, 2, 2))
                elseif head == "tmix" and #words >= 2 then
                    add_atom(current, "tmix", effect_lines.arg_list(words, 2, 1))
                elseif (head == "vanimate" or head == "aanimate") and #words >= 5 then
                    local args = effect_lines.arg_list(words, 2, 5)
                    add_atom(current, head, { args[1], args[2], old_keys(current, args[3], args[4], args[5]) }, true)
                elseif head == "tracks" and #words > 1 then
                    local targets = effect_lines.targets(content:match("^%s*tracks%s+(.-)%s*$"))
                    if targets then
                        current.tracks = targets
                    else
                        notify.config("eff", "warn_invalid_line", { where = where, line = content })
                    end
                elseif (head == "video" or head == "audio") and #words > 1 then
                    local raw = content:match("^%s*" .. head .. "%s+(.+)$")
                    if effect_lines.check_raw(raw) then
                        add_atom(current, head, { raw })
                    else
                        notify.config("eff", "warn_invalid_line", { where = where, line = content })
                    end
                else
                    notify.config("eff", "warn_invalid_line", { where = where, line = content })
                end
            elseif (head == "effect" and #words == 2) or (head == "disabled" and words[2] == "effect" and #words == 3) then
                local name = words[#words]
                current = {
                    name         = name:lower(),
                    labels       = { [""] = name },
                    anchor       = "start",
                    file         = file,
                    where        = where,
                    line         = n,
                    params       = {},
                    param_labels = {},
                    atoms        = {},
                    disabled     = head == "disabled"
                }
            else
                notify.config("eff", "warn_invalid_line", { where = where, line = content })
            end
        end
    end

    if current then notify.config("eff", "warn_unclosed", { name = current.name, where = current.where }) end
end

local function parse_effects_file(path, file, states, upsert)
    local lines = file_lines.read(path)
    if not lines then return end
    parse_lines(lines, file, function(n) return string.format("%s.eff:%d", file, n) end, states, upsert)
end

local copies  = {}
local tracked = setmetatable({}, { __mode = "k" })

function M.track(list)
    tracked[list] = true
    return list
end

function M.rename(list, from, to)
    local lists = { list }
    for other in pairs(tracked) do lists[#lists + 1] = other end
    for _, instances in ipairs(lists) do
        for _, inst in ipairs(instances) do
            if inst.name == from then inst.name = to end
        end
    end
    local kept = {}
    for _, inst in ipairs(list) do
        if M.preset(inst.name) then kept[#kept + 1] = inst end
    end
    state.effects = kept
end

function M.resolve(inst)
    local p = M.preset(inst.name)
    if not p or not inst.lines then return p end
    local key = p.id .. "\n" .. table.concat(inst.lines, "\n")
    if copies[key] == nil then
        local block = { "effect " .. p.name }
        for _, line in ipairs(inst.lines) do block[#block + 1] = line end
        block[#block + 1] = "end"
        local found = false
        parse_lines(block, p.file, function(n) return string.format("%s:%d", p.id, n - 1) end, {}, function(copy)
            copy.id = p.id
            found   = copy
        end)
        copies[key] = found
    end
    return copies[key] or nil
end

local function seed_from_opts()
    local names = {}
    local raw   = state.opts.effects_presets or ""
    for entry in raw:gmatch("[^,]+") do
        local name = entry:match("^%s*(.-)%s*$")
        if name ~= "" then names[#names + 1] = name end
    end
    for _, name in ipairs(names) do
        local p = M.preset(name)
        if p then
            if not M.instance(p.id) then
                state.effects[#state.effects + 1] = { name = p.id, params = {} }
            end
        else
            local key = store.find(name:lower(), true) and "effects_disabled" or "effects_unknown"
            notify.show(lang.t(key, { name = name }), false, "warn")
        end
    end
end

function M.seed()
    state.effects = {}
    seed_from_opts()
end

store = preset_files.store({ ext = "eff", parse = parse_effects_file })
store.reload()
seed_from_opts()

function M.reload()
    store.reload()
    M.seed()
end

function M.reload_presets()
    store.reload()
    local kept = {}
    for _, inst in ipairs(state.effects) do
        if M.preset(inst.name) then kept[#kept + 1] = inst end
    end
    state.effects = kept
end

function M.valid_name(name)
    return effect_lines.valid_name(name)
end

function M.body(p)
    local lines = file_lines.read(preset_files.path(p.file, "eff")) or {}
    local out   = {}
    for i = p.line + 1, (p.last or p.line + 1) - 1 do
        local raw     = lines[i] or ""
        local content = preset_files.strip(raw)
        out[#out + 1] = content ~= "" and content or raw:match("^%s*(.-)%s*$")
    end
    return out
end

function M.title(p)
    return lang.label(p.labels, p.label_key)
end

function M.label(name)
    local p = M.preset(name)
    return p and M.title(p) or name
end

return M
