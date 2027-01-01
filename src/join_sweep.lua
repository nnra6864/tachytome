local mp    = require 'mp'
local paths = require 'src.paths'
local queue = require 'src.queue'
local join  = require 'src.join'

local M = {}

local function unlist(path)
    local pos = mp.get_property_number("playlist-pos", -1)
    for i = mp.get_property_number("playlist-count", 0) - 1, 0, -1 do
        if i ~= pos and paths.same_path(mp.get_property("playlist/" .. i .. "/filename"), path) then
            mp.commandv("playlist-remove", tostring(i))
        end
    end
end

function M.sweep(quitting)
    local playing = join.of(mp.get_property("path"))
    if playing then playing.opened = true end
    if queue.editing and not quitting then return end
    for _, entry in ipairs(join.all()) do
        if quitting or entry.opened and entry ~= playing then
            if not quitting then unlist(entry.path) end
            if queue.release_join(entry.path, quitting) then join.forget(entry.path) end
        end
    end
end

function M.listen()
    mp.register_event("start-file", function() M.sweep() end)
    mp.observe_property("idle-active", "bool", function(_, idle)
        if idle then M.sweep() end
    end)
    mp.register_event("shutdown", function() M.sweep(true) end)
end

return M
