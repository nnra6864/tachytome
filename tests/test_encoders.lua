local t        = ...
local encoders = require 'src.encoders'
local options  = require 'src.options'

t.test("lookup", function()
    t.eq(encoders.find("NV_H265").name, "nv_h265")
    t.eq(encoders.find("bogus"), nil)
    t.eq(encoders.get("bogus").name, "av1")
    t.eq(#encoders.names(), 12)
end)

t.test("quality clamp", function()
    t.eq(encoders.clamp(encoders.get("av1"), 99), 63)
    t.eq(encoders.clamp(encoders.get("intel_h264"), 0), 1)
    t.eq(encoders.clamp(encoders.get("h264"), "x"), 30)
end)

t.test("every encoder validates its own defaults", function()
    for _, e in ipairs(encoders.list) do
        t.ok(options.valid("quality", e.quality, e.name), e.name)
        t.ok(options.valid("preset", e.preset, e.name), e.name)
        t.ok(options.valid("video_encoder", e.name), e.name)
        t.ok(options.quality_label(e), e.name)
    end
end)
