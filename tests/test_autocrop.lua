local t        = ...
local stub     = t.stub
local state    = require 'src.state'
local autocrop = require 'src.autocrop'

local launched = 0
local timers   = {}

t.test("at most 3 decoders, settles, forgets other files", function()
    local add_timeout = package.loaded["mp"].add_timeout
    package.loaded["mp"].add_timeout = function(_, fn)
        timers[#timers + 1] = fn
        return { kill = function() for i, f in ipairs(timers) do if f == fn then table.remove(timers, i) end end end }
    end
    stub.subprocess = function(args)
        if args[1] ~= "ffmpeg" or args[3] ~= "-nostdin" then return nil end
        launched = launched + 1
        return { status = 0, stderr = "x1:0 x2:1919 y1:140 y2:939\n" }
    end
    stub.defer = true
    stub.props["video-params"] = { w = 1920, h = 1080 }
    stub.props.path            = "/videos/a.mkv"
    stub.props.duration        = 100
    state.mark_in              = 0
    state.mark_out             = 50

    t.eq(select(2, autocrop.request()), true)
    state.mark_out = 60
    autocrop.request()
    autocrop.request()
    t.eq(#timers, 1)
    t.eq(#stub.pending, 0)
    table.remove(timers, 1)()
    t.eq(#stub.pending, 3)
    while #stub.pending > 0 do table.remove(stub.pending, 1)() end
    t.eq(launched, 8)
    local box = autocrop.peek()
    t.ok(box and box.y1 > 0.12 and box.y1 < 0.13, "box from the last marks")
    state.mark_out = 50
    t.eq(autocrop.peek(), nil)

    local got = nil
    autocrop.request(function(b) got = b end)
    t.eq(#stub.pending, 3)
    stub.props.path = "/videos/b.mkv"
    autocrop.peek()
    stub.flush()
    t.ok(got, "a render waiting on it still gets its box")
    stub.props.path = "/videos/a.mkv"
    state.mark_out  = 60
    t.eq(autocrop.peek(), nil)

    stub.defer                        = false
    stub.subprocess                   = nil
    package.loaded["mp"].add_timeout = add_timeout
end)
