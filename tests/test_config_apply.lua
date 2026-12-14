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
    os.execute("rm -f '" .. dir .. "'/*.conf")
    write(dir .. "/tachytome.conf", "configs=!share,user,!crop\n")
    write(dir .. "/user.conf", "")
    write(dir .. "/share.conf", "fps=60\nquality=40\ncontainer=mp4\nfont_size=30\n")
    write(dir .. "/crop.conf", "video_encoder=h264\npreset=nope\nquality=30\nresolution_enabled=yes\nresolution=auto\n")
    write(dir .. "/theme.conf", "tips=no\n")
    state.load()
    state.restore({})
    config_apply.rows = {}
    config_apply.sync()
end

local function index(name)
    for i, row in ipairs(config_apply.rows) do
        if row.name == name then return i end
    end
end

t.test("rows list the built-in presets, then every config but user, all off", function()
    setup()
    local names = {}
    for i, row in ipairs(config_apply.rows) do names[i] = row.name .. (row.enabled and "+" or "-") end
    t.eq(names, { "sharing-", "share-", "crop-", "theme-" })
end)

t.test("toggling on sets only output options, off goes back to the configs", function()
    setup()
    local font = state.opts.font_size
    t.eq(config_apply.toggle(index("share")), {})
    t.eq(state.opts.fps, "60")
    t.eq(state.opts.quality, 40)
    t.eq(state.opts.container, "mp4")
    t.eq(state.opts.font_size, font)
    t.eq(conf.file_options("user"), {})
    config_apply.toggle(index("share"))
    t.eq(state.opts.fps, state.config.fps)
    t.eq(state.opts.quality, state.config.quality)
    t.eq(state.session, {})
end)

t.test("hand edits stay until a preset setting that option changes", function()
    setup()
    config_apply.toggle(index("share"))
    state.set("quality", 33)
    state.set("suffix", " Mine")
    config_apply.toggle(index("theme"))
    t.eq(state.opts.quality, 33)
    config_apply.toggle(index("share"))
    t.eq(state.opts.quality, state.config.quality)
    t.eq(state.opts.suffix, " Mine")
end)

t.test("lower presets win, moving restacks, invalid values are skipped", function()
    setup()
    config_apply.toggle(index("share"))
    t.eq(config_apply.toggle(index("crop")), { { key = "preset", val = "nope" } })
    t.eq(state.opts.quality, 30)
    t.eq(state.opts.fps, "60")
    t.eq(state.opts.video_encoder, "h264")
    t.eq(state.opts.preset, options.fallback("preset", "h264"))
    t.eq(config_apply.move(index("crop"), -1), true)
    t.eq(state.opts.quality, 40)
    config_apply.toggle(index("crop"))
    t.eq(state.opts.video_encoder, state.config.video_encoder)
    t.eq(state.opts.quality, 40)
end)

t.test("built-in presets and a config of yours with the same name replacing them", function()
    setup()
    t.eq(config_apply.is_builtin("sharing"), true)
    t.eq(config_apply.values("sharing"), { { key = "container", val = "mp4" }, { key = "quality", val = "50" } })
    config_apply.toggle(index("sharing"))
    write(dir .. "/sharing.conf", "quality=45\n")
    state.load()
    config_apply.reapply()
    t.eq(config_apply.is_builtin("sharing"), false)
    t.eq(state.opts.quality, 45)
    t.eq(state.opts.container, state.config.container)
    os.remove(dir .. "/sharing.conf")
end)

t.test("a config with only UI options changes nothing", function()
    setup()
    t.eq(config_apply.toggle(index("theme")), {})
    t.eq(state.session, {})
    write(dir .. "/tachytome.conf", "")
    for _, name in ipairs({ "share", "crop", "theme" }) do os.remove(dir .. "/" .. name .. ".conf") end
    config_apply.rows = {}
    state.load()
end)
