local t    = ...
local stub = t.stub
local json = require 'tests.json'

local input = stub.tmp .. "/engine.mkv"
local f     = assert(io.open(input, "w"))
f:write("x")
f:close()

local probed = json.encode({
    format  = { format_name = "matroska,webm", start_time = "1.500000", duration = "120.000000" },
    streams = {
        { index = 0, codec_type = "video", codec_name = "h264", width = 1920, height = 1080, avg_frame_rate = "60/1", r_frame_rate = "60/1", time_base = "1/1000" },
        { index = 1, codec_type = "audio", codec_name = "aac", sample_rate = "48000", channels = 2, time_base = "1/1000", tags = { title = "Game" } },
        { index = 2, codec_type = "audio", codec_name = "opus", sample_rate = "48000", channels = 1, time_base = "1/1000", tags = { title = "Mic" } }
    }
})

local function packets()
    local lines = {}
    for k = 0, 120, 4 do lines[#lines + 1] = string.format("%.6f,K__", k + 1.5) end
    return table.concat(lines, "\n") .. "\n"
end

local function ffprobe(args)
    if args[1] ~= "ffprobe" then return nil end
    local all = table.concat(args, " ")
    if all:find("creation_time", 1, true) then return { status = 0, stdout = "2024-05-01T12:00:00.000000Z\n" } end
    if all:find("packet=pts_time,flags", 1, true) then return { status = 0, stdout = packets() } end
    if all:find("packet=", 1, true) then return nil end
    return { status = 0, stdout = probed }
end

local function no_player()
    local mp = { msg = stub.mp.msg }
    for _, name in ipairs({ "get_script_directory", "get_time", "command_native", "command_native_async" }) do mp[name] = stub.mp[name] end
    for _, name in ipairs({ "get_property", "get_property_number", "get_property_native" }) do mp[name] = function(_, def) return def end end
    return setmetatable(mp, { __index = function(_, name) error("mp." .. name .. " needs a player", 2) end })
end

local function without_player(fn)
    local kept, process = {}, stub.subprocess
    for name, mod in pairs(package.loaded) do
        if name == "mp" or name:match("^src%.") then kept[name] = mod end
    end
    for name in pairs(kept) do package.loaded[name] = nil end
    package.loaded["mp"] = no_player()
    stub.subprocess      = ffprobe
    local ok, err        = xpcall(fn, debug.traceback)
    for name in pairs(package.loaded) do
        if name:match("^src%.") then package.loaded[name] = nil end
    end
    for name, mod in pairs(kept) do package.loaded[name] = mod end
    stub.subprocess = process
    if not ok then error(err, 0) end
end

local function with_player(fn)
    local props, process = stub.props, stub.subprocess
    stub.props           = { path = input, ["container-fps"] = 60, ["demuxer-start-time"] = 1.5, duration = 120 }
    stub.subprocess      = ffprobe
    local ok, err        = xpcall(fn, debug.traceback)
    stub.props           = props
    stub.subprocess      = process
    if not ok then error(err, 0) end
end

local function entry_of(opts, file)
    local state      = require 'src.state'
    local effects    = require 'src.effects'
    local resolution = require 'src.resolution'
    local snap       = state.snapshot()
    local instances  = state.effects
    state.restore({})
    for key, val in pairs(opts) do state.set(key, val) end
    state.effects = opts.effects_enabled and { { name = effects.preset("fade").id, params = {} } } or {}

    local from = { input_file = input, output_file = stub.tmp .. "/engine-out.mkv", mark_in = 11, mark_out = 41, input_duration = 120, trash_path = "gio trash", resolution = resolution.snapshot() }
    for key, val in pairs(file or {}) do from[key] = val end
    local job, err = require('src.build').checked_job(require('src.build').settings(from, input, 60))
    state.restore(snap)
    state.effects = instances
    if not job then return err end
    local entry = require('src.daemon_entry').of(job)
    t.ok(entry.temp:find(".tachytome_tmp_", 1, true), "a temp file next to the output")
    entry.temp = nil
    return entry
end

local renders = {
    { name = "defaults",       opts = {} },
    { name = "fast",           opts = { accurate_cut = false } },
    { name = "lossless",       opts = { lossless_cut = true } },
    { name = "fps",            opts = { fps = "30", keyframe_interval = "2s" } },
    { name = "source fps",     opts = { fps = "60" } },
    { name = "tracks",         opts = { tracks = "mix 1,2 \"Both\" at 1", audio_encoder = "opus", audio_bitrate = "160k" } },
    { name = "resolution",     opts = { resolution_enabled = true, resolution = "720p" } },
    { name = "effects",        opts = { effects_enabled = true } },
    { name = "another format", opts = { video_encoder = "h264", quality = 20, preset = "slower" }, file = { output_file = stub.tmp .. "/engine-out.mp4" } },
    { name = "bad tracks",     opts = { tracks = "bogus" } },
    { name = "bad marks",      opts = {}, file = { mark_in = 41, mark_out = 11 } }
}

for _, r in ipairs(renders) do
    t.test("a render is the same without a player: " .. r.name, function()
        local want, got = nil, nil
        with_player(function() want = entry_of(r.opts, r.file) end)
        without_player(function() got = entry_of(r.opts, r.file) end)
        t.eq(type(want), r.name:match("^bad") and "string" or "table")
        t.eq(got, want)
    end)
end

t.test("building a render loads nothing of the UI or the daemon's client", function()
    without_player(function()
        require 'src.build'
        require 'src.daemon_entry'
        local found = {}
        for name in pairs(package.loaded) do
            local mod = name:match("^src%.(.+)$")
            if mod and (mod:match("^ui") or mod:match("^menu") or mod:match("^updat")) then found[#found + 1] = mod end
        end
        for _, name in ipairs({ "notify", "theme", "view", "options", "actions", "render", "queue", "daemon", "daemon_jobs", "deps" }) do
            if package.loaded["src." .. name] then found[#found + 1] = name end
        end
        t.eq(found, {})
    end)
end)
