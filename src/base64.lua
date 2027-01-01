local M = {}

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local index    = {}
for i = 1, #alphabet do index[alphabet:sub(i, i)] = i - 1 end

function M.encode(text)
    local out = {}
    for i = 1, #text, 3 do
        local a, b, c = text:byte(i, i + 2)
        local n       = a * 65536 + (b or 0) * 256 + (c or 0)
        local chars   = {}
        for k = 3, 0, -1 do
            local v      = math.floor(n / 64 ^ k) % 64
            chars[4 - k] = alphabet:sub(v + 1, v + 1)
        end
        if not b then chars[3] = "=" end
        if not c then chars[4] = "=" end
        out[#out + 1] = table.concat(chars)
    end
    return table.concat(out)
end

function M.decode(text)
    text = text:gsub("%s", "")
    if #text % 4 ~= 0 or text:find("[^%w+/=]") or text:find("=[^=]") then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local n    = 0
        local pads = 0
        for k = 0, 3 do
            local ch = text:sub(i + k, i + k)
            if ch == "=" then pads = pads + 1 end
            n = n * 64 + (index[ch] or 0)
        end
        local bytes = { math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256 }
        for k = 1, 3 - pads do out[#out + 1] = string.char(bytes[k]) end
    end
    return table.concat(out)
end

return M
