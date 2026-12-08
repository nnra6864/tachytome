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
