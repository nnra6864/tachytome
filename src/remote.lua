local M = {}

function M.parse(url)
    local scheme, host, path = url:match("^(%a[%w+.-]*)://([^/]+)/(.+)$")
    if not host then
        host, path = url:match("^[^@/]+@([^:/]+):(.+)$")
    end
    if not host then return nil end
    host = host:gsub("^.*@", "")
    path = path:gsub("^/+", ""):gsub("/+$", ""):gsub("%.git$", "")
    if scheme ~= "http" and scheme ~= "https" then
        host   = host:gsub(":%d+$", "")
        scheme = "https"
    end
    return { scheme = scheme, host = host, path = path, web = scheme .. "://" .. host .. "/" .. path }
end

return M
