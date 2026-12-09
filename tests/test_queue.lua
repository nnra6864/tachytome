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
