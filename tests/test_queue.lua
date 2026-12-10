local t     = ...
local queue = require 'src.queue'

local function job(name, input, output)
    return { settings = { final_name = name, input_file = input, output_file = output }, runtime = {} }
end

local function names()
    local out = {}
    for i, q_job in ipairs(queue.jobs) do out[i] = q_job.settings.final_name end
    return out
end

t.test("move swaps neighbors and stops at the ends", function()
    queue.jobs = { job("a"), job("b"), job("c") }
    t.eq(queue.move(1, 1), true)
    t.eq(names(), { "b", "a", "c" })
    t.eq(queue.move(1, -1), false)
    t.eq(queue.move(3, 1), false)
    t.eq(names(), { "b", "a", "c" })
    queue.jobs = {}
end)

t.test("move keeps a source from being overwritten before it's cut", function()
    queue.jobs = { job("a", "/v/movie.mp4", "/v/clip.mp4"), job("b", "/v/movie.mp4", "/v/movie.mp4") }
    local ok, source = queue.move(1, 1)
    t.eq(ok, false)
    t.eq(source, "/v/movie.mp4")
    ok, source = queue.move(2, -1)
    t.eq(ok, false)
    t.eq(source, "/v/movie.mp4")
    t.eq(names(), { "a", "b" })
    queue.jobs = {}
end)

t.test("destructive spots changes that need a new render", function()
    local old = { input_file = "/v/a.mp4", output_file = "/v/a.mkv", quality = 30, trash_source = true, effects = { { name = "fade", params = { d = 1 } } } }
    local function with(key, val)
        local out = {}
        for k, v in pairs(old) do out[k] = v end
        out[key] = val
        return out
    end
    t.eq(queue.destructive(old, with("quality", 30)), false)
    t.eq(queue.destructive(old, with("effects", { { name = "fade", params = { d = 1 } } })), false)
    t.eq(queue.destructive(old, with("output_file", "/out/b.mkv")), false)
    t.eq(queue.destructive(old, with("trash_source", false)), false)
    t.eq(queue.destructive(old, with("output_file", "/v/a.mp4")), true)
    t.eq(queue.destructive(old, with("quality", 25)), true)
    t.eq(queue.destructive(old, with("effects", { { name = "fade", params = { d = 2 } } })), true)
    t.eq(queue.destructive(old, with("mark_in", 3)), true)
end)

t.test("an edited render holds the queue and restarts only on destructive changes", function()
    local render = require 'src.render'
    local a       = job("a", "/v/a.mp4", "/v/a.mkv")
    queue.jobs    = { a }
    queue.editing = a
    render.process_queue()
    t.eq(queue.active, nil)
    queue.editing = nil
    queue.jobs    = {}

    local held             = 0
    local light            = job("a2", "/v/a.mp4", "/out/a2.mkv")
    a.settings.quality     = 30
    light.settings.quality = 30
    a.runtime.held         = function() held = held + 1 end
    queue.active           = a
    queue.editing          = a
    render.edit_done(a, light)
    t.eq(held, 1)
    t.eq(queue.editing, nil)
    t.eq(a.settings.output_file, "/out/a2.mkv")
    t.eq(a.runtime.replacement, nil)

    local heavy = job("a3", "/v/a.mp4", "/out/a2.mkv")
    heavy.settings.quality = 20
    render.edit_done(a, heavy)
    t.eq(held, 2)
    t.eq(a.runtime.replacement, heavy)
    queue.active = nil
end)

t.test("read_later finds sources cut after a render", function()
    local a, b = job("a", "/v/x.mp4", "/v/a.mkv"), job("b", "/v/y.mp4", "/v/b.mkv")
    queue.jobs = { a, b }
    t.eq(queue.read_later(a, "/v/y.mp4"), true)
    t.eq(queue.read_later(b, "/v/x.mp4"), false)
    queue.jobs = {}
end)
