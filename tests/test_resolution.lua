local t          = ...
local resolution = require 'src.resolution'

local function chain(text, step)
    local res, err = resolution.build(text)
    if not res then return err end
    local filters, ferr = resolution.filters(res, 1920, 1080, 1, step or 2)
    if not filters then return ferr end
    return table.concat(filters, ",")
end

t.test("filters", function()
    t.eq(chain("720p"), "scale=1280:720:flags=lanczos,setsar=1")
    t.eq(chain("0.5x"), "scale=960:540:flags=lanczos,setsar=1")
    t.eq(chain("halfres"), "scale=960:540:flags=lanczos,setsar=1")
    t.eq(chain("1080x1920 cover"), "scale=3414:1920:flags=lanczos,crop=1080:1920:1166:0,setsar=1")
    t.eq(chain("1080x1920 fit"), "scale=1080:608:flags=lanczos,pad=1080:1920:0:656:color=black,setsar=1")
    t.eq(chain("1:1 crop"), "crop=1080:1080:420:0,setsar=1")
    t.eq(chain("720p stretch bicubic"), "scale=1280:720:flags=bicubic,setsar=1")
    t.eq(chain("nonsense"), "Resolution: unknown 'nonsense'")
end)

t.test("step", function()
    t.eq(resolution.step("av1"), 1)
    t.eq(resolution.step("nv_h264"), 1)
    t.eq(resolution.step("h265"), 2)
    t.eq(resolution.step("AV1"), 1)
end)

local function presets(ext, text)
    local dir  = t.stub.config_home .. "/script-opts/tachytome"
    local path = dir .. "/expand." .. ext
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
    return path
end

t.test("expand carries the layer's mode and scaler, one level", function()
    local path = presets("res", "boxed = auto 720p 1:1 crop halfres\n")
    resolution.reload()
    local layers = resolution.parse("boxed cover bicubic 480p")
    t.eq(resolution.expand(layers, 2), nil)
    local out = resolution.expand(layers, 1)
    t.eq(resolution.format(out), "auto 720p bicubic 1:1 cover bicubic halfres cover bicubic 480p")
    t.eq(out[4].kind, "preset")
    t.eq(resolution.format(resolution.expand(resolution.parse("boxed"), 1)), "auto 720p 1:1 crop halfres")
    os.remove(path)
    resolution.reload()
end)
