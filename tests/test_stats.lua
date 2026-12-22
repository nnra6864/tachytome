local t          = ...
local stats      = require 'src.stats'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'

local path = platform.get_state_dir() .. "/stats.json"
local src  = t.stub.tmp .. "/a.mkv"

t.test("file and URL renders keep their own totals", function()
    os.remove(path)
    file_lines.write_text(src, "x")
    stats.record_render({ input_file = src, input_size = 100, input_duration = 10, output_size = 40, output_duration = 4, render_time = 2 })
    stats.record_render({ input_file = "https://host/b.mp4", input_size = 50, input_duration = 8, output_size = 20, output_duration = 3, render_time = 1 })
    local data = file_lines.read_json(path)
    t.eq(data.renders.files.input_size, 100)
    t.eq(data.renders.urls.input_size, 50)
    t.eq(data.renders.urls.render_time, 1)
    t.ok(data.kept[src] ~= nil)
    t.eq(data.kept["https://host/b.mp4"], nil)
    local all = stats.totals("all")
    t.eq(all.input_size, 150)
    t.eq(all.output_duration, 7)
    local trashed = stats.totals("trashed")
    t.eq(trashed.input_size, 0)
    t.eq(trashed.render_time, 3)
    stats.record_trash(src, "after_render")
    t.eq(stats.totals("trashed").input_size, 100)
end)

t.test("flat render totals read as files", function()
    file_lines.write_json(path, { version = 2, renders = { input_size = 7, render_time = 1 }, trashed = {}, kept = {} })
    local all = stats.totals("all")
    t.eq(all.input_size, 7)
    stats.record_render({ input_file = "https://host/c.mp4", input_size = 3 })
    local data = file_lines.read_json(path)
    t.eq(data.renders.files.input_size, 7)
    t.eq(data.renders.urls.input_size, 3)
    os.remove(path)
end)

t.test("totals saved as local and remote read as files and urls", function()
    file_lines.write_json(path, { version = 2, renders = { ["local"] = { input_size = 7 }, remote = { input_size = 3 } }, trashed = {}, kept = {} })
    t.eq(stats.totals("all").input_size, 10)
    stats.record_render({ input_file = "https://host/c.mp4", input_size = 1 })
    local data = file_lines.read_json(path)
    t.eq(data.renders.files.input_size, 7)
    t.eq(data.renders.urls.input_size, 4)
    t.eq(data.renders["local"], nil)
    t.eq(data.renders.remote, nil)
    os.remove(path)
end)
