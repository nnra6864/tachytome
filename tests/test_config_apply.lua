local t            = ...
local conf         = require 'src.conf'
local options      = require 'src.options'
local state        = require 'src.state'
local config_apply = require 'src.config_apply'

local dir = t.stub.config_home .. "/script-opts/tachytome"

local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

local function setup()
    write(dir .. "/tachytome.conf", "configs=!share,user,!crop\n")
    write(dir .. "/user.conf", "")
    write(dir .. "/share.conf", "fps=60\nquality=40\ncontainer=mp4\nfont_size=30\n")
    write(dir .. "/crop.conf", "video_encoder=h264\npreset=nope\nresolution_enabled=yes\nresolution=auto\n")
    write(dir .. "/theme.conf", "tips=no\n")
    state.load()
    state.restore({})
end

t.test("names lists every config but user", function()
    setup()
    t.eq(config_apply.names(), { "sharing", "share", "crop", "theme" })
end)

t.test("apply sets only output options for the session", function()
    setup()
    local font    = state.opts.font_size
    local applied = config_apply.apply("share")
    t.eq(applied, { fps = true, quality = true, container = true })
    t.eq(state.opts.fps, "60")
    t.eq(state.opts.quality, 40)
    t.eq(state.opts.container, "mp4")
    t.eq(state.opts.font_size, font)
    t.eq(state.session.quality, 40)
    t.eq(conf.file_options("user"), {})
end)

t.test("later configs stack on earlier ones and invalid values are skipped", function()
    setup()
    config_apply.apply("share")
    state.set("lossless_cut", true)
    local applied, invalid = config_apply.apply("crop")
    t.eq(applied, { video_encoder = true, resolution_enabled = true, resolution = true })
    t.eq(invalid, { { key = "preset", val = "nope" } })
    t.eq(state.opts.fps, "60")
    t.eq(state.opts.video_encoder, "h264")
    t.eq(state.opts.lossless_cut, false)
    t.eq(state.opts.preset, options.fallback("preset", "h264"))
end)

t.test("built-in presets apply and a config of yours with the same name replaces them", function()
    setup()
    t.eq(config_apply.is_builtin("sharing"), true)
    t.eq(config_apply.values("sharing"), { { key = "container", val = "mp4" }, { key = "quality", val = "50" } })
    write(dir .. "/sharing.conf", "quality=45\n")
    state.load()
    t.eq(config_apply.is_builtin("sharing"), false)
    t.eq(config_apply.names(), { "share", "crop", "sharing", "theme" })
    t.eq(config_apply.values("sharing"), { { key = "quality", val = "45" } })
    os.remove(dir .. "/sharing.conf")
end)

t.test("a config with only UI options applies nothing", function()
    setup()
    local applied, invalid = config_apply.apply("theme")
    t.eq(applied, {})
    t.eq(invalid, {})
    t.eq(state.opts.tips, true)
    write(dir .. "/tachytome.conf", "")
    for _, name in ipairs({ "share", "crop", "theme" }) do os.remove(dir .. "/" .. name .. ".conf") end
    state.load()
end)
