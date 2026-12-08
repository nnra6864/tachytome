local t = ...

local pipe = io.popen("ls src/*.lua src/migrations/*.lua")
for file in pipe:lines() do
    local name = file:gsub("%.lua$", ""):gsub("/", ".")
    t.test("require " .. name, function() require(name) end)
end
pipe:close()
