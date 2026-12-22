local utils = require 'mp.utils'

local M = {}

local all = { "forgejo", "gitlab", "cgit" }

local function encode(s)
    return (s:gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end))
end

function M.kinds(r)
    local host = r.host:lower()
    if host == "github.com" then return { "github" } end
    if host == "codeberg.org" or host:find("forgejo", 1, true) or host:find("gitea", 1, true) then return { "forgejo" } end
    if host:find("gitlab", 1, true) then return { "gitlab" } end
    return all
end

function M.file(kind, r, ref, ref_kind, path, anchor)
    local frag = (anchor and anchor ~= "") and "#" .. anchor or ""
    if kind == "github" then return r.web .. "/blob/" .. ref .. "/" .. path .. frag end
    if kind == "gitlab" then return r.web .. "/-/blob/" .. ref .. "/" .. path .. frag end
    if kind == "cgit" then return r.web .. "/tree/" .. path .. "?" .. (ref_kind == "commit" and "id" or "h") .. "=" .. ref .. frag end
    return r.web .. "/src/" .. ref_kind .. "/" .. ref .. "/" .. path .. frag
end

function M.archive(kind, r, ref)
    local name = r.path:match("([^/]+)$")
    if kind == "gitlab" then return r.web .. "/-/archive/" .. ref .. "/" .. name .. "-" .. ref .. ".tar.gz" end
    if kind == "cgit" then return r.web .. "/snapshot/" .. name .. "-" .. ref .. ".tar.gz" end
    return r.web .. "/archive/" .. ref .. ".tar.gz"
end

function M.ref_archive(kind, r, t)
    local plain = kind == "gitlab" or kind == "cgit"
    return M.archive(kind, r, plain and t.name or t.ref)
end

function M.release_file(kind, r, tag, name)
    if kind == "cgit" then return nil end
    if kind == "gitlab" then return r.web .. "/-/releases/" .. tag .. "/downloads/" .. name end
    return r.web .. "/releases/download/" .. tag .. "/" .. name
end

function M.api(kind, r)
    if kind == "github" then return "https://api.github.com/repos/" .. r.path end
    if kind == "gitlab" then return r.scheme .. "://" .. r.host .. "/api/v4/projects/" .. encode(r.path) end
    if kind == "forgejo" then return r.scheme .. "://" .. r.host .. "/api/v1/repos/" .. r.path end
    return nil
end

function M.latest(kind, r)
    local base = M.api(kind, r)
    if not base then return nil end
    return base .. (kind == "gitlab" and "/releases/permalink/latest" or "/releases/latest")
end

function M.names_url(kind, r, what)
    local base = M.api(kind, r)
    if not base then return nil end
    if kind == "gitlab" then return base .. "/repository/" .. what .. "?per_page=100" end
    return base .. "/" .. what .. (kind == "github" and "?per_page=100" or "?limit=100")
end

function M.names(r, what, run, callback)
    local kinds = M.kinds(r)
    local function try(i, last_err)
        local kind = kinds[i]
        if not kind then return callback(nil, last_err) end
        local url = M.names_url(kind, r, what)
        if not url then return try(i + 1, last_err) end
        run({ "curl", "-fsSL", url }, function(ok, out, err)
            local data = ok and utils.parse_json(out)
            if type(data) ~= "table" then return try(i + 1, last_err or err) end
            local names = {}
            for _, item in ipairs(data) do
                if type(item) == "table" and item.name then names[#names + 1] = item.name end
            end
            callback(names, nil, kind)
        end)
    end
    try(1)
end

function M.list(r, fn)
    local out = {}
    for _, kind in ipairs(M.kinds(r)) do
        local v = fn(kind)
        if v then out[#out + 1] = v end
    end
    return out
end

return M
