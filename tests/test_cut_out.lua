local t           = ...
local base64      = require 'src.base64'
local cut_out     = require 'src.cut_out'
local daemon_jobs = require 'src.daemon_jobs'

t.test("cut-outs are sorted, merged and kept between the marks", function()
    local cuts, from, to = cut_out.normalize({ { from = 8, to = 9 }, { from = 2, to = 3 }, { from = 3, to = 4 }, { from = 5, to = 6, off = true }, { from = 20, to = 30 } }, 1, 10)
    t.eq(cuts, { { from = 2, to = 4 }, { from = 8, to = 9 } })
    t.eq({ from, to }, { 1, 10 })
    cuts, from, to = cut_out.normalize({ { from = 0, to = 2 }, { from = 9, to = 12 } }, 1, 10)
    t.eq(cuts, {})
    t.eq({ from, to }, { 2, 9 })
end)

t.test("copied audio never drifts more than half a packet", function()
    local packets = {}
    for i = 0, 5000 do packets[i + 1] = { pts = i * 0.02, duration = 0.02 } end
    local prev  = nil
    local total = 0
    for i = 1, 30 do
        local from = i * 3 + 0.0073 * i
        local to   = from + 0.511 + 0.0031 * i
        total      = total + to - from
        prev       = cut_out.audio_range(packets, { from = from, to = to, shift = total }, prev)
        t.ok(math.abs(prev.shift - total) <= 0.0101, string.format("cut-out %d off by %.4f", i, prev.shift - total))
    end
end)

t.test("a lossless cut-out needs a keyframe past its start", function()
    local packets = {}
    for i = 0, 100 do packets[i + 1] = { pts = i * 0.04 } end
    t.eq(cut_out.video_range(packets, { from = 1, to = 2 }, 1), nil)
    t.eq(cut_out.video_range(packets, { from = 1, to = 2 }, false), nil)
    t.eq(cut_out.video_range(packets, { from = 1, to = 2 }, 1.6).to, 1.6)
end)

t.test("a daemon job keeps the chapter list next to its input", function()
    local job = daemon_jobs.daemon_job({
        settings = { input_file = "/v/a.mkv", output_file = "/v/b.mkv", cut_outs = { { from = 1, to = 2 } } },
        runtime  = { args = { "ffmpeg", "-i", "/v/a.mkv", "-i", "data:text/plain;base64,AA==", "/v/b.mkv" }, output_arg_index = 6, temp_file = "/v/t.mkv", duration = 7 }
    })
    t.eq(job.args, { "ffmpeg", "-i", "{input}", "-i", "data:text/plain;base64,AA==", "{output}" })
    t.eq(daemon_jobs.runtime_of(job).duration, 7)
end)

t.test("no chapter title looks like a path to the daemon", function()
    for _, title in ipairs({ "👍🏿", "👍🏿👍🏿👍🏿", "a👍🏿", "ab👍🏿", "Први/Део", "\239\191\191\239\191\191\239\191\191" }) do
        local data = cut_out.chapters({ { from = 0, to = 10, tags = { title = title } } }, {}, 0, 10):match("base64,(.*)$")
        t.ok(not data:find("[+/]/"), title)
    end
end)

t.test("chapters end with the video and ones after it are gone", function()
    local list = { { from = 0, to = 20, tags = { title = "A" } }, { from = 20, to = 60, tags = { title = "B" } }, { from = 60, to = 90, tags = { title = "C" } } }
    local text = base64.decode(cut_out.chapters(list, { { from = 30, to = 40, shift = 10 } }, 10, 50):match("base64,(.*)$"))
    t.eq(text, ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000000\nSTART=0\nEND=10000000\ntitle=A\n[CHAPTER]\nTIMEBASE=1/1000000\nSTART=10000000\nEND=30000000\ntitle=B\n")
end)
