local mp           = require 'mp'
local utils        = require 'mp.utils'
local platform     = require 'src.platform'
local file_lines   = require 'src.file_lines'
local conf         = require 'src.conf'
local preset_files = require 'src.preset_files'

local M = {
    version = "3.0.0"
}

local old_keys     = { combine_audio = true, combined_audio_only = true, combined_audio_name = true, audio_tracks = true, video_tracks = true }
local old_actions  = { configs = "config_manager" }
local old_settings = {
    default = { "s stats", "m menu_preset", "c config_manager", "l language", "v version", "U update" },
    simple  = { "m menu_preset", "c config_manager", "l language", "v version" }
}
local stock_eff    = utils.join_path(mp.get_script_directory() or "", "src/migrations/2.0.0/tachytome-effects.conf")
local old_main     = conf.order_path()
local preset_exts  = { "res", "trk", "eff" }

local function read_lines(path)
    return file_lines.read(path) or {}
end

local function write_lines(path, lines)
    return file_lines.write(path, lines)
end

local function backup(path)
    if not platform.file_exists(path) then return nil end
    local bak = path .. ".bak"
    os.remove(bak)
    local ok, err = os.rename(path, bak)
    if not ok then
        mp.msg.warn("Failed to back up " .. path .. ": " .. tostring(err))
        return nil
    end
    return bak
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

