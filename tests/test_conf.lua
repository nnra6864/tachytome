local t        = ...
local conf     = require 'src.conf'
local warnings = require 'src.warnings'
require 'src.options'

local dir = t.stub.config_home .. "/script-opts"

local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function warning_keys()
    local out = {}
    for _, w in ipairs(warnings.list()) do out[#out + 1] = w.key end
    return out
end

t.test("load order and values", function()
    write(dir .. "/tachytome/tachytome.conf", "configs=fast,user,!off\n")
    write(dir .. "/tachytome/fast.conf", "video_encoder=h264\nquality=30\ntrash_source=no\n")
    write(dir .. "/tachytome/user.conf", "quality=25 \nsuffix= Cut\nmenu x {\n}\n")
    write(dir .. "/tachytome/off.conf", "quality=10\n")
    local opts = {}
    conf.read_options(opts)
    t.eq(opts.video_encoder, "h264")
    t.eq(opts.quality, 25)
    t.eq(opts.trash_source, false)
    t.eq(opts.suffix, " Cut")
    local names = {}
    for i, c in ipairs(conf.configs) do names[i] = (c.enabled and "" or "!") .. c.name end
    t.eq(names, { "fast", "user", "!off" })
end)

t.test("invalid values warn and keep the previous value", function()
    write(dir .. "/tachytome/tachytome.conf", "")
    write(dir .. "/tachytome/user.conf", "quality=99\nlossless_cut=maybe\nnope=1\nconfigs=x\n")
    local opts = {}
    conf.read_options(opts)
    t.eq(opts.quality, 35)
    t.eq(opts.lossless_cut, false)
    t.eq(warning_keys(), { "warn_bad_value", "warn_unknown_key", "warn_configs_moved", "warn_bad_value_reason" })
end)

t.test("write_option and save_options", function()
    write(dir .. "/tachytome/user.conf", "# mine\nquality=30\n")
    local opts = {}
    conf.read_options(opts)
    conf.write_option("quality", 31)
    conf.write_option("trash_source", false)
    t.eq(read(dir .. "/tachytome/user.conf"), "# mine\nquality=31\ntrash_source=no\n")
    write(dir .. "/tachytome/fast.conf", "quality=30\n\nsuffix=x\n")
    conf.save_options("fast", { quality = false, preset = "6" })
    t.eq(read(dir .. "/tachytome/fast.conf"), "\nsuffix=x\npreset=6\n")
    t.eq(conf.file_options("fast"), { suffix = "x", preset = "6" })
end)

t.test("write_configs", function()
    write(dir .. "/tachytome/tachytome.conf", "")
    conf.write_configs({ { name = "user", enabled = true }, { name = "fast", enabled = false } })
    t.eq(read(dir .. "/tachytome/tachytome.conf"), "configs=user,!fast\n")
end)

t.test("tachytome is a reserved config name", function()
    t.eq(conf.config_name_error("tachytome"), "configs_reserved")
    t.eq(conf.config_name_error("Tachytome"), "configs_reserved")
    t.eq(conf.config_name_error("work"), nil)
end)

t.test("the 3.0.0 migration leaves an order file alone and takes a 2.0.0 one", function()
    local step = require 'src.migrations.3_0_0'
    os.remove(dir .. "/tachytome/default.conf")
    write(dir .. "/tachytome/tachytome.conf", "# order\nconfigs=work,user\n")
    t.eq(step.detect(), false)
    write(dir .. "/tachytome/tachytome.conf", "configs=default\n")
    t.eq(step.detect(), true)
    write(dir .. "/tachytome/tachytome.conf", "configs=work,user\nquality=20\n")
    t.eq(step.detect(), true)
    write(dir .. "/tachytome/tachytome.conf", "configs=work,!default\n")
    write(dir .. "/tachytome/work.conf", "")
    write(dir .. "/tachytome/user.conf", "")
    step.apply(step.plan())
    t.eq(read(dir .. "/tachytome/tachytome.conf"), "configs=work,user\n")
    t.eq(step.detect(), false)
    os.remove(dir .. "/tachytome/work.conf")
    write(dir .. "/tachytome/tachytome.conf", "")
end)

t.test("the 3.0.0 migration pads a separator you set with spaces", function()
    local step = require 'src.migrations.3_0_0'
    write(dir .. "/tachytome/tachytome.conf", "configs=user\n")
    write(dir .. "/tachytome/user.conf", "menu_path_separator=/\n")
    t.eq(step.plan(), nil)
    write(dir .. "/tachytome/user.conf", "menu_path_separator=>\n")
    t.eq(step.detect(), false)
    local plan = step.plan()
    t.eq(plan.lines, { { key = "migrate_separator", list = { "user.conf" } } })
    t.eq(plan.done, "migrate_separator_done")
    step.apply(plan)
    t.eq(read(dir .. "/tachytome/user.conf"), "menu_path_separator= > \n")
    local opts = { menu_path_separator = "/" }
    conf.read_options(opts)
    t.eq(opts.menu_path_separator, " > ")
    write(dir .. "/tachytome/user.conf", "")
    write(dir .. "/tachytome/tachytome.conf", "")
end)
