local mp          = require 'mp'
local utils       = require 'mp.utils'
local platform    = require 'src.platform'
local file_lines  = require 'src.file_lines'
local conf        = require 'src.conf'
local menus       = require 'src.menus'
local packs       = require 'src.packs'
local tx          = require 'src.migrations.transaction'
local tracks_step = require 'src.migrations.3_0_0'

local M = {
    version       = "2.0.0",
    follow_latest = true
}

local opts_dir    = mp.command_native({"expand-path", "~~/script-opts"})
local old_conf    = utils.join_path(opts_dir, "tachytome.conf")
local old_eff     = utils.join_path(opts_dir, "tachytome-effects.conf")
local stock_dir   = utils.join_path(mp.get_script_directory() or "", "src/migrations/1.0.0")
local actions     = { ignore = "none", first_audio_only = "combined_audio_only" }
local options     = { first_audio_only = "combined_audio_only" }
local legacy      = { combine_audio = true, combined_audio_only = true, combined_audio_name = true }
local old_effects = "blur_fade"
local bases       = { builtin = "simple", default = "simple", example = "simple", nested = "default" }

local function read_lines(path)
    return file_lines.read(path) or {}
end

local function strip(line)
    local hash = line:find("#", 1, true)
    if hash then line = line:sub(1, hash - 1) end
    return line:match("^%s*(.-)%s*$")
end

