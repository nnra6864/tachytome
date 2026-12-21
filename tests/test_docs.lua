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
    in_language("sr-Latn", function()
        t.eq(docs.option("fps"), { "FPS rendera, prazno zadržava izvorni, promenljivi ostaje promenljiv" })
        t.eq(docs.option("stats_scope")[2], "  u smeću  izvore koje je Tachytome bacio u smeće")
    end)
    in_language("ru", function()
        t.eq(docs.option("fps"), { "FPS рендеров, пусто — как у исходника, переменный остаётся переменным" })
        t.eq(docs.option("stats_scope")[2], "  в корзине  исходники, которые Tachytome отправил в корзину")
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

local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function anchors(text)
    local out   = {}
    local fence = false
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        if line:match("^```") then fence = not fence end
        local marks, title = line:match("^(##+)%s+(.-)%s*$")
        if marks and not fence then out[#out + 1] = { id = docs.anchor(title), own = title:match("<a id=") ~= nil } end
    end
    return out
end

t.test("a heading's own anchor finds its section and stays out of the text", function()
    local text         = "# Strana\n\n## Lista Trake <a id=\"tracks-list\"></a>\n\nUnutra\n\n## Dalje\n\nNapolju"
    local lines, title = docs.lines(text, "tracks-list")
    t.eq(title, "Lista Trake")
    t.eq(lines, { "Lista Trake", "", "Unutra" })
    t.eq(docs.anchor("Dalje"), "dalje")
    t.eq(docs.plain("`## X <a id=\"x\"></a>` kept"), "## X <a id=\"x\"></a> kept")
end)

t.test("every translated wiki page keeps the English page's anchors and links to them", function()
    local pipe  = io.popen("ls wiki/en")
    local pages = {}
    for name in pipe:lines() do pages[name] = true end
    pipe:close()
    local ids = {}
    for name in pairs(pages) do
        ids[name] = {}
        for _, a in ipairs(anchors(read("wiki/en/" .. name))) do ids[name][a.id] = true end
    end
    local codes = io.popen("ls wiki")
    for code in codes:lines() do
        if code ~= "en" then
            for name in pairs(pages) do
                local text = read("wiki/" .. code .. "/" .. name)
                t.ok(text, "wiki/" .. code .. "/" .. name)
                local own = {}
                for _, a in ipairs(anchors(text or "")) do
                    t.ok(a.own, code .. "/" .. name .. " heading " .. a.id .. " has no <a id>")
                    own[a.id] = true
                end
                for id in pairs(ids[name]) do t.ok(own[id], code .. "/" .. name .. "#" .. id) end
                for target in (text or ""):gmatch("%]%(([^%)]+)%)") do
                    local page, id = target:match("^([%w%-]*%.?m?d?)#(.+)$")
                    if id then
                        page = page == "" and name or page
                        t.ok(ids[page] and ids[page][id], code .. "/" .. name .. " links to " .. target)
                    end
                end
            end
            t.eq(docs.actions(read("wiki/" .. code .. "/menus.md")), docs.actions(read("wiki/en/menus.md")))
        end
    end
    codes:close()
end)
