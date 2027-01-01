local t          = ...
local stub       = t.stub
local utils      = require 'mp.utils'
local state      = require 'src.state'
local lang       = require 'src.lang'
local join       = require 'src.join'
local join_match = require 'src.join_match'
local ui_join    = require 'src.ui_join'

local dir = "/j/"

local function clip(name, starts, duration, format)
    return { file = dir .. name, starts = starts, ends = starts + duration, mtime = starts + duration, size = 1, duration = duration, format = format or "a", video = 0, streams = {} }
end

local function setup(opts, fn)
    local clips, known = {}, {}
    for _, c in ipairs(opts.clips) do clips[c.file] = c end
    for _, m in ipairs(opts.meets or {}) do known[m.first.file .. m.second.file], known[m.second.file .. m.first.file] = m, m end

    local real  = { info = join_match.info, same = join_match.same_format, peek = join_match.peek, overlap = join_match.overlap, nearby = join_match.nearby, start = join.start, open = join.open, of = join.of, file_info = utils.file_info }
    local seen  = {}
    local calls = { started = {}, opened = {}, closed = 0 }

    join_match.info        = function(file) return not (opts.broken and file == dir .. opts.broken) and clips[file] or nil end
    join_match.same_format = function(a, b) return a.format == b.format end
    join_match.peek        = function(a, b) return known[a.file .. b.file], seen[a.file .. b.file] == true end
    join_match.overlap     = function(a, b)
        seen[a.file .. b.file], seen[b.file .. a.file] = true, true
        return known[a.file .. b.file]
    end
    join_match.nearby = function() return opts.near or opts.clips end
    join.start        = function(kept, links, done)
        calls.started[#calls.started + 1] = { kept = kept, links = links, done = done }
        return function() calls.aborted = true end
    end
    join.open = function(path) calls.opened[#calls.opened + 1] = path end
    join.of   = function(path) return opts.joined and path == "/state/joined.mkv" and opts.joined or nil end
    utils.file_info = function(path)
        if path == "/state/joined.mkv" then return { is_file = true, mtime = 1, size = 1 } end
        return clips[path] and { is_file = true, mtime = clips[path].mtime, size = 1 } or nil
    end

    local playlist = {}
    for i, c in ipairs(opts.playlist or opts.clips) do playlist[i] = { filename = c.file or c } end
    stub.props = { playlist = playlist }
    stub.logs  = {}
    ui_join.show(opts.path or opts.clips[1].file, function() calls.closed = calls.closed + 1 end)
    local ok, err = pcall(fn, calls)
    while state.ui_owner do stub.press("ESC") end

    join_match.info, join_match.same_format, join_match.peek = real.info, real.same, real.peek
    join_match.overlap, join_match.nearby                    = real.overlap, real.nearby
    join.start, join.open, join.of, utils.file_info          = real.start, real.open, real.of, real.file_info
    stub.props                                               = {}
    if not ok then error(err, 0) end
end

local function rows()
    local out     = {}
    local on_text = state.opts.on_text:gsub("%p", "%%%0")
    for line in stub.text():gmatch("[^\n]+") do
        local text = line:match("%d %-> (.*)$")
        if text then out[#out + 1] = (text:gsub("%s+", " "):gsub(on_text, "ON")) end
    end
    return out
end

local function said(key, vars)
    local want = lang.t(key, vars)
    for _, entry in ipairs(stub.logs) do
        if entry.text:find(want, 1, true) then return true end
    end
    return false
end

local a, b, c = clip("a.mkv", 0, 120), clip("b.mkv", 24, 120), clip("c.mkv", 158, 60)
local d       = clip("d.mkv", 9000, 60, "other")
local ab      = { first = a, second = b, shift = 24, tracks = {} }

t.test("the join list opens with only the current clip picked, by time", function()
    setup({ clips = { a, b, c }, playlist = { c, "https://x.y/z.mkv", b, a, b }, path = b.file }, function()
        t.eq(state.ui_owner, "join")
        t.eq(rows(), { "a.mkv", "b.mkv ON", "c.mkv" })
        t.ok(stub.text():find("> 2 -> b.mkv", 1, true), "cursor on the current one")
        stub.press("ENTER")
        t.ok(said("join_need_more"), "says it needs more")
    end)
end)

t.test("a picks what overlaps, the rest is up to you", function()
    setup({ clips = { a, b, c, d }, meets = { ab } }, function()
        stub.press("a")
        t.eq(rows(), { "a.mkv ON", "b.mkv ON 1:36 overlap", "c.mkv", "d.mkv" })
        stub.press("3")
        t.eq(rows()[3], "c.mkv ON 0:14 apart")
        stub.press("2")
        t.eq(rows(), { "a.mkv ON", "b.mkv", "c.mkv ON 0:38 apart", "d.mkv" })
        stub.press("4")
        t.ok(said("join_format", { name = "d.mkv" }), "another format is refused")
        t.eq(rows()[4], "d.mkv")
    end)
end)

t.test("nothing that overlaps is said", function()
    setup({ clips = { a, c } }, function()
        stub.press("a")
        t.ok(said("join_nothing"), "said")
        t.eq(rows(), { "a.mkv ON", "c.mkv" })
    end)
end)

t.test("moving a clip changes what it connects to", function()
    setup({ clips = { a, b }, meets = { ab } }, function()
        stub.press("2")
        stub.press("K")
        t.eq(rows(), { "b.mkv ON", "a.mkv ON starts before the one above" })
        stub.press("J")
        t.eq(rows(), { "a.mkv ON", "b.mkv ON 1:36 overlap" })
    end)
end)

t.test("Enter joins what's picked and opens it", function()
    setup({ clips = { a, b, c }, meets = { ab } }, function(calls)
        stub.press("a")
        stub.press("3")
        stub.press("ENTER")
        t.eq(#calls.started, 1)
        t.eq(#calls.started[1].kept, 3)
        t.eq(calls.started[1].links[1], ab)
        t.eq(calls.started[1].links[2], nil)
        t.ok(stub.text():find("Joining 3 clips", 1, true), stub.text())
        stub.press("2")
        t.eq(rows()[2], "b.mkv ON 1:36 overlap", "locked while joining")
        calls.started[1].done("/state/out.mkv", { 24, 144 })
        t.eq(calls.opened, { "/state/out.mkv" })
        t.eq(calls.closed, 1)
        t.eq(state.ui_owner, nil)
    end)
end)

t.test("Esc stops a join and keeps the list, a failed one too", function()
    setup({ clips = { a, b }, meets = { ab } }, function(calls)
        stub.press("2")
        stub.press("ENTER")
        stub.press("ESC")
        t.ok(calls.aborted, "stopped")
        t.eq(state.ui_owner, "join")
        t.eq(rows(), { "a.mkv ON", "b.mkv ON 1:36 overlap" })
        stub.press("ENTER")
        calls.started[2].done(nil, "no luck")
        t.eq(state.ui_owner, "join")
        t.eq(stub.logs[#stub.logs].text, "no luck")
        t.eq(calls.opened, {})
    end)
end)

t.test("a clip inside another one says so, alone there's nothing to join", function()
    local inner = clip("i.mkv", 30, 20)
    setup({ clips = { a, inner }, meets = { { first = a, second = inner, shift = 30, inside = "second", tracks = {} } } }, function(calls)
        stub.press("1")
        t.eq(rows()[1], "i.mkv ON inside another one, left out")
        stub.press("ENTER")
        t.ok(said("join_all_inside", { name = "a.mkv" }), "said")
        t.eq(calls.started, {})
    end)
end)

t.test("a file that can't be read isn't picked", function()
    setup({ clips = { a, b }, broken = "b.mkv" }, function()
        stub.press("2")
        t.ok(said("join_unreadable", { name = "b.mkv" }), "said")
        t.eq(rows(), { "a.mkv ON", "b.mkv" })
    end)
end)

t.test("the list of a joined video has its clips, in their order", function()
    setup({ clips = { a, b, c }, playlist = { c, "/state/joined.mkv" }, path = "/state/joined.mkv", joined = { clips = { b.file, a.file } } }, function()
        t.eq(rows(), { "b.mkv ON", "a.mkv ON no overlap", "c.mkv" })
    end)
end)

t.test("the menu's J needs a local file", function()
    local actions = require 'src.actions'
    local closed  = 0
    stub.logs     = {}
    stub.props    = { path = "https://x.y/z.mkv" }
    actions.join_clips(function() closed = closed + 1 end)
    t.ok(said("join_url"), "a URL")
    stub.props = {}
    actions.join_clips(function() closed = closed + 1 end)
    t.ok(said("no_video"), "nothing playing")
    t.eq(closed, 2)
end)
