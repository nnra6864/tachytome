local t     = ...
local state = require 'src.state'

local function reset()
    state.restore({})
end

t.test("set keeps only real overrides", function()
    reset()
    state.set("quality", 40)
    t.eq(state.session.quality, 40)
    t.eq(state.opts.quality, 40)
    state.set("quality", state.config.quality)
    t.eq(state.session.quality, nil)
    state.set("quality", 41)
    state.clear("quality")
    t.eq(state.opts.quality, state.config.quality)
end)

t.test("lossless turns off accurate, effects and resolution", function()
    reset()
    state.set("accurate_cut", true)
    state.set("effects_enabled", true)
    state.set("resolution_enabled", true)
    t.eq(state.set("lossless_cut", true), { "accurate_cut", "effects_enabled", "resolution_enabled" })
    t.eq(state.opts.accurate_cut, false)
    t.eq(state.set("lossless_cut", false), {})
end)

t.test("accurate, effects and resolution turn off lossless", function()
    for _, key in ipairs({ "accurate_cut", "effects_enabled", "resolution_enabled" }) do
        reset()
        state.set(key, false)
        state.set("lossless_cut", true)
        t.eq(state.set(key, true), { "lossless_cut" }, key)
        t.eq(state.opts.lossless_cut, false, key)
    end
end)

t.test("snapshot and restore", function()
    reset()
    state.set("quality", 12)
    local snap = state.snapshot()
    state.set("quality", 13)
    state.restore(snap)
    t.eq(state.opts.quality, 12)
    reset()
end)

t.test("only state.lua writes state.opts", function()
    local pipe = io.popen("ls src/*.lua src/migrations/*.lua main.lua")
    for file in pipe:lines() do
        if file ~= "src/state.lua" then
            local n = 0
            for line in io.lines(file) do
                n = n + 1
                local hit = line:match("state%.opts%.[%w_]+%s*=[^=]") or line:match("state%.opts%[[^%]]+%]%s*=[^=]")
                t.ok(not hit, file .. ":" .. n .. " writes state.opts, use state.set")
            end
        end
    end
    pipe:close()
end)
