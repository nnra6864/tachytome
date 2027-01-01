local t          = ...
local stub       = t.stub
local render     = require 'src.render'
local encoders   = require 'src.encoders'
local losses     = require 'src.losses'
local queue      = require 'src.queue'
local stats      = require 'src.stats'
local file_lines = require 'src.file_lines'
local build      = require 'src.build'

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
    t.eq(losses.lines(report), { "Unsupported in mp4:", "Subtitles (ass)", "", "Supported in:", "mkv", "", "Not kept by av1:", "HDR10+" })
    t.eq(losses.any(report), true)
end)

t.test("an encoder loss alone gets its own dialog", function()
    local report = { losses = {}, supported = {}, container = "mkv", dropped = { { key = "loss_hdr10plus", details = {} } }, encoder = "nv_av1" }
    t.eq(losses.lines(report), { "Not kept by nv_av1:", "HDR10+" })
    t.eq(losses.any({ losses = {}, supported = {} }), false, "older reports without dropped")
end)

local av1_report = { losses = { { key = "loss_subs", details = {} } }, supported = {}, container = "mp4", dropped = { { key = "loss_hdr10plus", details = {} } }, encoder = "av1" }
local aom_report = { losses = { { key = "loss_subs", details = {} } }, supported = {}, container = "mp4", dropped = {}, encoder = "aom_av1" }

t.test("an HDR10+ loss is told apart from other encoder losses", function()
    t.eq(losses.drops_hdr10plus(av1_report), true)
    t.eq(losses.drops_hdr10plus(aom_report), false)
    t.eq(losses.drops_hdr10plus({ losses = {}, supported = {} }), false)
end)

t.test("libaom is offered when it loses nothing more", function()
    t.eq(render.hdr10plus_choices(av1_report, aom_report, false), { "switch", "once", "without", "cancel" })
    t.eq(render.hdr10plus_choices(av1_report, aom_report, true), { "once", "without", "cancel" }, "queued for later")
end)

t.test("libaom is not offered when it is missing or loses something else", function()
    t.eq(render.hdr10plus_choices(av1_report, nil, false), { "without", "cancel" }, "no libaom")
    local more = { losses = { { key = "loss_subs", details = {} }, { key = "loss_covers", details = {} } }, supported = {}, container = "mp4", dropped = {} }
    t.eq(render.hdr10plus_choices(av1_report, more, false), { "without", "cancel" }, "another container loss")
    local fewer = { losses = {}, supported = {}, container = "mp4", dropped = {} }
    t.eq(render.hdr10plus_choices(av1_report, fewer, false), { "without", "cancel" }, "different container losses")
    local still = { losses = av1_report.losses, supported = {}, container = "mp4", dropped = { { key = "loss_hdr10plus", details = {} } } }
    t.eq(render.hdr10plus_choices(av1_report, still, false), { "without", "cancel" }, "aom would drop something")
end)

t.test("the libaom values come from its defaults and flag names", function()
    t.eq(losses.encoder_line(encoders.get("aom_av1")), "aom_av1: CRF 32, cpu-used 5")
end)

t.test("the HDR10+ dialog lists the libaom values and picks per choice", function()
    local ui_choice  = require 'src.ui_choice'
    local queue      = require 'src.queue'
    local options    = require 'src.options'
    local shown, used
    local show, job_async, use = ui_choice.show, build.job_async, options.use_encoder
    ui_choice.show      = function(_, body, choices, esc, pick, lines) shown = { body = body, choices = choices, esc = esc, pick = pick, lines = lines } end
    build.job_async     = function(settings, done) done({ settings = settings, runtime = { losses = aom_report } }) end
    options.use_encoder = function(name) used = name end
    local job           = { settings = { final_name = "out.mp4", video_encoder = "av1", quality = 35, preset = "4" }, runtime = { losses = av1_report } }
    local queued, declined = nil, false
    render.confirm_hdr10plus(job, false, function(j) queued = j end, function() declined = true end)
    ui_choice.show, build.job_async = show, job_async

    t.eq(shown.body, "out.mp4")
    t.eq(shown.esc, 4)
    t.eq({ shown.choices[1].label, shown.choices[2].label, shown.choices[3].label, shown.choices[4].label },
        { "Switch to aom_av1", "Render once with aom_av1", "Render without HDR10+", "Cancel" })
    t.eq(shown.lines[#shown.lines], "aom_av1: CRF 32, cpu-used 5")
    t.eq(shown.lines[#shown.lines - 1], "")

    shown.pick(2)
    t.eq({ queued.settings.video_encoder, queued.settings.quality, queued.settings.preset }, { "aom_av1", 32, "5" })
    t.eq(job.settings.video_encoder, "av1", "the render's own settings are untouched")
    shown.pick(3)
    t.ok(queued == job)
    shown.pick(1)
    options.use_encoder = use
    t.eq({ used, declined }, { "aom_av1", true })
end)

t.test("a finished render moves to another drive in the background, edits made meanwhile still count", function()
    local dir          = stub.tmp .. "/drives"
    local save, record = queue.save, stats.record_render
    local was, rename  = stub.subprocess, os.rename
    local out, copies, during
    queue.save          = function() end
    stats.record_render = function() end
    os.execute("mkdir -p '" .. dir .. "/a' '" .. dir .. "/b'")
    os.rename = function(from, to)
        if from:match("^(.*)/") ~= to:match("^(.*)/") then return nil, "Invalid cross-device link", 18 end
        return rename(from, to)
    end

    local function run(name, meanwhile)
        copies, during = 0, nil
        local temp = dir .. "/a/" .. name .. ".temp"
        out        = { input_file = "/v/in.mp4", output_file = dir .. "/b/" .. name, final_name = name, trash_source = false }
        file_lines.write_text(temp, "new")
        file_lines.write_text(out.output_file, "old")
        stub.subprocess = function(args)
            if args[1] ~= "cp" then return { status = 0, stdout = "", stderr = "" } end
            copies = copies + 1
            during = during or file_lines.read_text(dir .. "/b/" .. name)
            file_lines.write_text(args[#args], file_lines.read_text(args[#args - 1]))
            if copies == 1 and meanwhile then meanwhile() end
            return { status = 0, stdout = "", stderr = "" }
        end
        queue.jobs = { { settings = out, runtime = { args = { "ffmpeg", "-i", "x", "out" }, output_arg_index = 4, temp_file = temp, duration = 1 } } }
        render.process_queue()
    end

    local ok, err = pcall(function()
        run("one.mkv")
        t.eq({ copies, during, file_lines.read_text(out.output_file) }, { 1, "old", "new" })
        t.eq(queue.is_rendering, false)

        run("two.mkv", function() queue.set_output(queue.active, dir .. "/b/moved.mkv") end)
        t.eq(file_lines.read_text(dir .. "/b/moved.mkv"), "new")
        t.eq(file_lines.read_text(dir .. "/b/two.mkv"), nil)

        run("three.mkv", function()
            queue.queue_paused               = true
            queue.active.runtime.replacement = { settings = { final_name = "again.mkv", input_file = "/v/in.mp4", output_file = "/v/again.mkv" }, runtime = {} }
        end)
        t.eq(#queue.jobs, 1)
        t.eq(queue.jobs[1].settings.final_name, "again.mkv")
    end)
    stub.subprocess       = was
    os.rename             = rename
    queue.save            = save
    stats.record_render   = record
    queue.jobs            = {}
    queue.queue_paused    = false
    queue.is_rendering    = false
    queue.active          = nil
    queue.current_job_num = 0
    assert(ok, err)
end)
