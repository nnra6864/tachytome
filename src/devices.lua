local M = {}

M.here = "local"

local name_max     = 63
local default_port = 23800

function M.name_ok(name)
    return name ~= M.here and #name <= name_max and name:find("^[%w._-]+$") ~= nil
end

local function port_ok(port)
    local n = port:find("^%d+$") and tonumber(port)
    return n and n >= 1 and n <= 65535 or false
end

local function split_address(address)
    local host, rest = address:match("^%[([%x:.]+)%](.*)$")
    if host then
        if rest == "" then return host end
        local port = rest:match("^:(.+)$")
        return port and port_ok(port) and host or nil, port
    end
    if address:find("^[%x:.]+$") and select(2, address:gsub(":", "")) > 1 then return address end
    if address:find("^[%w._-]+$") then return address end
    local name, port = address:match("^([%w._-]+):(.+)$")
    if name and port_ok(port) then return name, port end
end

function M.address_ok(address)
    return split_address(address) ~= nil
end

function M.own_port(address)
    local _, port = split_address(address)
    return port and tonumber(port) ~= default_port and port or nil
end

function M.addresses(text)
    local out  = {}
    local seen = {}
    for part in (text:gsub("%s", "") .. ","):gmatch("(.-),") do
        if part ~= "" and not M.address_ok(part) then return nil end
        if part ~= "" and not seen[part] then
            seen[part]    = true
            out[#out + 1] = part
        end
    end
    return #out > 0 and out or nil
end

function M.find(list, name)
    for i, row in ipairs(list) do
        if row.name == name then return row, i end
    end
end

function M.clean(raw)
    local list = {}
    for _, entry in ipairs(type(raw) == "table" and raw or {}) do
        local name      = type(entry) == "table" and type(entry.name) == "string" and entry.name or ""
        local here      = name == M.here
        local addresses = not here and type(entry.addresses) == "table" and M.addresses(table.concat(entry.addresses, ",")) or {}
        if (here or M.name_ok(name) and #addresses > 0) and not M.find(list, name) then
            list[#list + 1] = { name = name, addresses = addresses, on = entry.on ~= false }
        end
    end
    if not M.find(list, M.here) then list[#list + 1] = { name = M.here, addresses = {}, on = true } end
    return list
end

local function default_names(address)
    local host, port = split_address(address)
    local name       = (host or ""):gsub("[^%w._-]+", "-"):gsub("^-+", ""):sub(1, name_max - 6)
    if name == "" or name == M.here then name = "device" end
    return name, port and name .. "-" .. port
end

function M.default_name(address, list)
    local name, with_port = default_names(address)
    if not M.find(list, name) then return name end
    return with_port and not M.find(list, with_port) and with_port or nil, name
end

function M.has_default_name(row)
    for _, address in ipairs(row.addresses) do
        local name, with_port = default_names(address)
        if row.name == name or row.name == with_port then return true end
    end
    return false
end

local function without(list, name)
    local out = {}
    for _, row in ipairs(list) do
        if row.name ~= name then out[#out + 1] = row end
    end
    return out
end

M.without = without

local function add_addresses(row, addresses)
    row.addresses = M.addresses(table.concat(row.addresses, ",") .. "," .. table.concat(addresses, ","))
end

function M.adopt(list, p)
    local row   = p.name and M.find(list, p.name)
    local other = M.find(list, p.key)
    if row and row == other then return { list = list, name = p.key } end
    if not row and not other then
        list[#list + 1] = { name = p.key, addresses = { p.address }, on = true }
        return { list = list, name = p.key }
    end
    local paired = row and p.known[row.name]
    if other and (p.known[p.key] or not row) then
        local addresses = row and not paired and row.addresses or { p.address }
        if p.replaced then
            other.addresses = addresses
        else
            add_addresses(other, addresses)
        end
        return { list = row and not paired and without(list, row.name) or list, name = p.key }
    end
    if paired then return { replace = true, name = row.name } end
    if not other and M.has_default_name(row) then
        row.name = p.key
        return { list = list, name = p.key }
    end
    return { list = list, name = row.name, rename = true }
end

return M
