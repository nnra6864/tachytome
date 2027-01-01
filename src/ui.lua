local mp    = require 'mp'
local fmt   = require 'src.fmt'
local state = require 'src.state'
local theme = require 'src.theme'
local lang  = require 'src.lang'

local M = {}

local file_listeners = {}

function M.on_file(name, fn)
    file_listeners[name] = fn
end

function M.file_loaded()
    for _, fn in pairs(file_listeners) do fn() end
end

function M.clear_osd()
    mp.osd_message("", 0)
end

function M.header(title)
    if type(title) ~= "table" then return title end
    local style = state.opts.menu_path_display
    if style == "last" then return title[#title] end
    local length = style == "short" and state.opts.menu_path_dir_length or 0
    local out    = {}
    for i, part in ipairs(title) do out[i] = i < #title and fmt.shorten(part, length) or part end
    return table.concat(out, state.opts.menu_path_separator)
end

function M.title(title)
    return string.format("%s%s%s%s%s%s", theme.align(7), theme.f(), theme.b(true), theme.c("text_color"), theme.escape(M.header(title)), theme.b(false))
end

function M.dim(text)
    return string.format("\\N%s%s%s%s", theme.f(true), theme.c("dim_text_color"), theme.escape(text), theme.reset())
end

function M.gap()
    return string.format("\\N%s\\h", theme.f(true))
end

function M.dim_lines(lines, gap)
    if not lines or #lines == 0 then return "" end
    local out = {}
    for i, line in ipairs(lines) do
        local indent = #line:match("^ *")
        out[i]       = line == "" and "\\h" or string.rep("\\h", indent) .. theme.escape(line:sub(indent + 1))
    end
    local head = gap and M.gap() or string.format("\\N%s\\h", theme.f(true))
    return string.format("%s\\N%s%s%s%s", head, theme.f(true), theme.c("dim_text_color"), table.concat(out, "\\N"), theme.reset())
end

function M.note(text)
    return string.format("\\N%s%s%s%s", theme.f(true), theme.c("text_color"), theme.escape(text), theme.reset())
end

function M.tips(lines)
    if not state.opts.tips then return "" end
    return M.dim_lines(lines, true)
end

function M.join_tips(first, second)
    local out = {}
    for _, line in ipairs(first or {}) do out[#out + 1] = line end
    if #out > 0 and second and #second > 0 then out[#out + 1] = "" end
    for _, line in ipairs(second or {}) do out[#out + 1] = line end
    return out
end

function M.tip(text)
    if not state.opts.tips or not text then return "" end
    return M.dim(text)
end

local key_rank    = { Tab = 1, ["0-9"] = 2, Enter = 3, ["Shift+Enter"] = 4, Esc = 5 }
local nav_rank    = { history = 1, move = 2, search = 3 }
local action_rank = { add = 1, new = 2, save_as = 3, use = 4, type = 5, rename = 6, position = 7, mode = 8, scaler = 9, path = 10, edit = 11, delete = 12, reset = 13, reset_all = 14 }
local share_rank  = { export = 1, import = 2 }
local open_rank   = { presets = 1, manage = 2, audio = 3, video = 4, language = 5, menus = 6, packs = 7, devices = 8, update = 9, stats = 10, translate = 11, log = 12 }

function M.tooltip(hints)
    if not state.opts.key_hints or #hints == 0 then return "" end
    local groups = { {}, {}, {}, {}, {} }
    for i, hint in ipairs(hints) do
        local key  = hint[1]:match("^[^/]+")
        local row  = key_rank[key] and 2 or nav_rank[hint[2]] and 1 or share_rank[hint[2]] and 4 or open_rank[hint[2]] and 5 or 3
        local rank = key_rank[key] or nav_rank[hint[2]] or share_rank[hint[2]] or open_rank[hint[2]] or action_rank[hint[2]] or 100
        local list = groups[row]
        list[#list + 1] = { rank = rank, i = i, text = lang.t("key_hint", { keys = hint[1], action = lang.t("key_" .. hint[2]) }) }
    end
    local out = string.format("%s\\N%s%s%s", M.gap(), theme.f(true), theme.c("text_color"), theme.escape(lang.t("keys_title")))
    for _, list in ipairs(groups) do
        if #list > 0 then
            table.sort(list, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                return a.i < b.i
            end)
            local parts = {}
            for k, part in ipairs(list) do parts[k] = theme.escape(part.text) end
            out = out .. string.format("\\N%s%s", theme.c("dim_text_color"), table.concat(parts, "\\h\\h"))
        end
    end
    return out .. theme.reset()
end

function M.help_hint()
    if not state.opts.key_hints then return "" end
    local text = lang.t("key_hint", { keys = "?", action = lang.t("key_help") })
    return string.format("\\N%s%s%s%s", theme.f(true), theme.c("dim_text_color"), theme.escape(text), theme.reset())
end

function M.wrap(index, delta, count)
    if count < 1 then return index end
    return (index - 1 + delta) % count + 1
end

function M.number_key(i)
    if i <= 9 then return tostring(i) end
    if i == 10 then return "0" end
    return nil
end

function M.number_prefix(i)
    local key = M.number_key(i)
    return key and key .. " -> " or string.rep("\\h", 5)
end

function M.visible(count, keep)
    local out = {}
    for i = 1, count do
        if keep(i) then out[#out + 1] = i end
    end
    return out
end

function M.position(vis, index)
    for k, i in ipairs(vis) do
        if i == index then return k end
    end
    return 0
end

function M.step(vis, index, delta)
    if #vis == 0 then return index end
    local at = M.position(vis, index)
    if at == 0 then return vis[1] end
    return vis[M.wrap(at, delta, #vis)]
end

function M.tip_lines(all)
    if not state.opts.tips then return 0 end
    local most = 0
    for _, lines in pairs(all) do most = math.max(most, #lines) end
    return most > 0 and most + 1 or 0
end

local function row_count(tip_lines)
    local free = 720 - 4 * state.opts.font_size - (6 + (tip_lines or 4)) * state.opts.small_font_size
    return math.max(5, math.floor(free / state.opts.font_size))
end

function M.list(count, cursor, line, tip_lines)
    local visible_rows = row_count(tip_lines)
    local start_idx    = math.max(1, cursor - math.floor(visible_rows / 2))
    local end_idx      = math.min(count, start_idx + visible_rows - 1)
    if end_idx - start_idx < visible_rows - 1 then start_idx = math.max(1, end_idx - visible_rows + 1) end

    local text = start_idx > 1 and "\\N\\h\\h..." or ""
    for i = start_idx, end_idx do
        local prefix = i == cursor and theme.c("value_color") .. "\\h> " or "\\h\\h"
        text = text .. string.format("\\N%s%s%s%s", theme.c("text_color"), prefix, line(i), theme.reset())
    end
    if end_idx < count then text = text .. "\\N\\h\\h..." end
    return text
end

function M.rows(rows)
    local max_key_len   = 0
    local max_label_len = 0
    for _, row in ipairs(rows) do
        max_key_len = math.max(max_key_len, fmt.text_len(row.keys))
        if row.value then max_label_len = math.max(max_label_len, fmt.text_len(row.label)) end
    end

    local text = ""
    for _, row in ipairs(rows) do
        local key_pad = string.rep("\\h", max_key_len - fmt.text_len(row.keys))
        local line    = string.format("%s%s -> %s", key_pad, theme.escape(row.keys), theme.escape(row.label))
        if row.value then
            local val_pad = string.rep("\\h", max_label_len - fmt.text_len(row.label) + 1)
            line = string.format("%s%s> %s%s%s", line, val_pad, theme.c("value_color"), theme.escape(row.value), theme.reset())
        end
        text = text .. "\\N" .. line
    end
    return text
end

return M
