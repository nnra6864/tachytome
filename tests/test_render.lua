local t      = ...
local render = require 'src.render'

local function block(frame, fps, time_us, speed)
    return table.concat({
        "frame=" .. frame,
        "fps=" .. fps,
        "bitrate= 248.8kbits/s",
        "out_time_us=" .. time_us,
        "speed=" .. speed,
        "progress=continue"
    }, "\n") .. "\n"
end

t.test("read_progress takes frames and fps for encodes", function()
    local content      = block(100, "25.00", 4000000, "1.00x") .. block(300, "30.00", 90000000, "2.00x")
    local percent, eta = render.read_progress(content, { total_frames = 1200, duration = 40 })
    t.eq(percent, 25)
    t.eq(eta, 30)
end)

t.test("read_progress takes out_time_us and speed without a frame count", function()
    local percent, eta = render.read_progress(block(0, "0.00", 10000000, "2.5x"), { duration = 40 })
    t.eq(percent, 25)
    t.eq(eta, 12)
end)

t.test("read_progress has no eta without a rate and caps at 99", function()
    local percent, eta = render.read_progress(block(1300, "0.00", 0, "N/A"), { total_frames = 1200, duration = 40 })
    t.eq(percent, 99)
    t.eq(eta, nil)
    t.eq(render.read_progress("progress=continue\n", { duration = 40 }), nil)
end)

t.test("progress_text shows the eta once there is one", function()
    t.eq(render.progress_text({}), nil)
    t.eq(render.progress_text({ percent = 42 }), "42%")
    t.eq(render.progress_text({ percent = 42, eta = 83 }), "42%, 00:01:23 left")
end)

t.test("the lossy changes dialog lists container losses, then what the encoder drops", function()
    local report = {
        losses    = { { key = "loss_subs", details = { "ass" } } },
        supported = { "mkv" },
        container = "mp4",
        dropped   = { { key = "loss_hdr10plus", details = {} } },
        encoder   = "av1"
    }
    t.eq(render.loss_lines(report), { "Unsupported in mp4:", "Subtitles (ass)", "", "Supported in:", "mkv", "", "Not kept by av1:", "HDR10+" })
    t.eq(render.has_losses(report), true)
end)

t.test("an encoder loss alone gets its own dialog", function()
    local report = { losses = {}, supported = {}, container = "mkv", dropped = { { key = "loss_hdr10plus", details = {} } }, encoder = "nv_av1" }
    t.eq(render.loss_lines(report), { "Not kept by nv_av1:", "HDR10+" })
    t.eq(render.has_losses({ losses = {}, supported = {} }), false, "older reports without dropped")
end)
