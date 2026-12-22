local mp           = require 'mp'
local utils        = require 'mp.utils'
local platform     = require 'src.platform'
local file_lines   = require 'src.file_lines'
local conf         = require 'src.conf'
local preset_files = require 'src.preset_files'
local packs        = require 'src.packs'
local menus        = require 'src.menus'
local tx           = require 'src.migrations.transaction'

local M = {
    version = "3.0.0"
}

local old_keys     = { combine_audio = true, combined_audio_only = true, combined_audio_name = true, audio_tracks = true, video_tracks = true }
local switches     = { combine_audio = true, combined_audio_only = true }
local old_actions  = { configs = "config_manager" }
local old_settings = {
    default = { "s stats", "m menu_preset", "c config_manager", "l language", "v version", "U update" },
    simple  = { "m menu_preset", "c config_manager", "l language", "v version" }
}
local stock_eff    = utils.join_path(mp.get_script_directory() or "", "src/migrations/2.0.0/tachytome-effects.conf")
local old_main     = conf.order_path()
local preset_exts  = { "res", "trk", "eff" }
local old_presets  = "default"
local old_effects  = "blur_fade"

local function read_lines(path)
    return file_lines.read(path) or {}
end

local function yes(val)
    return val == true or val == "yes"
end

local function list_of(val)
    if val == nil then return nil end
    if type(val) == "table" then
        local out = {}
        for _, n in ipairs(val) do out[#out + 1] = tostring(n) end
        if #out == 0 then return "none" end
        return table.concat(out, ",")
    end
    local spec = tostring(val):lower():match("^%s*(.-)%s*$")
    if spec == "all" then return nil end
    local out = {}
    for entry in spec:gmatch("[^,]+") do
        local n = entry:match("^%s*(%d+)%s*$")
        if n and tonumber(n) >= 1 then out[#out + 1] = n end
    end
    if #out == 0 then return "none" end
    return table.concat(out, ",")
end

function M.chain(o)
    local parts = {}
    local audio = list_of(o.audio_tracks)
    local video = list_of(o.video_tracks)
    if audio then parts[#parts + 1] = "keep " .. audio end
    if yes(o.combine_audio) then
        local name = o.combined_audio_name
        if not name or name == "" or name:find("[\",#]") then name = "Combined" end
        parts[#parts + 1] = "mix \"" .. name .. "\" at 1"
        if yes(o.combined_audio_only) then parts[#parts + 1] = "keep @mixes" end
    end
    if video then parts[#parts + 1] = "video " .. video end
    return table.concat(parts, " ")
end

local function conf_files()
    local dir   = platform.get_conf_dir()
    local files = {}
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do
        if name:match("%.conf$") then files[#files + 1] = name end
    end
    table.sort(files)
    return dir, files
end

local function rename_action(line, inside)
    local tokens = {}
    for from, word, to in line:gmatch("()(%S+)()") do tokens[#tokens + 1] = { from = from, word = word, to = to } end
    local k = 1
    if not inside then
        if not tokens[1] or tokens[1].word ~= "menu" then return nil end
        k = 2
    end
    while tokens[k + 2] and (tokens[k].word == "add" or tokens[k].word == "hide") do k = k + 1 end
    local action = tokens[k + 1]
    if not action or not old_actions[action.word] then return nil end
    return line:sub(1, action.from - 1) .. old_actions[action.word] .. line:sub(action.to), action.word
end

local function settings_base(menus, name)
    local seen = {}
    while name and not seen[name] do
        seen[name] = true
        local menu = menus[name]
        if not menu then return old_settings[name] and name or nil end
        if menu.settings then return nil end
        name = menu.base
    end
    return nil
end

local function port_settings(found, menus)
    for _, f in ipairs(found) do
        for _, block in ipairs(f.blocks) do
            local base = settings_base(menus, block.base)
            if base then
                local lines = {}
                for k, item in ipairs(old_settings[base]) do lines[k] = block.indent .. "    " .. item end
                f.settings[block.line] = lines
                f.ported[#f.ported + 1] = string.format("%s: %s, %s", f.name, block.menu, block.seq)
            end
        end
    end
end

local user_place = nil

local function configs_at()
    for i, line in ipairs(read_lines(old_main)) do
        if line:sub(1, 8) == "configs=" then return i end
    end
    return math.huge
end

local function config_entries(user)
    local out  = {}
    local line = read_lines(old_main)[configs_at()] or ""
    if not user then line = line:gsub("#.*$", "") end
    for entry in line:sub(9):gmatch("[^,]+") do
        local name = entry:match("^%s*(.-)%s*$")
        local on   = name:sub(1, 1) ~= "!"
        if not on then name = name:sub(2):match("^%s*(.-)$") end
        out[#out + 1] = { name = name:gsub("%.conf$", ""), on = on }
    end
    return out
end

local function track_segments(found, user)
    local files = {}
    local seen  = {}
    local segs  = {}
    local at    = configs_at()
    for _, f in ipairs(found) do files[f.name:gsub("%.conf$", "")] = f end
    local function add(name, on, first, last)
        seen[name] = true
        local rows = {}
        for _, row in ipairs(files[name] and files[name].rows or {}) do
            if row.line >= (first or 1) and row.line <= (last or math.huge) then rows[#rows + 1] = row end
        end
        if #rows > 0 then segs[#segs + 1] = { file = files[name], rows = rows, on = on, own = name == "user" or name == "default" or name == "tachytome" } end
    end
    if user then add("tachytome", true, 1, at) end
    for _, entry in ipairs(config_entries(user)) do
        if not seen[entry.name] then add(entry.name, (entry.on or entry.name == "user") and (user or entry.name ~= "default")) end
    end
    if user then add("tachytome", true, at + 1) end
    if not seen.user then add("user", true) end
    for _, f in ipairs(found) do
        local name = f.name:gsub("%.conf$", "")
        if not seen[name] then add(name, false) end
    end
    return segs
end

local function overlay(base, rows)
    local out = {}
    for key, val in pairs(base) do out[key] = val end
    for _, row in ipairs(rows) do
        if not switches[row.key] or row.val == "yes" or row.val == "no" then out[row.key] = row.val end
    end
    return out
end

local function plan_tracks(found, user)
    local segs   = track_segments(found, user)
    local merged = {}
    local last   = {}
    for _, seg in ipairs(segs) do
        local opts = overlay(merged, seg.rows)
        seg.chain  = M.chain(opts)
        if seg.on then
            merged        = opts
            last[seg.own] = seg
        end
    end
    if user then
        local place = user_place()
        if last[true] and place ~= "first" then last[true].chain = M.chain(merged) end
        if last[false] and place ~= "last" then last[false].chain = M.chain(merged) end
    end
    local any = false
    for _, seg in ipairs(segs) do any = any or seg.chain ~= "" end
    for _, seg in ipairs(segs) do
        seg.line                              = any and "tracks=" .. seg.chain or nil
        seg.file.tracks[#seg.file.tracks + 1] = seg
    end
end

local function scan(user)
    local dir, files = conf_files()
    local found      = {}
    local menus      = {}
    for _, name in ipairs(files) do
        local path    = utils.join_path(dir, name)
        local lines   = read_lines(path)
        local rows    = {}
        local actions = {}
        local renamed = {}
        local langs   = {}
        local blocks  = {}
        local menu    = nil
        local depth   = 0
        for i, line in ipairs(lines) do
            local text = line:match("^%s*(.-)%s*$")
            local eq   = line:find("=", 1, true)
            local key  = depth == 0 and eq and line:sub(1, 1) ~= "#" and line:sub(1, eq - 1)
            if key and old_keys[key] then
                rows[#rows + 1] = { line = i, key = key, val = line:sub(eq + 1) }
            elseif key == "language" and line:sub(eq + 1):match("^%s*(.-)%s*$") == "sr" then
                actions[i]        = "language=sr-Latn"
                langs[#langs + 1] = name
            elseif depth == 0 and text:find("^menu%s+[^%s{]+%s*{$") then
                local id  = text:match("^menu%s+([^%s{]+)")
                menu      = menus[id] or { blocks = {} }
                menu.id   = id
                menus[id] = menu
                depth     = 1
            elseif depth == 1 and text:find("^base%s+%S+$") then
                menu.base = text:match("^base%s+(%S+)$")
            elseif depth > 0 and text:sub(1, 1) ~= "#" and text:find("{$") then
                local seq, id = text:gsub("^hide%s+", ""):match("^(%S+)%s+(%S+)")
                if depth == 1 and id == "settings" then
                    local block                   = { line = i, menu = menu.id, seq = seq, indent = line:match("^%s*") }
                    menu.settings                 = true
                    menu.blocks[#menu.blocks + 1] = block
                    blocks[#blocks + 1]           = block
                end
                depth = depth + 1
            elseif depth > 0 and text == "}" then
                depth = depth - 1
            elseif text:sub(1, 1) ~= "#" and not (depth > 0 and text:find("^base%s")) then
                local new, old = rename_action(line, depth > 0)
                if new then
                    actions[i]            = new
                    renamed[#renamed + 1] = string.format("%s: %s -> %s", name, old, old_actions[old])
                end
            end
        end
        found[#found + 1] = { name = name, path = path, rows = rows, tracks = {}, actions = actions, renamed = renamed, languages = langs, blocks = blocks, settings = {}, ported = {} }
    end
    for _, menu in pairs(menus) do
        for _, block in ipairs(menu.blocks) do block.base = menu.base end
        if not menu.base then menu.settings = true end
    end
    port_settings(found, menus)
    plan_tracks(found, user)
    local out = {}
    for _, f in ipairs(found) do
        if #f.rows > 0 or #f.renamed > 0 or #f.ported > 0 or #f.languages > 0 then out[#out + 1] = f end
    end
    return out
end

local function fix_queue(path)
    local data = file_lines.read_json(path)
    if type(data) ~= "table" then return end
    for _, item in ipairs(data.items or data) do
        if type(item) == "table" and item.tracks == nil then
            item.tracks              = M.chain(item)
            item.combine_audio       = nil
            item.combined_audio_only = nil
            item.combined_audio_name = nil
            item.audio_tracks        = nil
            item.video_tracks        = nil
        end
    end
    file_lines.write_json(path, data)
end

local function old_presets_path(ext)
    return utils.join_path(platform.get_conf_dir(), old_presets .. "." .. ext)
end

local function units(lines, block)
    local out = {}
    local i   = 1
    while i <= #lines do
        local name, off = preset_files.definition(lines[i], block)
        if name then
            local last = i
            if block then
                while last < #lines and preset_files.strip(lines[last]) ~= "end" do last = last + 1 end
            end
            local norm = {}
            for k = i, last do
                local text = preset_files.strip(lines[k]):gsub("%s+", " ")
                if k == i then text = block and "effect " .. name or name .. " = " .. text:match("=%s*(.-)$") end
                if text ~= "" then norm[#norm + 1] = text end
            end
            out[#out + 1] = { name = name, disabled = off, body = table.concat(norm, "\n"), first = i, last = last }
            i = last + 1
        else
            i = i + 1
        end
    end
    return out
end

local function by_name(list)
    local out = {}
    for _, u in ipairs(list) do out[u.name] = u end
    return out
end

local function plan_presets(ext)
    local path = old_presets_path(ext)
    if not platform.file_exists(path) then return nil end
    local block   = ext == "eff"
    local lines   = read_lines(path)
    local bundled = packs.bundled_path(ext)
    if not bundled then return nil end
    local _, name = utils.split_path(bundled)
    local builtin = by_name(units(read_lines(bundled), block))
    local stock   = block and by_name(units(read_lines(stock_eff), block)) or {}
    local file    = packs.bundled .. "/" .. name:match("^(.+)%.")
    local entry   = { ext = ext, path = path, file = file, moved = {}, states = {}, names = {}, toggled = {} }
    for _, u in ipairs(units(lines, block)) do
        local own  = builtin[u.name]
        local same = own and (own.body == u.body or (stock[u.name] and stock[u.name].body == u.body))
        if same and own.disabled ~= u.disabled then
            entry.states[#entry.states + 1]   = { name = u.name, disabled = u.disabled }
            entry.toggled[#entry.toggled + 1] = string.format("%s/%s %s", file, u.name, u.disabled and "off" or "on")
        elseif not same then
            local top = preset_files.comment_above(lines, u.first, u.last) or u.first
            if #entry.moved > 0 then entry.moved[#entry.moved + 1] = "" end
            for k = top, u.last do entry.moved[#entry.moved + 1] = lines[k] end
            entry.names[#entry.names + 1] = u.name
        end
    end
    return entry
end

local function sets_effects()
    local dir = platform.get_conf_dir()
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do
        if name:match("%.conf$") then
            for _, line in ipairs(read_lines(utils.join_path(dir, name))) do
                if line:match("^%s*effects_presets%s*=") then return true end
            end
        end
    end
    return false
end

local function keeps_effects(plan)
    for _, entry in ipairs(plan.presets) do
        if entry.ext == "eff" then return not sets_effects() end
    end
    return false
end

local function apply_effects()
    local path  = conf.main_path()
    local lines = read_lines(path)
    lines[#lines + 1] = "effects_presets=" .. old_effects
    platform.ensure_dir(platform.get_conf_dir())
    return tx.write(path, lines)
end

local function preset_plans()
    local out = {}
    for _, ext in ipairs(preset_exts) do
        local entry = plan_presets(ext)
        if entry then out[#out + 1] = entry end
    end
    return out
end

local function apply_states(entry)
    if #entry.states == 0 then return true end
    local path  = preset_files.path(entry.file, entry.ext)
    local lines = read_lines(path)
    local want  = {}
    for _, st in ipairs(entry.states) do want[st.name] = st.disabled end
    for i, line in ipairs(lines) do
        local name, off = preset_files.definition(line, entry.ext == "eff")
        if name and want[name] ~= nil and want[name] ~= off then
            if want[name] then
                lines[i] = line:gsub("^(%s*)", "%1disabled ", 1)
            else
                lines[i] = line:gsub("^(%s*)disabled%s+", "%1", 1)
            end
        end
    end
    return file_lines.write(path, lines)
end

local function apply_presets(entry)
    if not apply_states(entry) then return false end
    if #entry.moved > 0 then
        local path  = preset_files.path(preset_files.user, entry.ext)
        local lines = read_lines(path)
        if #lines > 0 then lines[#lines + 1] = "" end
        for _, line in ipairs(entry.moved) do lines[#lines + 1] = line end
        platform.ensure_dir(platform.get_conf_dir())
        if not tx.write(path, lines) then return false end
    end
    return tx.remove(entry.path)
end

local function split_configs(val)
    local kept    = {}
    local enabled = 0
    local seen    = false
    local place   = nil
    for entry in val:gmatch("[^,]+") do
        local name = entry:match("^%s*(.-)%s*$")
        local on   = name:sub(1, 1) ~= "!"
        local bare = (on and name or name:sub(2):match("^%s*(.-)$")):gsub("%.conf$", "")
        if bare == "default" then
            if not seen and on then place = enabled == 0 and "before" or "after" end
            seen = true
        elseif bare ~= "" then
            kept[#kept + 1] = name
            if on then enabled = enabled + 1 end
        end
    end
    return kept, place
end

local function own_lines(path)
    local out = {}
    local gap = false
    for _, line in ipairs(read_lines(path)) do
        if line:find("%S") and not line:find("^%s*#") then
            if gap and #out > 0 then out[#out + 1] = "" end
            out[#out + 1] = line
            gap           = false
        else
            gap = true
        end
    end
    return out
end

local function build_user()
    local main   = read_lines(old_main)
    local own    = own_lines(conf.default_path())
    local before = {}
    local after  = {}
    local kept   = {}
    local place  = nil
    local idx    = nil
    for i, line in ipairs(main) do
        if line:sub(1, 8) == "configs=" then
            idx = i
            break
        end
    end
    for i, line in ipairs(main) do
        if not idx or i < idx then
            before[#before + 1] = line
        elseif i > idx then
            after[#after + 1] = line
        end
    end
    if idx then kept, place = split_configs(main[idx]:sub(9)) end

    local commented = #own > 0 and not place
    if commented then
        for i, line in ipairs(own) do
            if line ~= "" then own[i] = "#" .. line end
        end
    end

    local pre  = { before, own }
    local post = { after }
    if place == "after" then pre, post = { before }, { own, after } end
    post[#post + 1] = read_lines(conf.main_path())

    local lines = {}
    local function add(section)
        local first = 1
        local last  = #section
        while first <= last and not section[first]:find("%S") do first = first + 1 end
        while last >= first and not section[last]:find("%S") do last = last - 1 end
        if first <= last and #lines > 0 then lines[#lines + 1] = "" end
        for i = first, last do lines[#lines + 1] = section[i] end
    end
    for _, section in ipairs(pre) do add(section) end
    local split = #lines
    for _, section in ipairs(post) do add(section) end
    return lines, kept, commented, split
end

local function moved_of(lines, first, last)
    local moved = {}
    for i = first, last do
        local key  = lines[i]:match("^([%w_]+)=")
        local menu = lines[i]:match("^menu%s+(%S+)")
        if key and key ~= "configs" and not old_keys[key] then
            moved[#moved + 1] = key
        elseif menu then
            moved[#moved + 1] = "menu " .. menu
        end
    end
    return moved
end

local function order_of(kept, user_first)
    local names = {}
    if user_first then names[1] = "user" end
    for _, name in ipairs(kept) do names[#names + 1] = name end
    if not user_first then names[#names + 1] = "user" end
    return names
end

user_place = function()
    local lines, kept, _, split = build_user()
    local before                = #moved_of(lines, 1, split) > 0
    local after                 = #moved_of(lines, split + 1, #lines) > 0
    if #kept > 0 and before and after then return "ask" end
    return #kept > 0 and before and "first" or "last"
end

local function user_lines(plan)
    local lines, kept, commented, split = build_user()
    local moved  = moved_of(lines, 1, #lines)
    local before = moved_of(lines, 1, split)
    local after  = moved_of(lines, split + 1, #lines)

    plan.lines[#plan.lines + 1] = { key = "migrate_user_intro" }
    if #moved > 0 then
        plan.lines[#plan.lines + 1] = { key = "migrate_user_moved", list = moved }
    elseif not commented then
        plan.lines[#plan.lines + 1] = { key = "migrate_user_nothing" }
    end
    if commented then plan.lines[#plan.lines + 1] = { key = "migrate_user_commented" } end
    if #kept > 0 and #before > 0 and #after > 0 then
        plan.lines[#plan.lines + 1] = { key = "migrate_user_order_ask", list = kept }
        plan.lines[#plan.lines + 1] = { key = "migrate_user_before", list = before }
        plan.lines[#plan.lines + 1] = { key = "migrate_user_after", list = after }
        plan.migrate_choices        = { "migrate_user_first", "migrate_user_last" }
    elseif #kept > 0 then
        plan.user_first             = #before > 0
        plan.lines[#plan.lines + 1] = { key = "migrate_user_order", list = order_of(kept, plan.user_first) }
    end
    plan.lines[#plan.lines + 1] = { key = "migrate_user_removed" }
end

local function order_only(lines)
    local found = false
    for _, line in ipairs(lines) do
        local text = line:match("^%s*(.-)%s*$")
        if text ~= "" and text:sub(1, 1) ~= "#" then
            if found or text:sub(1, 8) ~= "configs=" then return false end
            for entry in text:sub(9):gmatch("[^,]+") do
                if entry:match("^%s*(.-)%s*$"):gsub("%.conf$", "") == "user" then found = true end
            end
            if not found then return false end
        end
    end
    return found
end

local function orders_default(lines)
    if not platform.file_exists(conf.default_path()) then return false end
    for _, line in ipairs(lines) do
        for entry in (line:match("^configs=(.*)$") or ""):gmatch("[^,]+") do
            if entry:match("^%s*!?%s*(.-)%s*$"):gsub("%.conf$", "") == "default" then return true end
        end
    end
    return false
end

local function has_main()
    if not platform.file_exists(old_main) then return false end
    local lines = read_lines(old_main)
    return not order_only(lines) or orders_default(lines)
end

local function strip(line)
    return menus.strip(line)
end

local function order_sources(user)
    local list = {}
    local seen = { tachytome = true, default = true }
    local function add(name, enabled, lines)
        if seen[name] then return end
        seen[name]      = true
        local path      = conf.config_path(name)
        list[#list + 1] = { name = name, path = path, enabled = enabled, lines = lines or read_lines(path), file = name .. ".conf" }
    end
    if user then
        local lines, kept = build_user()
        for _, entry in ipairs(order_of(kept, user.first)) do
            local on = entry:sub(1, 1) ~= "!"
            add(on and entry or entry:sub(2), on, entry == "user" and lines or nil)
        end
    else
        for _, line in ipairs(read_lines(old_main)) do
            if line:sub(1, 8) == "configs=" then
                for entry in line:sub(9):gmatch("[^,]+") do
                    local name = entry:match("^%s*(.-)%s*$")
                    local on   = name:sub(1, 1) ~= "!"
                    if not on then name = name:sub(2):match("^%s*(.-)$") end
                    name = name:gsub("%.conf$", "")
                    if name ~= "" then add(name, on or name == "user") end
                end
            end
        end
        add("user", true)
    end
    local _, files = conf_files()
    for _, file in ipairs(files) do add(file:gsub("%.conf$", ""), false) end
    return list
end

local function scan_menus(src)
    local defs  = {}
    local flats = {}
    local depth = 0
    local def   = nil
    for i, line in ipairs(src.lines) do
        local text = strip(line)
        if depth == 0 then
            local name = text:match("^menu%s+([^%s{]+)%s*{$")
            local flat = text:match("^menu%s+(.+)$")
            if name then
                def             = { name = name, first = i, body = {}, src = src }
                defs[#defs + 1] = def
                depth           = 1
            elseif flat then
                flats[#flats + 1] = { text = flat, line = i, src = src }
            end
        elseif text == "}" then
            depth = depth - 1
            if depth == 0 then
                def.last = i
            else
                def.body[#def.body + 1] = line
            end
        else
            if text:find("{$") then depth = depth + 1 end
            def.body[#def.body + 1] = line
        end
    end
    if def and not def.last then def.last = #src.lines end
    return defs, flats
end

local function units_of(body)
    local out = {}
    local i   = 1
    while i <= #body do
        local text = strip(body[i])
        if text:find("{$") then
            local depth = 1
            local j     = i
            while depth > 0 and j < #body do
                j = j + 1
                local inner = strip(body[j])
                if inner:find("{$") then
                    depth = depth + 1
                elseif inner == "}" then
                    depth = depth - 1
                end
            end
            local lines = {}
            for k = i, j do lines[#lines + 1] = body[k] end
            out[#out + 1] = { kind = "block", text = text, lines = lines }
            i = j + 1
        else
            local kind = "line"
            if text == "" then
                kind = "loose"
            elseif text:match("^base%s+%S+$") then
                kind = "base"
            end
            out[#out + 1] = { kind = kind, text = text, lines = { body[i] } }
            i = i + 1
        end
    end
    return out
end

local function reindent(lines, first, last)
    local lead = nil
    for k = first, last do
        if lines[k]:find("%S") then
            lead = lines[k]:match("^%s*")
            break
        end
    end
    local out = {}
    for k = first, last do
        local line = lines[k]
        if not line:find("%S") then
            out[#out + 1] = ""
        elseif lead and line:sub(1, #lead) == lead then
            out[#out + 1] = "    " .. line:sub(#lead + 1)
        else
            out[#out + 1] = "    " .. line:match("^%s*(.-)$")
        end
    end
    return out
end

local function holds(rows, action, ref)
    for _, row in ipairs(rows) do
        if not row.separator and row.action == action and (not ref or not row.rows) then return true end
        if row.rows and holds(row.rows, action, ref) then return true end
    end
    return false
end

local function block_with(blocks, action, ref)
    if not blocks then return nil end
    for _, b in ipairs(blocks.list) do
        if holds(b.rows, action, ref) then return b.name end
    end
    return nil
end

local function menu_lines_of(units, base)
    local blocks = base and menus.blocks(base)
    local out    = {}
    local order  = {}
    local loose  = {}
    local root   = menus.root
    local function into(name, lines)
        if not out[name] then
            out[name]         = {}
            order[#order + 1] = name
        end
        for _, line in ipairs(loose) do out[name][#out[name] + 1] = line end
        loose = {}
        for _, line in ipairs(lines) do out[name][#out[name] + 1] = line end
    end
    for _, u in ipairs(units) do
        if u.kind == "loose" then
            for _, line in ipairs(reindent(u.lines, 1, 1)) do loose[#loose + 1] = line end
        elseif u.kind == "line" then
            local f      = menus.split(u.text)
            local target = root
            if base and f and not f.unbind and not f.hide_seq then target = block_with(blocks, f.action) or root end
            into(target, reindent(u.lines, 1, 1))
        elseif u.kind == "block" then
            local f  = menus.split_submenu(u.text)
            local id = f and f.action
            if base and id and id ~= root and blocks and blocks.map[id] then
                into(block_with(blocks, id, true) or root, { "    " .. u.text:gsub("%s*{$", "") })
                into(id, reindent(u.lines, 2, #u.lines - 1))
            else
                into(base and id and block_with(blocks, id) or root, reindent(u.lines, 1, #u.lines))
            end
        end
    end
    if #loose > 0 or (not base and not out[root]) then into(root, {}) end
    local lines = {}
    if base then lines[1] = "base " .. base end
    if out[root] then
        for i = #order, 1, -1 do
            if order[i] == root then table.remove(order, i) end
        end
        table.insert(order, 1, root)
    end
    for _, name in ipairs(order) do
        local body = out[name]
        while #body > 0 and body[#body] == "" do body[#body] = nil end
        while #body > 0 and body[1] == "" do table.remove(body, 1) end
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = name .. " {"
        for _, line in ipairs(body) do lines[#lines + 1] = line end
        lines[#lines + 1] = "}"
    end
    return lines
end

local function plan_menus(user)
    local sources = order_sources(user)
    local defs    = {}
    local by_name = {}
    local flats   = {}
    local dropped = {}
    local taken   = {}
    local rename  = {}
    local cuts    = {}
    local chosen  = menus.fallback
    for _, name in ipairs(menus.names()) do taken[name] = true end
    for _, src in ipairs(sources) do
        local found, loose = scan_menus(src)
        for _, def in ipairs(found) do cuts[#cuts + 1] = { src = src, first = def.first, last = def.last } end
        for _, flat in ipairs(loose) do cuts[#cuts + 1] = { src = src, first = flat.line, last = flat.line } end
        for _, def in ipairs(found) do
            local old = by_name[def.name]
            if old and (src.enabled or not old.src.enabled) then
                dropped[#dropped + 1] = string.format("%s: menu %s", old.src.file, old.name)
                for i, d in ipairs(defs) do
                    if d == old then defs[i] = def end
                end
                by_name[def.name] = def
            elseif old then
                dropped[#dropped + 1] = string.format("%s: menu %s", src.file, def.name)
            else
                defs[#defs + 1]   = def
                by_name[def.name] = def
            end
        end
        for _, flat in ipairs(loose) do
            if src.enabled then
                flats[#flats + 1] = flat
            else
                dropped[#dropped + 1] = string.format("%s: menu %s", src.file, flat.text)
            end
        end
        if src.enabled then
            for _, line in ipairs(src.lines) do
                local val = line:match("^selected_menu=(.*)$")
                if val then chosen = val:match("^%s*(.-)%s*$") end
            end
        end
    end
    local function unique(name)
        local out = name
        local n   = 1
        while taken[out] do
            n   = n + 1
            out = name .. "_" .. n
        end
        taken[out] = true
        return out
    end
    for _, def in ipairs(defs) do
        if menus.is_builtin(def.name) then def.file = unique("old_" .. def.name) end
    end
    for _, def in ipairs(defs) do
        def.file = def.file or unique(def.name)
        if def.file ~= def.name and def.src.enabled then rename[def.name] = def.file end
    end
    local moved = {}
    for _, def in ipairs(defs) do moved[#moved + 1] = string.format("%s: %s -> %s.%s", def.src.file, def.name, def.file, menus.ext) end
    local extra = nil
    if #flats > 0 then extra = { file = unique(preset_files.user), base = rename[chosen] or chosen, flats = flats, chosen = chosen } end
    return { sources = sources, defs = defs, flats = flats, extra = extra, moved = moved, dropped = dropped, rename = rename, cuts = cuts }
end

local function menu_plan_lines(plan, m)
    if #m.moved > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_menu_files", list = m.moved } end
    if m.extra then
        local list = {}
        for _, flat in ipairs(m.flats) do list[#list + 1] = string.format("%s.%s: %s", m.extra.file, menus.ext, flat.text) end
        plan.lines[#plan.lines + 1] = { key = "migrate_menus_rebinds", list = list }
    end
    if #m.dropped > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_menus_dropped", list = m.dropped } end
end

local function has_menus(m)
    return #m.cuts > 0
end

local function write_menu(name, lines)
    platform.ensure_dir(platform.get_conf_dir())
    return tx.write(utils.join_path(platform.get_conf_dir(), name .. "." .. menus.ext), lines)
end

local function new_selection(m, src, line)
    local val = line:match("^selected_menu=(.*)$")
    val       = val and val:match("^%s*(.-)%s*$")
    if not val then return nil end
    if m.extra and src.enabled and val == m.extra.chosen then return m.extra.file end
    return m.rename[val]
end

local function adds_selection(m)
    if not m.extra or m.extra.chosen ~= menus.fallback then return false end
    for _, src in ipairs(m.sources) do
        for _, line in ipairs(src.lines) do
            if src.enabled and line:match("^selected_menu=") then return false end
        end
    end
    return true
end

local function apply_menus()
    local m = plan_menus(nil)
    if not has_menus(m) then return true end
    local pending = {}
    for _, def in ipairs(m.defs) do pending[#pending + 1] = def end
    local written = {}
    local function ready(def)
        local base = nil
        for _, u in ipairs(units_of(def.body)) do
            if u.kind == "base" then base = u.text:match("^base%s+(%S+)$") end
        end
        base = base and (m.rename[base] or base)
        for _, other in ipairs(pending) do
            if other ~= def and other.file == base and not written[base] then return false, base end
        end
        return true, base
    end
    local function convert(def, base)
        local header = {}
        local top    = def.first
        while file_lines.comment(def.src.lines[top - 1]) do top = top - 1 end
        for k = top, def.first - 1 do header[#header + 1] = def.src.lines[k] end
        local units = {}
        for _, u in ipairs(units_of(def.body)) do
            if u.kind ~= "base" then units[#units + 1] = u end
        end
        local lines = menu_lines_of(units, base)
        if #header > 0 then
            header[#header + 1] = ""
            for _, line in ipairs(lines) do header[#header + 1] = line end
            lines = header
        end
        if not write_menu(def.file, lines) then return false end
        written[def.file] = true
        menus.load()
        return true
    end
    while #pending > 0 do
        local picked = nil
        for i, def in ipairs(pending) do
            local ok, base = ready(def)
            if ok then
                picked = i
                if not convert(def, base) then return false end
                break
            end
        end
        if not picked then
            picked = 1
            local _, base = ready(pending[1])
            if not convert(pending[1], base) then return false end
        end
        table.remove(pending, picked)
    end
    if m.extra then
        local units = {}
        for _, flat in ipairs(m.extra.flats) do units[#units + 1] = { kind = "line", text = flat.text, lines = { flat.text } } end
        if not write_menu(m.extra.file, menu_lines_of(units, m.extra.base)) then return false end
        menus.load()
    end

    for _, src in ipairs(m.sources) do
        local cut = {}
        for _, c in ipairs(m.cuts) do
            if c.src == src then cut[#cut + 1] = c end
        end
        local changed = #cut > 0
        local lines   = src.lines
        table.sort(cut, function(a, b) return a.first > b.first end)
        for _, c in ipairs(cut) do
            local top = c.first
            while file_lines.comment(lines[top - 1]) do top = top - 1 end
            for k = c.last, top, -1 do table.remove(lines, k) end
            if file_lines.blank(lines[top]) and (top == 1 or file_lines.blank(lines[top - 1])) then table.remove(lines, top) end
        end
        for k, line in ipairs(lines) do
            local name = new_selection(m, src, line)
            if name then
                lines[k] = "selected_menu=" .. name
                changed  = true
            end
        end
        if changed and not tx.write(src.path, lines) then return false end
    end
    if adds_selection(m) then
        local path  = conf.main_path()
        local lines = read_lines(path)
        lines[#lines + 1] = "selected_menu=" .. m.extra.file
        if not tx.write(path, lines) then return false end
    end
    menus.load()
    return true
end

function M.detect()
    return #scan(has_main()) > 0 or has_main() or #preset_plans() > 0 or has_menus(plan_menus(has_main() and {}))
end

function M.prepare()
    local dir = platform.get_state_dir()
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do
        if name:match("^queue%-%d+%.json$") then fix_queue(utils.join_path(dir, name)) end
    end
end

local function preset_lines(plan)
    local files   = {}
    local moved   = {}
    local toggled = {}
    for _, entry in ipairs(plan.presets) do
        files[#files + 1] = old_presets .. "." .. entry.ext
        for _, name in ipairs(entry.names) do moved[#moved + 1] = string.format("%s.%s: %s", preset_files.user, entry.ext, name) end
        for _, text in ipairs(entry.toggled) do toggled[#toggled + 1] = text end
    end
    plan.lines[#plan.lines + 1] = { key = "migrate_presets_intro", list = files }
    if #moved > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_moved", list = moved } end
    if #toggled > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_states", list = toggled } end
    if #moved == 0 and #toggled == 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_nothing" } end
    if plan.keep_effects then plan.lines[#plan.lines + 1] = { key = "migrate_effects_kept" } end
end

local function touched(plan, m)
    local dir   = platform.get_conf_dir()
    local names = {}
    local seen  = {}
    local function add(name)
        if seen[name] or not platform.file_exists(utils.join_path(dir, name)) then return end
        seen[name]        = true
        names[#names + 1] = name
    end
    if plan.user then
        add("tachytome.conf")
        add("default.conf")
        add("user.conf")
    end
    for _, f in ipairs(plan.files) do add(f.name) end
    for _, entry in ipairs(plan.presets) do
        add(old_presets .. "." .. entry.ext)
        if #entry.moved > 0 then add(preset_files.user .. "." .. entry.ext) end
    end
    if plan.keep_effects or has_menus(m) and adds_selection(m) then add("user.conf") end
    for _, c in ipairs(m.cuts) do add(c.src.file) end
    for _, src in ipairs(has_menus(m) and m.sources or {}) do
        for _, line in ipairs(src.lines) do
            if new_selection(m, src, line) then add(src.file) end
        end
    end
    return names
end

function M.plan()
    menus.load()
    local user    = has_main()
    local found   = scan(user)
    local presets = preset_plans()
    local moves   = plan_menus(user and {})
    if #found == 0 and not user and #presets == 0 and not has_menus(moves) then return nil end

    local plan    = { files = found, user = user, presets = presets, lines = {} }
    local tracks  = {}
    local renamed = {}
    local ported  = {}
    local langs   = {}
    plan.keep_effects = keeps_effects(plan)
    for _, f in ipairs(found) do
        for _, seg in ipairs(f.tracks) do tracks[#tracks + 1] = string.format("%s: tracks=%s", f.name, seg.chain) end
        for _, entry in ipairs(f.renamed) do renamed[#renamed + 1] = entry end
        for _, entry in ipairs(f.ported) do ported[#ported + 1] = entry end
        if #f.languages > 0 then langs[#langs + 1] = f.name end
    end
    if #tracks > 0 then
        plan.lines[#plan.lines + 1] = { key = "migrate_tracks_intro" }
        plan.lines[#plan.lines + 1] = { key = "migrate_tracks", list = tracks }
    end
    if #renamed > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_actions", list = renamed } end
    if #ported > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_settings", list = ported } end
    if #langs > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_language", list = langs } end
    if user then user_lines(plan) end
    if #presets > 0 then
        preset_lines(plan)
    elseif not packs.has_bundled() then
        plan.lines[#plan.lines + 1] = { key = "migrate_pack" }
    end
    if user then moves = plan_menus({ first = plan.user_first }) end
    menu_plan_lines(plan, moves)
    plan.lines[#plan.lines + 1] = { key = "migrate_backup", list = touched(plan, moves) }
    if user then
        plan.done    = "migrate_user_done"
        plan.skipped = "migrate_skipped"
    elseif #tracks > 0 then
        plan.done    = "migrate_tracks_done"
        plan.skipped = "migrate_tracks_skipped"
    elseif #presets > 0 then
        plan.done    = "migrate_presets_done"
        plan.skipped = "migrate_skipped"
    elseif #ported > 0 then
        plan.done    = "migrate_settings_done"
        plan.skipped = "migrate_settings_skipped"
    elseif has_menus(moves) and #renamed == 0 then
        plan.done    = "migrate_menus_done"
        plan.skipped = "migrate_menus_skipped"
    elseif #langs > 0 and #renamed == 0 then
        plan.done    = "migrate_language_done"
        plan.skipped = "migrate_language_skipped"
    else
        plan.done    = "migrate_actions_done"
        plan.skipped = "migrate_actions_skipped"
    end
    return plan
end

local function apply_user(plan, choice)
    if not plan.user or not has_main() then return true end
    platform.ensure_dir(platform.get_conf_dir())
    local lines, kept = build_user()
    if plan.migrate_choices then plan.user_first = choice == 1 end
    if not tx.write(conf.main_path(), lines) or not tx.remove(conf.default_path()) then return false end
    if #kept == 0 then return tx.remove(old_main) end
    return tx.write(old_main, { "configs=" .. table.concat(order_of(kept, plan.user_first), ",") })
end

local function apply_file(f)
    local lines = read_lines(f.path)
    local edits = {}
    for i, line in pairs(f.actions) do lines[i] = line end
    for _, seg in ipairs(f.tracks) do
        for k, row in ipairs(seg.rows) do edits[#edits + 1] = { at = row.line, line = k == 1 and seg.line or nil } end
    end
    for i, insert in pairs(f.settings) do edits[#edits + 1] = { at = i, insert = insert } end
    table.sort(edits, function(a, b) return a.at > b.at end)
    for _, edit in ipairs(edits) do
        if edit.insert then
            for k, line in ipairs(edit.insert) do table.insert(lines, edit.at + k, line) end
        elseif edit.line then
            lines[edit.at] = edit.line
        else
            table.remove(lines, edit.at)
        end
    end
    return tx.write(f.path, lines)
end

function M.apply(plan, choice)
    if not packs.install_bundled() then return false end
    for _, f in ipairs(plan.files) do
        if not apply_file(f) then return false end
    end
    for _, entry in ipairs(plan.presets) do
        if not apply_presets(entry) then return false end
    end
    if not apply_user(plan, choice) then return false end
    if plan.keep_effects and not apply_effects() then return false end
    return apply_menus()
end

function M.skip(plan)
    if not packs.install_bundled() then return false end
    for _, entry in ipairs(plan.presets) do
        if not tx.remove(entry.path) then return false end
    end
    return not plan.user or tx.remove(old_main) and tx.remove(conf.default_path())
end

return M
