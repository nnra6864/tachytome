local menus = require 'src.menus'

local M = {}

local INDENT = "    "

function M.set(node, line)
    node.raw  = nil
    node.line = line
    node.text = menus.strip(line)
end

function M.new(line, block)
    local node = {}
    M.set(node, line)
    if block then node.children = {} end
    return node
end

function M.parse(lines)
    local root  = { children = {} }
    local stack = { root }
    for _, raw in ipairs(lines) do
        local text = menus.strip(raw)
        local top  = stack[#stack]
        if text == "}" and #stack > 1 then
            top.close     = raw
            stack[#stack] = nil
        elseif text:find("{$") then
            local node = { raw = raw, line = raw:match("^%s*(.-)%s*$"), text = text, children = {} }
            top.children[#top.children + 1] = node
            stack[#stack + 1]               = node
        else
            top.children[#top.children + 1] = { raw = raw, line = raw:match("^%s*(.-)%s*$"), text = text }
        end
    end
    return root
end

function M.lines(root)
    local out = {}
    local function emit(nodes, depth)
        for _, node in ipairs(nodes) do
            out[#out + 1] = node.raw or (node.line ~= "" and string.rep(INDENT, depth) .. node.line or "")
            if node.children then
                emit(node.children, depth + 1)
                out[#out + 1] = node.close or string.rep(INDENT, depth) .. "}"
            end
        end
    end
    emit(root.children, 0)
    return out
end

function M.kind(node, depth)
    if node.children then return depth == 0 and "block" or "submenu" end
    if node.text == "" then return node.line:find("%S") and "comment" or "blank" end
    if depth == 0 then return node.text:match("^base%s+%S+$") and "base" or "invalid" end
    if menus.show_names(node.text) then return "show" end
    if menus.split(node.text) then return "entry" end
    return "invalid"
end

function M.name(node)
    return menus.block_name(node.text)
end

function M.base(root)
    for _, node in ipairs(root.children) do
        if M.kind(node, 0) == "base" then return node.text:match("^base%s+(%S+)$"), node end
    end
    return nil
end

function M.set_base(root, name)
    local _, node = M.base(root)
    if node and name then return M.set(node, "base " .. name) end
    if node then
        for i, other in ipairs(root.children) do
            if other == node then
                table.remove(root.children, i)
                if root.children[i] and M.kind(root.children[i], 0) == "blank" then table.remove(root.children, i) end
                return
            end
        end
    end
    if not name then return end
    local at = 1
    while root.children[at] and M.kind(root.children[at], 0) == "comment" do at = at + 1 end
    table.insert(root.children, at, M.new("base " .. name))
    if root.children[at + 1] then table.insert(root.children, at + 1, M.new("")) end
end

function M.block(root, name)
    for _, node in ipairs(root.children) do
        if node.children and M.name(node) == name then return node end
    end
    return nil
end

function M.block_names(root)
    local out = {}
    for _, node in ipairs(root.children) do
        local name = node.children and M.name(node)
        if name then out[#out + 1] = name end
    end
    return out
end

function M.add_block(root, name)
    local last = root.children[#root.children]
    if last and M.kind(last, 0) ~= "blank" then root.children[#root.children + 1] = M.new("") end
    local node = M.new(name .. " {", true)
    root.children[#root.children + 1] = node
    return node
end

function M.rename(root, from, to)
    local function walk(nodes)
        for _, node in ipairs(nodes) do
            if node.children then
                walk(node.children)
            else
                local f = menus.split(node.text)
                if f and f.action == from then
                    f.action = to
                    M.set(node, menus.join(f))
                end
            end
        end
    end
    for _, node in ipairs(root.children) do
        if node.children and M.name(node) == from then
            M.set(node, to .. " {")
        elseif node.children then
            walk(node.children)
        end
    end
end

function M.entry_line(nodes, f)
    local count = {}
    local best  = nil
    for _, node in ipairs(nodes) do
        local g = not node.children and menus.split(node.text)
        if g and not g.add and not g.hide then
            local w  = #(node.line:match("^%S+%s+") or "")
            count[w] = (count[w] or 0) + 1
            if not best or count[w] > count[best] then best = w end
        end
    end
    local line = menus.join(f)
    if f.add or f.hide or not best then return line end
    return f.seq .. string.rep(" ", math.max(1, best - #f.seq)) .. line:sub(#f.seq + 2)
end

function M.seq(node)
    local f = node.children and menus.split_submenu(node.text) or menus.split(node.text)
    return f and f.seq
end

local function taken(nodes, except)
    local out = {}
    for _, node in ipairs(nodes) do
        local seq = node ~= except and M.seq(node)
        if seq then
            out[seq]                 = true
            out[seq:match("^[^-]*")] = true
        end
    end
    return out
end

function M.taken_by(nodes, seq, except)
    for _, node in ipairs(nodes) do
        local own = node ~= except and M.seq(node)
        if own and (own == seq or own:match("^[^-]*") == seq or seq:match("^[^-]*") == own) then return node end
    end
    return nil
end

function M.free_key(nodes, words)
    local used  = taken(nodes)
    local tried = {}
    local function try(c)
        if c == "" or tried[c] then return nil end
        tried[c] = true
        if not used[c] then return c end
        return nil
    end
    for _, case in ipairs({ string.lower, string.upper }) do
        for _, word in ipairs(words) do
            for c in word:gmatch("%w") do
                local key = try(case(c))
                if key then return key end
            end
        end
    end
    for c in ("abcdefghijklmnopqrstuvwxyz0123456789"):gmatch(".") do
        local key = try(c)
        if key then return key end
    end
    return nil
end

return M
