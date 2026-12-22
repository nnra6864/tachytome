package.path = "./?.lua;" .. package.path

local stub = require 'tests.mp_stub'
local root = os.getenv("PWD") or "."
stub.install(root)
os.execute("mkdir -p '" .. stub.config_home .. "/script-opts/tachytome/packs' && cp -r packs/tachytome '" .. stub.config_home .. "/script-opts/tachytome/packs/'")

local t = {
    passed = 0,
    failed = 0,
    update = os.getenv("UPDATE") == "1",
    stub   = stub
}

local function show(v, depth)
    depth = depth or 0
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" or depth > 4 then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. show(v[k], depth + 1) end
    return "{" .. table.concat(out, ", ") .. "}"
end

t.show = show

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

function t.eq(got, want, label)
    if same(got, want) then return end
    error(string.format("%s\n    got:  %s\n    want: %s", label or "values differ", show(got), show(want)), 2)
end

function t.ok(v, label)
    if v then return end
    error(label or "expected a true value", 2)
end

local current_file = nil
local shard, shards = (os.getenv("SHARD") or "1/1"):match("^(%d+)/(%d+)$")

function t.test(name, fn)
    local sum = 0
    for i = 1, #name do sum = (sum * 31 + name:byte(i)) % 65521 end
    if sum % tonumber(shards) ~= tonumber(shard) - 1 then return end
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        t.passed = t.passed + 1
    else
        t.failed = t.failed + 1
        io.stderr:write(string.format("FAIL %s: %s\n  %s\n", current_file, name, err))
    end
end

function t.snapshot(name, text)
    local path = "tests/snapshots/" .. name .. ".txt"
    local f    = io.open(path, "r")
    if not f or t.update then
        if f then f:close() end
        os.execute("mkdir -p tests/snapshots")
        local w = assert(io.open(path, "w"))
        w:write(text)
        w:close()
        return
    end
    local want = f:read("*a")
    f:close()
    if want ~= text then
        error(string.format("snapshot %s differs, UPDATE=1 rewrites it\n    got:\n%s\n    want:\n%s", name, text, want), 2)
    end
end

local files = {}
local pipe  = io.popen("ls tests/test_*.lua")
for line in pipe:lines() do files[#files + 1] = line end
pipe:close()
table.sort(files)

local only = arg[1]
for _, file in ipairs(files) do
    if not only or file:find(only, 1, true) then
        current_file = file
        local chunk, err = loadfile(file)
        if not chunk then
            t.failed = t.failed + 1
            io.stderr:write("FAIL " .. file .. ": " .. err .. "\n")
        else
            local ok, run_err = xpcall(function() chunk(t) end, debug.traceback)
            if not ok then
                t.failed = t.failed + 1
                io.stderr:write("FAIL " .. file .. ": " .. run_err .. "\n")
            end
        end
    end
end

stub.cleanup()
print(string.format("%d passed, %d failed", t.passed, t.failed))
os.exit(t.failed == 0 and 0 or 1)
