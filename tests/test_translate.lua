local t         = ...
local stub      = t.stub
local state     = require 'src.state'
local lang      = require 'src.lang'
local options   = require 'src.options'
local translate = require 'src.translate'

local user_dir = stub.config_home .. "/script-opts/tachytome/lang"
local pack_dir = stub.config_home .. "/script-opts/tachytome/packs/tachytome/lang"

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local f = assert(io.open(path, "w"))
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

t.test("serializing the shipped language files gives them back", function()
    for _, path in ipairs({ "lang/en.lua", "lang/sr.lua", "lang/sr-Latn.lua", "lang/ru.lua", "packs/tachytome/lang/en.lua", "packs/tachytome/lang/sr.lua", "packs/tachytome/lang/sr-Latn.lua", "packs/tachytome/lang/ru.lua" }) do
        local order = translate.order((path:gsub("[^/]+%.lua$", "en.lua")))
        t.eq(table.concat(translate.serialize(dofile(path), order), "\n") .. "\n", read(path), path)
    end
end)

t.test("set and get reach strings, lines, names and values", function()
    local tbl = { opt_x = { name = "X", values = { a = "A" }, "one", "two" }, plain = "P" }
    t.eq(translate.get(tbl, "opt_x", {}), { "one", "two" })
    t.eq(translate.get(tbl, "opt_x", { "values", "a" }), "A")
    t.eq(translate.get(tbl, "plain", {}), "P")
    translate.set(tbl, "opt_x", {}, { "uno" })
    t.eq(tbl.opt_x, { name = "X", values = { a = "A" }, "uno" })
    translate.set(tbl, "opt_x", { "values", "a" }, nil)
    t.eq(tbl.opt_x, { name = "X", "uno" })
    translate.set(tbl, "opt_x", {}, nil)
    translate.set(tbl, "opt_x", { "name" }, nil)
    t.eq(tbl.opt_x, nil)
    translate.set(tbl, "plain", {}, nil)
    translate.set(tbl, "new", { "name" }, "N")
    t.eq(tbl, { new = { name = "N" } })
end)

t.test("dropped placeholders are listed once", function()
    t.eq(translate.dropped("{a} and {b} and {a}", "{b} only"), { "{a}" })
    t.eq(translate.dropped("{a}", "{a}"), {})
    t.eq(translate.dropped("none", "x"), {})
    t.eq(translate.parse("one\ntwo", { "x" }), { "one", "two" })
    t.eq(translate.parse("", "x"), nil)
end)

t.test("recording lists the keys drawn since the last screen", function()
    lang.record(true)
    lang.t("menu_mark_in")
    lang.field("opt_fps", "name")
    lang.lines("opt_fps")
    lang.t("no_such_key")
    lang.drawn()
    lang.t("menu_mark_out")
    lang.t("menu_mark_in")
    t.eq(lang.screen(), {
        { key = "menu_mark_in", path = {} },
        { key = "opt_fps", path = { "name" } },
        { key = "opt_fps", path = {} },
        { key = "menu_mark_out", path = {} }
    })
    lang.drawn()
    t.eq(#lang.screen(), 2)
    lang.record(false)
    lang.t("menu_render")
    t.eq(#lang.screen(), 2)
end)

t.test("a user file with only a name keeps the shipped description", function()
    write(user_dir .. "/sr-Latn.lua", 'return { opt_fps = { name = "Moj FPS" } }\n')
    in_language("sr-Latn", function()
        t.eq(lang.field("opt_fps", "name"), "Moj FPS")
        t.ok(lang.lines("opt_fps")[1] ~= "FPS of renders, empty uses the source's")
    end)
    os.remove(user_dir .. "/sr-Latn.lua")
end)

t.test("saving writes Tachytome strings to your lang dir and pack strings to the pack", function()
    local pack_sr = read(pack_dir .. "/sr.lua")
    write(user_dir .. "/de.lua", 'return { effect_fade = "Alt" }\n')
    in_language("de", function()
        t.ok(translate.save({ key = "menu_mark_in", path = {} }, "de", "Anfang"))
        t.ok(translate.save({ key = "opt_fps", path = { "name" } }, "de", "Bilder"))
        t.ok(translate.save({ key = "effect_fade", path = {} }, "de", "Blende"))
        t.eq(lang.t("menu_mark_in"), "Anfang")
        t.eq(lang.field("opt_fps", "name"), "Bilder")
        t.eq(lang.t("effect_fade"), "Blende")
        t.eq(dofile(user_dir .. "/de.lua"), { menu_mark_in = "Anfang", opt_fps = { name = "Bilder" } })
        t.eq(dofile(pack_dir .. "/de.lua"), { effect_fade = "Blende" })
        t.ok(translate.save({ key = "menu_mark_in", path = {} }, "de", ""))
        t.eq(lang.t("menu_mark_in"), "Mark In")

        local ok, path = translate.export("de")
        t.ok(ok)
        t.eq(path, user_dir .. "/export/de.lua")
        t.eq(dofile(path), { opt_fps = { name = "Bilder" } })
    end)
    t.eq(read(pack_dir .. "/sr.lua"), pack_sr)
    os.remove(pack_dir .. "/de.lua")
    os.remove(user_dir .. "/de.lua")
    os.execute("rm -rf '" .. user_dir .. "/export'")
end)

t.test("the language option takes a new code", function()
    t.ok(options.typed("language"))
    t.ok(options.valid("language", "de"))
    t.ok(options.valid("language", "pt-BR"))
    t.ok(not options.valid("language", "d e"))
end)

t.test("ctrl+t lists the screen's strings and Enter translates one", function()
    local ui_list      = require 'src.ui_list'
    local ui_translate = require 'src.ui_translate'
    in_language("de", function()
        ui_translate.toggle()
        ui_list.show("Pick", { "alpha" }, nil, function() end, function() end)
        stub.press("ctrl+t")
        t.ok(stub.text():find("untranslated", 1, true), stub.text())
        t.ok(stub.text():find("e export", 1, true), stub.text())
        stub.press("ENTER")
        t.eq(state.ui_owner, "input")
        stub.press("ctrl+u")
        stub.press("x")
        stub.press("ENTER")
        local saved = dofile(user_dir .. "/de.lua")
        local key   = next(saved)
        t.eq(saved[key], "x")
        t.eq(lang.t(key), "x")
        stub.press("ESC")
        t.ok(stub.text():find("Pick", 1, true), stub.text())
        stub.press("ESC")
        ui_translate.toggle()
    end)
    t.eq(state.ui_owner, nil)
    t.ok(not stub.bound("ctrl+t"))
    for _, ov in ipairs(stub.overlays) do ov:remove() end
    os.remove(user_dir .. "/de.lua")
end)