local function scan(separator)
    local dir, files = conf_files()
    local found      = {}
    local menus      = {}
    for _, name in ipairs(files) do
        local path    = utils.join_path(dir, name)
        local lines   = read_lines(path)
        local opts    = {}
        local rows    = {}
        local actions = {}
        local renamed = {}
        local blocks  = {}
        local padded  = false
        local menu    = nil
        local depth   = 0
        for i, line in ipairs(lines) do
            local text = line:match("^%s*(.-)%s*$")
            local eq   = line:find("=", 1, true)
            local key  = depth == 0 and eq and line:sub(1, 1) ~= "#" and line:sub(1, eq - 1)
            if key and old_keys[key] then
                opts[key]       = line:sub(eq + 1)
                rows[#rows + 1] = i
            elseif separator and key == "menu_path_separator" and line:sub(eq + 1) ~= "/" then
                actions[i] = key .. "= " .. line:sub(eq + 1) .. " "
                padded     = true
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
        found[#found + 1] = { name = name, path = path, rows = rows, chain = M.chain(opts), actions = actions, renamed = renamed, blocks = blocks, settings = {}, ported = {}, padded = padded }
    end
    for _, menu in pairs(menus) do
        for _, block in ipairs(menu.blocks) do block.base = menu.base end
        if not menu.base then menu.settings = true end
    end
    port_settings(found, menus)
    local out = {}
    for _, f in ipairs(found) do
        if #f.rows > 0 or #f.renamed > 0 or #f.ported > 0 or f.padded then out[#out + 1] = f end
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
    return utils.join_path(platform.get_conf_dir(), preset_files.builtin .. "." .. ext)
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
    local builtin = by_name(units(read_lines(preset_files.builtin_path(ext)), block))
    local stock   = block and by_name(units(read_lines(stock_eff), block)) or {}
    local entry   = { ext = ext, path = path, moved = {}, states = {}, names = {}, toggled = {} }
    for _, u in ipairs(units(lines, block)) do
        local own  = builtin[u.name]
        local same = own and (own.body == u.body or (stock[u.name] and stock[u.name].body == u.body))
        if same and own.disabled ~= u.disabled then
            entry.states[#entry.states + 1]   = string.format("%s/%s = %s", preset_files.builtin, u.name, u.disabled and "off" or "on")
            entry.toggled[#entry.toggled + 1] = string.format("%s/%s %s", preset_files.builtin, u.name, u.disabled and "off" or "on")
        elseif not same then
            local top = preset_files.comment_above(lines, u.first, u.last) or u.first
            if #entry.moved > 0 then entry.moved[#entry.moved + 1] = "" end
            for k = top, u.last do entry.moved[#entry.moved + 1] = lines[k] end
            entry.names[#entry.names + 1] = u.name
        end
    end
    return entry
end

local function preset_plans()
    local out = {}
    for _, ext in ipairs(preset_exts) do
        local entry = plan_presets(ext)
        if entry then out[#out + 1] = entry end
    end
    return out
end

local function apply_presets(entry)
    local add = {}
    for _, line in ipairs(entry.moved) do add[#add + 1] = line end
    if #entry.states > 0 and #add > 0 then add[#add + 1] = "" end
    for _, line in ipairs(entry.states) do add[#add + 1] = line end
    if #add > 0 then
        local path  = preset_files.path(preset_files.user, entry.ext)
        local lines = read_lines(path)
        if #lines > 0 then lines[#lines + 1] = "" end
        for _, line in ipairs(add) do lines[#lines + 1] = line end
        platform.ensure_dir(platform.get_conf_dir())
        if not write_lines(path, lines) then return end
    end
    os.remove(entry.path)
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

local function has_main()
    return platform.file_exists(old_main) and not order_only(read_lines(old_main))
end

function M.detect()
    return #scan() > 0 or has_main() or #preset_plans() > 0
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
        files[#files + 1] = preset_files.builtin .. "." .. entry.ext
        for _, name in ipairs(entry.names) do moved[#moved + 1] = string.format("%s.%s: %s", preset_files.user, entry.ext, name) end
        for _, text in ipairs(entry.toggled) do toggled[#toggled + 1] = string.format("%s.%s: %s", preset_files.user, entry.ext, text) end
    end
    plan.lines[#plan.lines + 1] = { key = "migrate_presets_intro", list = files }
    if #moved > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_moved", list = moved } end
    if #toggled > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_states", list = toggled } end
    if #moved == 0 and #toggled == 0 then plan.lines[#plan.lines + 1] = { key = "migrate_presets_nothing" } end
end

function M.plan()
    local found   = scan(true)
    local user    = has_main()
    local presets = preset_plans()
    if #found == 0 and not user and #presets == 0 then return nil end

    local plan    = { files = found, user = user, presets = presets, lines = {} }
    local tracks  = {}
    local renamed = {}
    local ported  = {}
    local padded  = {}
    for _, f in ipairs(found) do
        if f.padded then padded[#padded + 1] = f.name end
        if #f.rows > 0 then tracks[#tracks + 1] = string.format("%s: tracks=%s", f.name, f.chain) end
        for _, entry in ipairs(f.renamed) do renamed[#renamed + 1] = entry end
        for _, entry in ipairs(f.ported) do ported[#ported + 1] = entry end
    end
    if #tracks > 0 then
        plan.lines[#plan.lines + 1] = { key = "migrate_tracks_intro" }
        plan.lines[#plan.lines + 1] = { key = "migrate_tracks", list = tracks }
    end
    if #renamed > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_actions", list = renamed } end
    if #ported > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_settings", list = ported } end
    if #padded > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_separator", list = padded } end
    if user then user_lines(plan) end
    if #presets > 0 then preset_lines(plan) end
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
    elseif #renamed > 0 then
        plan.done    = "migrate_actions_done"
        plan.skipped = "migrate_actions_skipped"
    else
        plan.done    = "migrate_separator_done"
        plan.skipped = "migrate_separator_skipped"
    end
    return plan
end

function M.apply(plan, choice)
    for _, f in ipairs(plan.files) do
        local lines = read_lines(f.path)
        local edits = {}
        for i, line in pairs(f.actions) do lines[i] = line end
        for k, row in ipairs(f.rows) do edits[#edits + 1] = { at = row, line = k == 1 and f.chain ~= "" and "tracks=" .. f.chain or nil } end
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
        write_lines(f.path, lines)
    end

    for _, entry in ipairs(plan.presets) do apply_presets(entry) end

    if not plan.user or not has_main() then return end
    platform.ensure_dir(platform.get_conf_dir())
    local lines, kept = build_user()
    if plan.migrate_choices then plan.user_first = choice == 1 end
    if not write_lines(conf.main_path(), lines) then return end
    os.remove(conf.default_path())
    if #kept == 0 then return os.remove(old_main) end
    write_lines(old_main, { "configs=" .. table.concat(order_of(kept, plan.user_first), ",") })
end

function M.skip(plan)
    for _, entry in ipairs(plan.presets) do backup(entry.path) end
    if not plan.user then return end
    backup(old_main)
    backup(conf.default_path())
end

return M
