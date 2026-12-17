local t        = ...
local encoders = require 'src.encoders'
local options  = require 'src.options'

t.test("lookup", function()
    t.eq(encoders.find("NV_H265").name, "nv_h265")
    t.eq(encoders.find("bogus"), nil)
    t.eq(encoders.get("bogus").name, "av1")
    t.eq(#encoders.names(), 13)
end)

t.test("aom_av1 renders with libaom at the given CRF and cpu-used", function()
    local args = table.concat((encoders.args(encoders.get("aom_av1"), 30, "4")), " ")
    t.ok(args:find("-c:v libaom-av1 -cpu-used 4 -crf 30 -b:v 0", 1, true), args)
    t.ok(args:find("-pix_fmt yuv420p10le", 1, true), args)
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
