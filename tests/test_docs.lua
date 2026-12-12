local t     = ...
local docs  = require 'src.docs'
local lang  = require 'src.lang'
local state = require 'src.state'
local conf  = require 'src.conf'

local function in_language(code, fn)
    local was = state.opts.language
    state.override("language", code)
    lang.load()
    local ok, err = pcall(fn)
    state.override("language", was)
    lang.load()
    assert(ok, err)
end

t.test("option rows become description lines", function()
    local parsed = docs.parse(table.concat({
        "| Option | Description | Type | Default |",
        "|---|---|---|---|",
        "| `mode` | Mode for boxes<br>`fit` fits inside<br>`stretch` ignores the aspect | `fit` | `fit` |",
        "| `dir`  | Dir renders go to, see [Path](path.md), **empty** uses `./` | path |  |",
        "",
        "```mode",
        "0.5x  multiplier",
        "```",
        "",
        "```",
        "| `ignored` | inside a block | x | x |",
        "```"
    }, "\n"))
    t.eq(parsed.mode, { "Mode for boxes", "  0.5x  multiplier", "  fit      fits inside", "  stretch  ignores the aspect" })
    t.eq(parsed.dir, { "Dir renders go to, see Path, empty uses ./" })
    t.eq(parsed.ignored, nil)
end)

t.test("every option has a description in the English wiki", function()
    in_language("en", function()
        for _, key in ipairs(conf.keys()) do
            t.ok(#docs.option(key) > 0, key)
        end
        t.eq(docs.option("resolution_mode")[2], "  fit      fits inside, pads the rest")
        t.eq(docs.option("resolution")[2], "  0.5x, 50%  multiplier    1920x1080  box, filled by the mode")
    end)
end)

t.test("each language reads its own wiki page", function()
    in_language("sr", function()
        t.eq(docs.option("fps"), { "FPS rendera, prazno koristi FPS izvora" })
        t.eq(docs.option("stats_scope")[2], "  u smeću  izvore koje je Tachytome bacio u smeće")
    end)
end)

t.test("a language without a wiki page uses its lang file, then English", function()
    local dir = t.stub.config_home .. "/script-opts/tachytome/lang"
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/de.lua", "w"))
    f:write('return { opt_fps = { name = "FPS", "Bilder pro Sekunde" } }\n')
    f:close()
    in_language("de", function()
        t.eq(docs.option("fps"), { "Bilder pro Sekunde" })
        t.eq(docs.option("quality"), { "Lower is better quality and a larger file" })
    end)
    os.remove(dir .. "/de.lua")
end)
