local t            = ...
local lang         = require 'src.lang'
local state        = require 'src.state'
local preset_files = require 'src.preset_files'

local dir = t.stub.config_home .. "/script-opts/tachytome/lang"

local function write(name, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. name, "w"))
    f:write(text)
    f:close()
end

local function in_language(code, fn)
    local was = state.opts.language
    state.override("language", code)
    lang.load()
    local ok, err = pcall(fn)
    state.override("language", was)
    lang.load()
    assert(ok, err)
end

local function has(list, val)
    for _, v in ipairs(list) do
        if v == val then return true end
    end
    return false
end

t.test("user language files add and override keys", function()
    write("sr-Latn.lua", 'return { effect_fade = "Moje pretapanje", my_key = "Moje" }\n')
    write("en.lua", 'return { my_key = "Mine", my_only_en = "English" }\n')
    in_language("sr-Latn", function()
        t.eq(lang.t("effect_fade"), "Moje pretapanje")
        t.eq(lang.t("effect_grain"), "Zrno")
        t.eq(lang.t("my_key"), "Moje")
        t.eq(lang.t("my_only_en"), "English")
    end)
    in_language("en", function()
        t.eq(lang.t("my_key"), "Mine")
        t.eq(lang.t("effect_fade"), "Fade")
    end)
    os.remove(dir .. "/sr-Latn.lua")
    os.remove(dir .. "/en.lua")
end)

t.test("a user language file adds a language", function()
    write("de.lua", 'return { effect_fade = "Blende" }\n')
    t.ok(has(lang.available(), "de"))
    in_language("de", function()
        t.eq(lang.code, "de")
        t.eq(lang.t("effect_fade"), "Blende")
        t.eq(lang.t("effect_grain"), "Grain")
    end)
    os.remove(dir .. "/de.lua")
    t.ok(not has(lang.available(), "de"))
end)

t.test("descriptions name language keys", function()
    write("sr-Latn.lua", 'return { my_desc = { "Prvi", "Drugi" } }\n')
    in_language("sr-Latn", function()
        t.eq(lang.text({ "@my_desc Fallback", "more" }), { "Prvi", "Drugi" })
        t.eq(lang.text({ "@desc_res_autocrop Crops black bars" }), { "Seče crne trake" })
        t.eq(lang.text({ "@missing Fallback", "more" }), { "Fallback", "more" })
        t.eq(lang.text({ "@missing", "more" }), { "more" })
        t.eq(lang.text({ "@@home" }), { "@home" })
        t.eq(lang.text({ "Plain", "[sr]", "Obično" }), { "Obično" })
        local descs = preset_files.descriptions({ { file = "tachytome/resolutions", line = 10 } }, "res")
        t.eq(select(2, next(descs)), { "3/4 veličine, npr. 2560x1440 u 1920x1080" })
    end)
    os.remove(dir .. "/sr-Latn.lua")
end)

t.test("language files are plain data without os, io or mp", function()
    local path = dir .. "/sandbox.lua"
    write("sandbox.lua", "return { a = \"A\" }\n")
    local ok, tbl = lang.load_data(path)
    t.ok(ok)
    t.eq(tbl, { a = "A" })
    for _, body in ipairs({ "os.execute(\"touch " .. dir .. "/pwned\") return {}", "return { a = io.open(\"/etc/passwd\") }", "return { a = mp.get_property(\"pid\") }" }) do
        write("sandbox.lua", body .. "\n")
        t.ok(not lang.load_data(path), body)
    end
    t.ok(not io.open(dir .. "/pwned"))
    os.remove(path)
end)

local function detected(locale)
    local getenv = os.getenv
    os.getenv    = function(name)
        if name == "LC_ALL" then return locale end
        return getenv(name)
    end
    local was = state.opts.language
    state.override("language", "auto")
    lang.load()
    local code = lang.code
    os.getenv  = getenv
    state.override("language", was)
    lang.load()
    return code
end

t.test("auto picks Cyrillic or Latin Serbian from the system locale", function()
    t.eq(detected("sr_RS.UTF-8"), "sr")
    t.eq(detected("sr_RS.UTF-8@latin"), "sr-Latn")
    t.eq(detected("sr_RS@cyrillic"), "sr")
    t.eq(detected("sr-Latn-RS"), "sr-Latn")
    t.eq(detected("sr-Cyrl-RS"), "sr")
    t.eq(detected("ru_RU.UTF-8"), "ru")
end)

t.test("languages show their own names", function()
    t.eq(lang.name("en"), "English")
    t.eq(lang.name("sr"), "Српски")
    t.eq(lang.name("sr-Latn"), "Srpski (latinica)")
    t.eq(lang.name("xx"), "xx")
end)

t.test("the closest language tag wins", function()
    local lines = { "Plain", "[sr]", "Ћирилица", "[sr-Latn]", "Latinica" }
    in_language("sr-Latn", function()
        t.eq(lang.text(lines), { "Latinica" })
        t.eq(lang.choose({ sr = "a", ["sr-latn"] = "b" }), "b")
        t.eq(lang.text({ "Plain", "[sr]", "Obično" }), { "Obično" })
    end)
    in_language("sr", function()
        t.eq(lang.text(lines), { "Ћирилица" })
        t.eq(lang.choose({ sr = "a", ["sr-latn"] = "b" }), "a")
    end)
end)

t.test("Cyrillic Serbian is up to date with Latin, tools/transliterate.sh writes it", function()
    local status = os.execute("cd '" .. t.stub.root .. "' && sh tools/transliterate.sh --check")
    t.ok(status == 0 or status == true)
end)