local function words(text)
    local list = {}
    for w in text:gmatch("%S+") do list[#list + 1] = w end
    return list
end

local function parse_conf(path)
    local parsed = { opts = {}, order = {}, blocks = {}, flats = {} }
    local block  = nil
    for _, line in ipairs(read_lines(path)) do
        local content = strip(line)
        local w       = words(content)
        local eq      = line:find("=", 1, true)
        if block then
            if content == "end" then
                parsed.blocks[#parsed.blocks + 1] = block
                block = nil
            elseif content ~= "" then
                block.lines[#block.lines + 1] = content
            end
        elseif w[1] == "keymap" and #w == 2 then
            block = { name = w[2], lines = {} }
        elseif w[1] == "keymap" and #w == 3 then
            parsed.flats[#parsed.flats + 1] = { seq = w[2], action = w[3] }
        elseif eq and line:sub(1, 1) ~= "#" then
            local key = line:sub(1, eq - 1)
            if parsed.opts[key] == nil then parsed.order[#parsed.order + 1] = key end
            parsed.opts[key] = line:sub(eq + 1)
        end
    end
    return parsed
end

local function parse_effects(path)
    local list  = {}
    local block = nil
    for _, line in ipairs(read_lines(path)) do
        local content = strip(line)
        local w       = words(content)
        if block then
            block.raw[#block.raw + 1] = line
            if content == "end" then
                list[#list + 1] = block
                block = nil
            elseif content ~= "" then
                block.lines[#block.lines + 1] = content
            end
        elseif w[1] == "effect" and #w == 2 then
            block = { name = w[2], lines = {}, raw = { line } }
        end
    end
    return list
end

local function same_block(a, b)
    if not b or #a.lines ~= #b.lines then return false end
    for i, line in ipairs(a.lines) do
        if line ~= b.lines[i] then return false end
    end
    return true
end

local function by_name(blocks)
    local map = {}
    for _, b in ipairs(blocks) do map[b.name] = b end
    return map
end

local function builtin_options()
    local opts = {}
    for _, line in ipairs(read_lines(conf.builtin_path)) do
        local key = line:match("^([%w_]+)=")
        if key then opts[key] = true end
    end
    return opts
end

local function own_conf()
    local own = { opts = {}, menus = {}, flats = {} }
    for _, line in ipairs(read_lines(conf.main_path())) do
        local text = strip(line)
        local key  = line:match("^([%w_]+)=")
        local menu = text:match("^menu%s+([^%s{]+)%s*{$")
        if key then own.opts[key] = true end
        if menu then own.menus[menu] = true end
        if not menu and text:find("^menu%s") then own.flats[table.concat(words(text), " ")] = true end
    end
    return own
end

local function old_data_dir()
    if platform.name ~= "linux" then return nil end
    local base = os.getenv("XDG_DATA_HOME") or ""
    if base == "" then base = utils.join_path(os.getenv("HOME") or "~", ".local/share") end
    return utils.join_path(base, "tachytome")
end

local function fix_queue(path)
    local data = file_lines.read_json(path)
    if type(data) ~= "table" then return end
    for _, item in ipairs(data.items or data) do
        if type(item) == "table" and item.first_audio_only ~= nil then
            item.combined_audio_only = item.first_audio_only
            item.first_audio_only    = nil
        end
    end
    file_lines.write_json(path, data)
end

local function old_options()
    for _, line in ipairs(read_lines(old_conf)) do
        local text = strip(line)
        if text ~= "" and text:sub(1, 8) ~= "configs=" then return true end
    end
    return false
end

local function keeps_options()
    return old_options() and not platform.file_exists(conf.order_path())
end

local function effects_path()
    return utils.join_path(platform.get_conf_dir(), "custom.eff")
end

local function asks()
    return keeps_options() or platform.file_exists(old_eff)
end

function M.detect()
    local old = old_data_dir()
    return asks() or (old ~= nil and utils.file_info(old) ~= nil)
end

function M.prepare()
    local new = platform.get_state_dir()
    local old = old_data_dir()
    if old and old ~= new and utils.file_info(old) then
        for _, name in ipairs(utils.readdir(old, "files") or {}) do
            local dest = utils.join_path(new, name)
            if not utils.file_info(dest) then
                local ok, err = os.rename(utils.join_path(old, name), dest)
                if not ok then mp.msg.warn("Failed to move " .. name .. " to " .. new .. ": " .. tostring(err)) end
            end
        end
        os.remove(old)
    end

    local legacy = utils.join_path(new, "queue.json")
    if utils.file_info(legacy) then os.rename(legacy, utils.join_path(new, "queue-0.json")) end
    for _, name in ipairs(utils.readdir(new, "files") or {}) do
        if name:match("^queue%-%d+%.json$") then fix_queue(utils.join_path(new, name)) end
    end
end

function M.plan()
    if not asks() then return nil end

    local plan = { options = {}, dropped = {}, menus = {}, menu_lines = {}, effects = {}, effect_lines = {}, backups = {} }
    local known = builtin_options()
    local own   = own_conf()

    if keeps_options() then
        local stock  = parse_conf(utils.join_path(stock_dir, "tachytome.conf"))
        local user   = parse_conf(old_conf)
        local stocks = by_name(stock.blocks)

        local old_tracks = {}
        for _, key in ipairs(user.order) do
            local val = user.opts[key]
            local new = options[key] or key
            if key ~= "selected_keymap" and val ~= stock.opts[key] then
                if legacy[new] then
                    old_tracks[new] = val
                elseif known[new] and not own.opts[new] then
                    plan.options[#plan.options + 1] = { key = new, val = val }
                elseif not known[new] then
                    plan.dropped[#plan.dropped + 1] = key
                end
            end
        end
        local chain = tracks_step.chain(old_tracks)
        if chain ~= "" and not own.opts.tracks then plan.options[#plan.options + 1] = { key = "tracks", val = chain } end

        local effects = user.opts.effects_presets or stock.opts.effects_presets
        plan.keep_effects = effects == stock.opts.effects_presets and not own.opts.effects_presets

        local renamed = {}
        local kept    = {}
        for _, b in ipairs(user.blocks) do
            if not same_block(b, stocks[b.name]) then
                local name = b.name
                if menus.is_builtin(name) or name == "builtin" then name = "old_" .. name end
                renamed[b.name] = name
                if not own.menus[name] then kept[#kept + 1] = b end
            end
        end

        local function base(name)
            return renamed[name] or bases[name] or name
        end

        local function action(name)
            return actions[name] or name
        end

        for _, b in ipairs(kept) do
            plan.menus[#plan.menus + 1] = renamed[b.name]
            plan.menu_lines[#plan.menu_lines + 1] = ""
            plan.menu_lines[#plan.menu_lines + 1] = "menu " .. renamed[b.name] .. " {"
            for _, line in ipairs(b.lines) do
                local w = words(line)
                if w[1] == "base" and #w == 2 then
                    plan.menu_lines[#plan.menu_lines + 1] = "    base " .. base(w[2])
                elseif #w == 2 then
                    plan.menu_lines[#plan.menu_lines + 1] = "    " .. w[1] .. " " .. action(w[2])
                end
            end
            plan.menu_lines[#plan.menu_lines + 1] = "}"
        end

        local flats = {}
        for _, f in ipairs(user.flats) do
            local line = "menu " .. f.seq .. " " .. action(f.action)
            if not own.flats[line] then flats[#flats + 1] = line end
        end
        if #flats > 0 then plan.menu_lines[#plan.menu_lines + 1] = "" end
        for _, line in ipairs(flats) do plan.menu_lines[#plan.menu_lines + 1] = line end
        plan.rebinds = #flats

        plan.backups[#plan.backups + 1] = "tachytome.conf"
        plan.old_conf                   = true
    end

    if platform.file_exists(old_eff) then
        local stocks = by_name(parse_effects(utils.join_path(stock_dir, "tachytome-effects.conf")))
        local own_eff = by_name(parse_effects(effects_path()))
        for _, b in ipairs(parse_effects(old_eff)) do
            if not same_block(b, stocks[b.name]) and not own_eff[b.name] then
                plan.effects[#plan.effects + 1] = b.name
                if #plan.effect_lines > 0 then plan.effect_lines[#plan.effect_lines + 1] = "" end
                for _, line in ipairs(b.raw) do plan.effect_lines[#plan.effect_lines + 1] = line end
            end
        end
        plan.backups[#plan.backups + 1] = "tachytome-effects.conf"
        plan.old_eff                    = true
    end

    plan.lines = { { key = "migrate_intro" } }
    if #plan.options > 0 then
        local list = {}
        for _, o in ipairs(plan.options) do list[#list + 1] = o.key .. "=" .. o.val end
        plan.lines[#plan.lines + 1] = { key = "migrate_options", list = list }
    else
        plan.lines[#plan.lines + 1] = { key = "migrate_no_options" }
    end
    if #plan.dropped > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_dropped", list = plan.dropped } end
    if #plan.menus > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_menus", list = plan.menus } end
    if (plan.rebinds or 0) > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_rebinds", count = plan.rebinds } end
    if not own.opts.selected_menu then plan.lines[#plan.lines + 1] = { key = "migrate_menu" } end
    if #plan.effects > 0 then plan.lines[#plan.lines + 1] = { key = "migrate_effects", list = plan.effects } end
    if not packs.has_bundled() then plan.lines[#plan.lines + 1] = { key = "migrate_pack" } end
    if plan.keep_effects then plan.lines[#plan.lines + 1] = { key = "migrate_effects_kept" } end
    if platform.file_exists(conf.main_path()) and (#plan.options > 0 or #plan.menu_lines > 0 or plan.keep_effects) then plan.backups[#plan.backups + 1] = "user.conf" end
    if platform.file_exists(effects_path()) and #plan.effects > 0 then plan.backups[#plan.backups + 1] = "custom.eff" end
    plan.lines[#plan.lines + 1] = { key = "migrate_backup", list = plan.backups }
    return plan
end

local function append(path, added)
    if #added == 0 then return true end
    local lines = read_lines(path)
    for _, line in ipairs(added) do
        if #lines > 0 or line ~= "" then lines[#lines + 1] = line end
    end
    return tx.write(path, lines)
end

local function put_away(plan)
    if plan.old_conf and not tx.remove(old_conf) then return false end
    return not plan.old_eff or tx.remove(old_eff)
end

function M.apply(plan)
    if not packs.install_bundled() then return false end
    platform.ensure_dir(platform.get_conf_dir())

    local lines = {}
    for _, o in ipairs(plan.options) do lines[#lines + 1] = o.key .. "=" .. o.val end
    if plan.keep_effects then lines[#lines + 1] = "effects_presets=" .. old_effects end
    for _, line in ipairs(plan.menu_lines) do lines[#lines + 1] = line end

    local effects = {}
    if #plan.effect_lines > 0 and platform.file_exists(effects_path()) then effects[1] = "" end
    for _, line in ipairs(plan.effect_lines) do effects[#effects + 1] = line end

    return append(conf.main_path(), lines) and append(effects_path(), effects) and put_away(plan)
end

function M.skip(plan)
    return packs.install_bundled() and put_away(plan)
end

return M
