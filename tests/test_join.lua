local t     = ...
local stub  = t.stub
local utils = require 'mp.utils'
local lang  = require 'src.lang'

local has_drop = "noise AVOptions:\n  -amount            <string>     ...VA...B..\n  -drop              <string>     ...VA...B..\n"
local old_help = "noise AVOptions:\n  -amount            <int>        ...VA...B..\n  -dropamount        <int>        ...VA...B..\n"

local function fresh()
    local loaded               = package.loaded["src.join"]
    package.loaded["src.join"] = nil
    local join                 = require 'src.join'
    package.loaded["src.join"] = loaded
    return join
end

local join = fresh()

local function clip(name, duration)
    return {
        file     = "/v/" .. name,
        duration = duration,
        video    = 0,
        streams  = {
            { index = 0, codec_type = "video", disposition = { default = 1, forced = 0 } },
            { index = 1, codec_type = "audio", disposition = { default = 0 } },
            { index = 2, codec_type = "audio" }
        }
    }
end

local function link(a, b, shift, counts, shifts)
    local tracks = {}
    for i, count in ipairs(counts) do tracks[i - 1] = { count = count, shift = shifts and shifts[i] or shift } end
    return { first = a, second = b, shift = shift, tracks = tracks }
end

local function after(args, flag)
    for i, v in ipairs(args) do
        if v == flag then return args[i + 1] end
    end
end

local a, b, c = clip("a.mkv", 10), clip("b.mkv", 20), clip("c.mkv", 30)
local counts  = { { [0] = 100, [1] = 500, [2] = 500 }, { [0] = 200, [1] = 1000, [2] = 1000 }, { [0] = 300, [1] = 1500, [2] = 1500 } }

t.test("seams are where the next clip starts", function()
    t.eq(join.seams({ a, b, c }, { link(a, b, 6, { 40, 200, 200 }) }), { 6, 26 })
    t.eq(join.seams({ a, b }, { link(b, a, 6, { 40, 200, 200 }) }), { 10 }, "a match the other way around isn't used")
    t.eq(join.seams({ a }, {}), {})
end)

t.test("only clips that overlap the next one get a duration in the list", function()
    local odd = clip("it's.mkv", 20)
    t.eq(join.list({ a, odd, c }, { link(a, odd, 6, { 40, 200, 200 }) }), "ffconcat version 1.0\nfile '/v/a.mkv'\nduration 6.000000\nfile '/v/it'\\''s.mkv'\nfile '/v/c.mkv'\n")
end)

