local t          = ...
local utils      = require 'mp.utils'
local platform   = require 'src.platform'
local file_lines = require 'src.file_lines'
local drafts     = require 'src.drafts'

local dir = platform.get_state_dir()

local function own()
    for _, name in ipairs(utils.readdir(dir, "files") or {}) do
        if name:match("^draft%-4242%-") then return utils.join_path(dir, name) end
    end
    return nil
end

local function names(list)
    local out = {}
    for i, rec in ipairs(list) do out[i] = rec.name end
    return out
end

t.test("a draft is written while changed and removed when it isn't", function()
    local d = drafts.new("eff")
    d.update(false, "a", { lines = {} })
    t.eq(own(), nil)
    d.update(true, "a", { lines = { { text = "blur" } } })
    t.eq(#drafts.scan(), 0)
    local path = own()
    t.eq(file_lines.read_json(path).data.lines[1].text, "blur")
    d.update(false, "a", {})
    t.eq(own(), nil)
end)

t.test("scan offers drafts of closed instances, not live ones", function()
    local d = drafts.new("menu")
    d.update(true, "live.menu", { lines = {} })
    file_lines.write_json(utils.join_path(dir, "draft-99999999-1.json"), { owner_pid = 99999999, kind = "res", name = "old", data = { chain = "720p" } })
    file_lines.write_text(utils.join_path(dir, "draft-99999999-2.json"), "not json")
    local list = drafts.scan()
    t.eq(names(list), { "old" })
    t.eq(list[1].data.chain, "720p")
    t.eq(utils.file_info(utils.join_path(dir, "draft-99999999-2.json")), nil)
    t.eq(file_lines.read_text(utils.join_path(dir, "draft-99999999-2.json.bad")), "not json")
    os.remove(utils.join_path(dir, "draft-99999999-2.json.bad"))
    drafts.remove(list[1])
    d.drop()
    t.eq(#drafts.scan(), 0)
end)

t.test("a draft that can't be opened is left alone", function()
    local path = utils.join_path(dir, "draft-99999999-3.json")
    file_lines.write_text(path, "{}")
    os.execute("chmod 000 '" .. path .. "'")
    local list = drafts.scan()
    os.execute("chmod 600 '" .. path .. "'")
    local kept = utils.file_info(path) ~= nil
    os.remove(path)
    os.remove(path .. ".bad")
    t.eq(#list, 0)
    t.eq(kept, true)
end)