t.test("repeated packets are dropped by number over all clips", function()
    local links = { link(a, b, 6, { 40, 200, 199 }), link(b, c, 12, { 80, 400, 400 }) }
    local args  = join.args({ a, b, c }, links, counts, "list", "chapters", "out.mkv")
    t.eq(after(args, "-bsf:0"), "noise=amount=0:drop=between(n\\,60\\,99)+between(n\\,220\\,299)")
    t.eq(after(args, "-bsf:2"), "noise=amount=0:drop=between(n\\,301\\,499)+between(n\\,1100\\,1499)")
    t.eq(args[#args], "out.mkv")
end)

t.test("audio that's a packet off is moved, and so are the clips after it", function()
    local links = { link(a, b, 6, { 40, 201, 200 }, { 6, 5.98, 6 }), link(b, c, 12, { 80, 400, 400 }) }
    local args  = join.args({ a, b, c }, links, counts, "list", "chapters", "out.mkv")
    local moved = "between(N\\,299\\,898)*round(-0.020000/TB)+between(N\\,899\\,2398)*round(-0.020000/TB)"
    t.eq(after(args, "-bsf:1"), "noise=amount=0:drop=between(n\\,299\\,499)+between(n\\,1100\\,1499),setts=pts=PTS+" .. moved .. ":dts=DTS+" .. moved)
    t.ok(not after(args, "-bsf:2"):find("setts", 1, true), "only that track")
    local back = join.args({ a, b, c }, { link(a, b, 6, { 40, 201, 200 }, { 6, 5.98, 6 }), link(b, c, 12, { 80, 399, 400 }, { 12, 12.02, 12 }) }, counts, "list", "chapters", "out.mkv")
    t.ok(not after(back, "-bsf:1"):find("N\\,901", 1, true), "moves that cancel out are left alone")
end)

t.test("a clip with no overlap before it is in sync again", function()
    local links = { link(a, b, 6, { 40, 201, 200 }, { 6, 5.98, 6 }) }
    local args  = join.args({ a, b, c }, links, counts, "list", "chapters", "out.mkv")
    local moved = "between(N\\,299\\,1298)*round(-0.020000/TB)"
    t.eq(after(args, "-bsf:1"), "noise=amount=0:drop=between(n\\,299\\,499),setts=pts=PTS+" .. moved .. ":dts=DTS+" .. moved)
end)

t.test("tags and default tracks come from the first clip", function()
    local args = join.args({ a, b }, {}, nil, "list", "chapters", "out.mkv")
    t.eq(after(args, "-map_metadata"), "1")
    t.eq(after(args, "-map_chapters"), "2")
    t.eq(after(args, "-disposition:0"), "default")
    t.eq(after(args, "-disposition:1"), "0")
    t.eq(after(args, "-disposition:2"), "0")
    t.eq(after(args, "-bsf:0"), nil)
end)

t.test("every clip is a chapter named like it", function()
    local odd  = clip("one=1;#.mkv", 10)
    local text = join.chapters({ odd, b }, { 6 })
    t.eq(text, ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=6000\ntitle=one\\=1\\;\\#\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=6000\nEND=26000\ntitle=b\n")
end)

t.test("the error is the last line that isn't about the dropped packets", function()
    t.eq(join.error_text("av_write failed: No space left on device\n"), lang.t("join_no_space"))
    t.eq(join.error_text("it broke\nDTS 5 out of order\n    Last message repeated 3 times\n"), lang.t("join_failed", { error = "it broke" }))
    t.eq(join.error_text(""), lang.t("join_failed", { error = lang.t("render_no_error") }))
end)

local function with_ffmpeg(opts, fn)
    local runs      = {}
    stub.subprocess = function(args)
        if args[1] == "ffprobe" then return { status = opts.no_count and 1 or 0, stdout = "0,100\n1,500\n2,500\n", stderr = "" } end
        if args[1] ~= "ffmpeg" then return end
        if args[3] == "-h" then return { status = 0, stdout = opts.help or has_drop, stderr = "" } end
        runs[#runs + 1] = args
        local out = assert(io.open(args[#args], "w"))
        out:write("partial")
        out:close()
        return { status = opts.status or 0, stdout = "", stderr = opts.stderr or "" }
    end
    local ok, err   = pcall(fn, fresh(), runs)
    stub.subprocess = nil
    stub.defer      = false
    if not ok then error(err, 0) end
end

local function left(module)
    return #(utils.readdir(module.dir(), "files") or {})
end

t.test("a join leaves only the joined file, named like the first clip's format", function()
    with_ffmpeg({}, function(module, runs)
        local got = nil
        module.start({ a, b }, { link(a, b, 6, { 40, 200, 200 }) }, function(...) got = { ... } end)
        t.eq(#runs, 1)
        t.ok(got[1]:match("%.mkv$") and utils.file_info(got[1]), "written")
        t.eq(got[2], { 6 })
        t.eq(left(module), 1)
        t.eq(module.of(got[1]).clips, { a.file, b.file })
        t.eq(module.of(a.file), nil)
        local paths = require 'src.paths'
        t.eq(paths.source_dir(got[1]), "/v/", "renders go next to the first clip")
        t.eq(paths.resolve_absolute_path_for("", { output_dir = "", suffix = " Cut", container = "", space_replacement = "_" }, got[1]), "/v/a_Cut.mkv")
        os.remove(got[1])
    end)
end)

t.test("a full disk is told apart and leaves nothing behind", function()
    with_ffmpeg({ status = 1, stderr = "Error closing file: No space left on device\n" }, function(module)
        local got = nil
        module.start({ a, b }, {}, function(...) got = { ... } end)
        t.eq(got, { nil, lang.t("join_no_space") })
        t.eq(left(module), 0)
    end)
end)

t.test("an ffmpeg without drop only joins clips that don't overlap", function()
    with_ffmpeg({ help = old_help }, function(module, runs)
        local got = nil
        module.start({ a, b }, { link(a, b, 6, { 40, 200, 200 }) }, function(...) got = { ... } end)
        t.eq(got, { nil, lang.t("join_old_ffmpeg") })
        t.eq(#runs, 0)
        module.start({ a, b }, {}, function(...) got = { ... } end)
        t.eq(got[2], { 10 })
        os.remove(got[1])
    end)
end)

t.test("a clip that can't be read says which one", function()
    with_ffmpeg({ no_count = true }, function(module, runs)
        local got = nil
        module.start({ a, b }, { link(a, b, 6, { 40, 200, 200 }) }, function(...) got = { ... } end)
        t.eq(got, { nil, lang.t("join_failed", { error = "/v/a.mkv" }) })
        t.eq(#runs, 0)
    end)
end)

t.test("a cancelled join removes its files and never calls back", function()
    with_ffmpeg({}, function(module, runs)
        local called = false
        stub.defer   = true
        local cancel = module.start({ a, b }, {}, function() called = true end)
        cancel()
        stub.flush()
        t.eq(#runs, 1)
        module.start({ a, b }, { link(a, b, 6, { 40, 200, 200 }) }, function() called = true end)()
        stub.flush()
        t.eq(#runs, 1, "cancelled while counting, never written")
        t.eq(called, false)
        t.eq(left(module), 0)
    end)
end)
