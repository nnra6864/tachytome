local t = ...

local utils = require 'mp.utils'
local mp    = require 'mp'
local base  = t.stub.tmp .. "/migrations"
local count = 0

local function sh(cmd)
    os.execute(cmd)
end

local function write(path, text)
    sh("mkdir -p '" .. path:match("^(.*)/") .. "'")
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

local function tree(dir)
    local out  = {}
    local pipe = io.popen("cd '" .. dir .. "' 2>/dev/null && find . -type f -not -path './packs/*' -not -path './tachytome/packs/*' | sort")
    for line in pipe:lines() do out[line:sub(3)] = read(dir .. "/" .. line:sub(3)) end
    pipe:close()
    return out
end

local function names(files)
    local out = {}
    for name in pairs(files) do out[#out + 1] = name end
    table.sort(out)
    return out
end

local function home(files, version)
    count       = count + 1
    local h     = { dir = base .. "/" .. count }
    h.opts      = h.dir .. "/config/script-opts"
    h.conf      = h.opts .. "/tachytome"
    h.state     = h.dir .. "/state/tachytome"
    h.windows   = 0
    sh("mkdir -p '" .. h.opts .. "' '" .. h.state .. "'")
    for name, text in pairs(files) do write(h.opts .. "/" .. name, text) end
    if version then write(h.state .. "/version", version .. "\n") end
    return h
end

local function enter(h, win, fn)
    local saved_home, saved_getenv, saved_pid = t.stub.config_home, os.getenv, utils.getpid
    local saved                               = {}
    for name, mod in pairs(package.loaded) do
        if name:find("^src%.") then saved[name] = mod end
    end
    for name in pairs(saved) do package.loaded[name] = nil end
    for name, mod in pairs(win.loaded) do package.loaded[name] = mod end
    t.stub.config_home = h.dir .. "/config"
    utils.getpid       = function() return win.pid end
    os.getenv          = function(name)
        if name == "XDG_STATE_HOME" then return h.dir .. "/state" end
        if name == "XDG_DATA_HOME" then return h.dir .. "/data" end
        return saved_getenv(name)
    end
    local ok, err = xpcall(fn, debug.traceback)
    win.loaded = {}
    for name, mod in pairs(package.loaded) do
        if name:find("^src%.") then win.loaded[name] = mod end
    end
    for name in pairs(win.loaded) do package.loaded[name] = nil end
    for name, mod in pairs(saved) do package.loaded[name] = mod end
    t.stub.config_home, os.getenv, utils.getpid = saved_home, saved_getenv, saved_pid
    if not ok then error(err, 0) end
end

local function window(h)
    h.windows = h.windows + 1
    local win = { pid = 900000 + h.windows, loaded = {}, dialogs = {}, shown = {}, timers = {}, reloads = 0, done = 0 }
    enter(h, win, function()
        win.migrate = require 'src.migrate'
        win.ui      = require 'src.ui_migrate'
        local choice = require 'src.ui_choice'
        local notify = require 'src.notify'
        local deps   = require 'src.deps'
        local update = require 'src.updater'
        win.conf     = require 'src.conf'
        choice.show  = function(title, _, choices, _, pick, lines)
            win.dialogs[#win.dialogs + 1] = { title = title, choices = choices, pick = pick, lines = lines }
        end
        notify.show          = function(msg) win.shown[#win.shown + 1] = msg end
        deps.offer_daemon    = function(done) done() end
        update.follow_latest = function() end
    end)
    function win.call(fn)
        local add_timeout = mp.add_timeout
        mp.add_timeout = function(_, cb) win.timers[#win.timers + 1] = cb end
        local ok, err = pcall(enter, h, win, fn)
        mp.add_timeout = add_timeout
        if not ok then error(err, 0) end
    end
    function win.run()
        win.call(function() win.ui.run(function() win.reloads = win.reloads + 1 end, function() win.done = win.done + 1 end) end)
        return win
    end
    function win.pick(i)
        local d = win.dialogs[#win.dialogs]
        win.call(function() d.pick(i < 0 and #d.choices + 1 + i or i) end)
        return win
    end
    function win.tick()
        local cb = table.remove(win.timers, 1)
        win.call(cb)
    end
    return win
end

local function options(h)
    local opts = {}
    local menu = nil
    local win  = { pid = 1, loaded = {} }
    local keys = {}
    enter(h, win, function()
        require 'src.options'
        local warnings = require 'src.warnings'
        local conf     = require 'src.conf'
        local state    = require 'src.state'
        state.load()
        for key, val in pairs(state.opts) do opts[key] = val end
        menu = require 'src.menus'
        menu.load()
        local function walk(rows, path)
            for _, row in ipairs(rows) do
                for _, key in ipairs(row.keys or {}) do
                    keys[path .. key] = row.action
                    if row.rows then walk(row.rows, path .. key .. " ") end
                end
            end
        end
        walk(menu.active(), "")
        opts.warned = {}
        for _, w in ipairs(warnings.list()) do opts.warned[#opts.warned + 1] = w.key end
        t.ok(not conf.hold, "not held")
    end)
    return opts, keys
end

local function has_line(lines, text)
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

local function backups(lines)
    local out = {}
    local on  = false
    for _, line in ipairs(lines) do
        if on then out[#out + 1] = line:match("^%s*(.-)$") end
        on = on or line:find(".bak", 1, true) ~= nil
    end
    table.sort(out)
    return out
end

local function made_backups(h)
    local out = {}
    for name in pairs(tree(h.opts)) do
        local file = name:gsub("^tachytome/", ""):match("^(.+)%.bak%d*$")
        if file then out[#out + 1] = file end
    end
    table.sort(out)
    return out
end

local function stock(tag, name)
    return read("src/migrations/" .. tag .. "/" .. name)
end

local function set(text, key, val)
    local out, n = ("\n" .. text):gsub("\n" .. key .. "=[^\n]*", function() return "\n" .. key .. "=" .. val end, 1)
    assert(n == 1, key)
    return out:sub(2)
end

local function old_1_0_0()
    local text = stock("1.0.0", "tachytome.conf")
    text = set(text, "quality", "28")
    text = set(text, "output_dir", "~/Clips")
    text = set(text, "combine_audio", "yes")
    text = set(text, "first_audio_only", "yes")
    text = text:gsub("(keymap default\n.-)    d trash_source_now", "%1    x trash_source_now", 1)
    text = text .. "\nkeymap mine\n    base default\n    z render\n    A first_audio_only\nend\n\nkeymap y effects\nkeymap d ignore\n"
    local effects = stock("1.0.0", "tachytome-effects.conf") .. "\neffect my_fade\n    fade 0@start 1@1\nend\n"
    return { ["tachytome.conf"] = text, ["tachytome-effects.conf"] = effects }
end

local function old_2_0_0()
    return {
        ["tachytome/tachytome.conf"] = "output_dir=~/Clips\ncombine_audio=yes\nconfigs=default,work,!off\nmenu R render\nmenu x path\n",
        ["tachytome/default.conf"]   = "# Quality\n#quality=35\nquality=28\nselected_menu=mine\n\n# My menu\nmenu mine {\n    base default\n    z render\n    s-s settings {\n        x stats\n    }\n}\n",
        ["tachytome/work.conf"]      = "container=mp4\ncombined_audio_only=yes\naudio_tracks=1,2\nmenu simple {\n    base simple\n    Q quality\n    C configs\n}\n",
        ["tachytome/off.conf"]       = "quality=10\ncombine_audio=no\n",
        ["tachytome/default.eff"]    = "effect my_fade\n    fade 0@start 1@1\nend\n",
        ["tachytome/default.trk"]    = "mine = keep 3\n"
    }
end

t.test("1.0.0 to 3.0.0 keeps options, keymaps, rebinds and effects in one dialog", function()
    local old = old_1_0_0()
    local h   = home(old)
    local win = window(h).run()
    t.eq(#win.dialogs, 1)
    local lines = win.dialogs[1].lines
    for _, text in ipairs({ "quality=28", "output_dir=~/Clips", "tracks=mix \"Combined\" at 1 keep @mixes", "old_default", "mine", "my_fade" }) do t.ok(has_line(lines, text), text) end
    win.pick(1)
    t.eq(#win.dialogs, 1, "no second dialog")
    t.eq({ win.reloads, win.done }, { 1, 1 })
    t.eq(names(tree(h.opts)), { "tachytome-effects.conf.bak", "tachytome.conf.bak", "tachytome/custom.eff", "tachytome/mine.menu", "tachytome/old_default.menu", "tachytome/user.conf", "tachytome/user.menu" })
    t.eq(read(h.opts .. "/tachytome.conf.bak"), old["tachytome.conf"])
    t.eq(backups(lines), made_backups(h))
    t.ok(read(h.conf .. "/packs/tachytome/effects.eff"), "pack installed")
    t.eq(names(tree(h.state)), { "version" })

    local opts, keys = options(h)
    t.eq(opts.warned, {})
    t.eq({ opts.quality, opts.output_dir, opts.tracks, opts.selected_menu, opts.effects_presets }, { 28, "~/Clips", "mix \"Combined\" at 1 keep @mixes", "user", "blur_fade" })
    t.eq({ keys.y, keys.d, keys.i }, { "effects", nil, "mark_in" })

    write(h.conf .. "/user.conf", "selected_menu=mine\n")
    opts, keys = options(h)
    t.eq({ keys.z, keys.x, keys["a A"] }, { "render", "trash_source_now", "combined_audio_only" })
    t.eq(#window(h).run().dialogs, 0, "asked once")
end)

t.test("1.0.0 keeps the effects_presets that were set, its old default otherwise", function()
    local function effects_of(val, user)
        local files = old_1_0_0()
        if val then files["tachytome.conf"] = set(files["tachytome.conf"], "effects_presets", val) end
        files["tachytome/user.conf"] = user
        local h = home(files)
        window(h).run().pick(1)
        return (options(h)).effects_presets
    end
    t.eq(effects_of(nil), "blur_fade")
    t.eq(effects_of("fade"), "fade")
    t.eq(effects_of(""), "")
    t.eq(effects_of(nil, "effects_presets=fade\n"), "fade")
end)

t.test("1.0.0 options merge into the user.conf the installer wrote, its lines win", function()
    local files = old_1_0_0()
    files["tachytome/user.conf"]  = "update_check=yes\nselected_menu=simple\nquality=20\n"
    files["tachytome/custom.eff"] = "effect other\n    fade 0@start 1@2\nend\n"
    local h   = home(files)
    local win = window(h).run()
    t.eq(#win.dialogs, 1)
    t.ok(not has_line(win.dialogs[1].lines, "quality=28"), "not listed")
    win.pick(1)
    t.eq(backups(win.dialogs[1].lines), made_backups(h))
    local opts, keys = options(h)
    t.eq(opts.warned, {})
    t.eq({ opts.update_check, opts.quality, opts.output_dir }, { true, 20, "~/Clips" })
    t.eq({ keys.y, keys.d }, { "effects", nil })
    t.ok(read(h.conf .. "/user.menu"):find("base simple", 1, true), "on the picked menu")
    local eff = read(h.conf .. "/custom.eff")
    t.ok(eff:find("effect other", 1, true) and eff:find("effect my_fade", 1, true), "effects merged")
    t.eq(read(h.conf .. "/user.conf.bak"), files["tachytome/user.conf"])
end)

t.test("skipping 1.0.0 leaves the installer's user.conf alone", function()
    local files = old_1_0_0()
    files["tachytome/user.conf"] = "update_check=yes\n"
    local h   = home(files)
    local win = window(h).run().pick(-2)
    t.eq(#win.dialogs, 1)
    t.eq(names(tree(h.opts)), { "tachytome-effects.conf.bak", "tachytome.conf.bak", "tachytome/user.conf" })
    t.eq(read(h.conf .. "/user.conf"), files["tachytome/user.conf"])
    t.eq(#window(h).run().dialogs, 0)
end)

t.test("2.0.0 with only configs=default,user keeps what default.conf sets", function()
    local h   = home({ ["tachytome/tachytome.conf"] = "configs=default,user\n", ["tachytome/default.conf"] = "quality=28\ncontainer=mkv\n", ["tachytome/user.conf"] = "container=mp4\n" }, "2.0.0")
    local win = window(h).run()
    t.eq(#win.dialogs, 1)
    win.pick(1)
    t.eq(read(h.conf .. "/default.conf"), nil)
    local opts = options(h)
    t.eq({ opts.quality, opts.container }, { 28, "mp4" })
    t.eq(#window(h).run().dialogs, 0)
end)

t.test("a tachytome.conf that only orders configs is left alone", function()
    local files = { ["tachytome/tachytome.conf"] = "configs=user,work\n", ["tachytome/user.conf"] = "quality=28\n", ["tachytome/work.conf"] = "container=mp4\n" }
    local h     = home(files, "2.0.0")
    t.eq(#window(h).run().dialogs, 0)
    t.eq(read(h.conf .. "/tachytome.conf"), files["tachytome/tachytome.conf"])
end)

t.test("2.0.0 to 3.0.0 keeps options, menus, rebinds and presets, every changed file as .bak", function()
    local old = old_2_0_0()
    local h   = home(old, "2.0.0")
    local win = window(h).run()
    t.eq(#win.dialogs, 1)
    win.pick(1)
    t.eq({ #win.dialogs, win.reloads, win.done }, { 1, 1, 1 })
    t.eq(backups(win.dialogs[1].lines), made_backups(h))
    for _, name in ipairs({ "tachytome.conf", "default.conf", "work.conf", "default.eff", "default.trk" }) do
        t.eq(read(h.conf .. "/" .. name .. ".bak"), old["tachytome/" .. name], name)
    end
    t.eq(read(h.conf .. "/tachytome.conf"), "configs=user,work,!off\n")
    t.eq(read(h.conf .. "/default.conf"), nil)
    t.ok(read(h.conf .. "/user.eff"):find("effect my_fade", 1, true), "effect")
    t.ok(read(h.conf .. "/user.trk"):find("mine = keep 3", 1, true), "track preset")

    local opts, keys = options(h)
    t.eq(opts.warned, {})
    t.eq({ opts.quality, opts.output_dir, opts.container, opts.effects_presets, opts.selected_menu }, { 28, "~/Clips", "mp4", "blur_fade", "user" })
    t.eq(opts.tracks, "keep 1,2 mix \"Combined\" at 1 keep @mixes")
    t.eq({ keys.R, keys.x }, { "render", "path" })
    t.ok(read(h.conf .. "/old_simple.menu"):find("C config_manager", 1, true), "renamed action")
    t.eq({ keys["s-s x"], keys["s-s v"] }, { "stats", "version" })
    t.eq(#window(h).run().dialogs, 0)
end)

local function tracks_of(files, version, pick)
    local h = home(files, version or "2.0.0")
    window(h).run().pick(pick or 1)
    return (options(h)).tracks, h
end

t.test("track options split over configs migrate as they applied together", function()
    t.eq(tracks_of({
        ["tachytome/tachytome.conf"] = "configs=a,b\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\n",
        ["tachytome/b.conf"]         = "combined_audio_only=yes\n"
    }), "mix \"Combined\" at 1 keep @mixes")
    t.eq(tracks_of({
        ["tachytome/tachytome.conf"] = "configs=b,a\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\n",
        ["tachytome/b.conf"]         = "combined_audio_only=yes\n"
    }), "mix \"Combined\" at 1 keep @mixes")
    t.eq(tracks_of({
        ["tachytome/tachytome.conf"] = "configs=a,b\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\n",
        ["tachytome/b.conf"]         = "combine_audio=no\n"
    }), "")
    t.eq(tracks_of({
        ["tachytome/tachytome.conf"] = "configs=a,user\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\naudio_tracks=1\n",
        ["tachytome/user.conf"]      = "audio_tracks=all\ncombine_audio=maybe\n"
    }), "mix \"Combined\" at 1")
end)

t.test("track options around configs= win wherever user.conf ends up", function()
    local files = {
        ["tachytome/tachytome.conf"] = "quality=20\nconfigs=a\ncombine_audio=no\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\nquality=30\n"
    }
    local tracks, h = tracks_of(files)
    t.eq(tracks, "")
    t.eq(read(h.conf .. "/tachytome.conf"), "configs=user,a\n")

    files = {
        ["tachytome/tachytome.conf"] = "combine_audio=yes\nconfigs=a\n",
        ["tachytome/a.conf"]         = "combined_audio_only=yes\n"
    }
    t.eq(tracks_of(files), "mix \"Combined\" at 1 keep @mixes")

    files = {
        ["tachytome/tachytome.conf"] = "quality=20\ncombine_audio=yes\nconfigs=a\ncontainer=mp4\nvideo_tracks=1\n",
        ["tachytome/a.conf"]         = "combined_audio_only=yes\n"
    }
    for pick = 1, 2 do t.eq(tracks_of(files, nil, pick), "mix \"Combined\" at 1 keep @mixes video 1") end
end)

t.test("a disabled config gets the chain it would load with and changes nothing", function()
    local tracks, h = tracks_of({
        ["tachytome/tachytome.conf"] = "configs=a,!b\n",
        ["tachytome/a.conf"]         = "combine_audio=yes\n",
        ["tachytome/b.conf"]         = "combined_audio_only=yes\n"
    })
    t.eq(tracks, "mix \"Combined\" at 1")
    t.eq(read(h.conf .. "/b.conf"), "tracks=mix \"Combined\" at 1 keep @mixes\n")
end)

t.test("a second window does nothing once the first migrated", function()
    for _, case in ipairs({ { old_1_0_0() }, { old_2_0_0(), "2.0.0" } }) do
        for _, pick in ipairs({ 1, -2, -1 }) do
            local h    = home(case[1], case[2])
            local a, b = window(h).run(), window(h).run()
            a.pick(1)
            local after = tree(h.opts)
            b.pick(pick)
            t.eq(tree(h.opts), after)
            t.eq({ #b.dialogs, b.reloads, b.done, b.conf.hold }, { 1, 1, 1, false })
            t.eq(#b.shown, 1)
        end
    end
end)

t.test("a second window waits while the first is migrating", function()
    local h    = home(old_2_0_0(), "2.0.0")
    local a, b = window(h).run(), window(h).run()
    local lock = h.state .. "/migration.lock"
    local pid  = io.open("/proc/self/stat", "r"):read("*n")
    write(lock, string.format("{\"pid\":%d,\"time\":%d}", pid, os.time()))
    local before = tree(h.opts)
    b.pick(1)
    t.eq(tree(h.opts), before)
    t.eq(#b.timers, 1)
    local c = window(h).run()
    t.eq({ #c.dialogs, #c.timers, c.conf.hold }, { 0, 1, true })
    os.remove(lock)
    a.pick(1)
    local after = tree(h.opts)
    b.tick()
    c.tick()
    t.eq(tree(h.opts), after)
    t.eq({ b.done, c.done, c.reloads, #c.dialogs }, { 1, 1, 1, 0 })
end)

t.test("a lock left by a dead mpv doesn't block", function()
    local h = home(old_2_0_0(), "2.0.0")
    write(h.state .. "/migration.lock", string.format("{\"pid\":%d,\"time\":%d}", 99999999, os.time()))
    local win = window(h).run().pick(1)
    t.eq(win.done, 1)
    t.eq(names(tree(h.state)), { "version" })
end)

t.test("a config changed while the dialog is open shows the new list first", function()
    local h   = home(old_2_0_0(), "2.0.0")
    local win = window(h).run()
    write(h.conf .. "/work.conf", "combine_audio=no\n")
    local before = tree(h.opts)
    win.pick(1)
    t.eq(tree(h.opts), before)
    t.eq(#win.dialogs, 2)
    win.pick(1)
    t.eq({ #win.dialogs, win.done }, { 2, 1 })
end)

local function breaking(at, crash, fn)
    local rename, remove, open = os.rename, os.remove, io.open
    local n                    = 0
    local dead                 = false
    local function step(real)
        return function(...)
            if dead then return nil, "dead" end
            n = n + 1
            if n >= at then
                dead = crash
                return nil, "broken"
            end
            return real(...)
        end
    end
    os.rename = step(rename)
    os.remove = step(remove)
    io.open   = function(path, mode)
        if dead and mode and mode:find("w") then return nil, "dead" end
        return open(path, mode)
    end
    local ok, err = pcall(fn)
    os.rename, os.remove, io.open = rename, remove, open
    if not ok then error(err, 0) end
    return n < at
end

local parts = 8

local function dies(old, version, part)
    local clean = home(old, version)
    window(clean).run().pick(1)
    local want = tree(clean.opts)
    local at   = part
    while true do
        local h   = home(old, version)
        local win = window(h).run()
        local all = breaking(at, true, function() win.pick(1) end)
        if all then break end
        local again = window(h).run()
        if #again.dialogs > 0 then
            t.eq(tree(h.opts)["tachytome/user.conf"], old["tachytome/user.conf"], "undone at " .. at)
            again.pick(1)
        end
        local got = tree(h.opts)
        for name in pairs(got) do
            if name:find("%.tmp$") then got[name] = nil end
        end
        t.eq(got, want, "died at " .. at)
        at = at + parts
    end
    t.ok(at > 10, "covered")
end

for part = 1, parts do
    t.test("dying anywhere in the middle of 1.0.0 and starting again ends up the same, part " .. part, function() dies(old_1_0_0(), nil, part) end)
    t.test("dying anywhere in the middle of 2.0.0 and starting again ends up the same, part " .. part, function() dies(old_2_0_0(), "2.0.0", part) end)
end

t.test("a failed write undoes everything and asks again next time", function()
    local old = old_2_0_0()
    local h   = home(old, "2.0.0")
    local win = window(h).run()
    local before = tree(h.opts)
    win.call(function()
        local file_lines = require 'src.file_lines'
        local real       = file_lines.write_text
        file_lines.write_text = function(path, text)
            if path:find("user%.conf$") then return false end
            return real(path, text)
        end
        win.dialogs[1].pick(1)
        file_lines.write_text = real
    end)
    t.eq(tree(h.opts), before)
    t.eq({ win.reloads, win.done, win.conf.hold }, { 0, 1, true })
    t.eq(names(tree(h.state)), { "version" })
    t.eq(read(h.state .. "/version"), "2.0.0\n")
    window(h).run().pick(1)
    t.eq((options(h)).quality, 28)
end)

t.test("a linked config stays a link, also when the migration is undone", function()
    local h    = home(old_2_0_0(), "2.0.0")
    local conf = h.conf .. "/work.conf"
    local dots = h.dir .. "/dots.conf"
    os.execute(string.format("mv '%s' '%s' && ln -s '%s' '%s'", conf, dots, dots, conf))
    local before = read(dots)
    local linked = function() return read(conf) == read(dots) and io.popen("readlink '" .. conf .. "'"):read("*l") == dots end
    local win    = window(h).run()
    win.call(function()
        local file_lines = require 'src.file_lines'
        local real       = file_lines.write_text
        local wrote      = false
        local failed     = false
        file_lines.write_text = function(path, text)
            if path == dots then wrote = true end
            if wrote and not failed and path ~= dots and not path:find("%.json$") and not path:find("%.bak%d*$") then
                failed = true
                return false
            end
            return real(path, text)
        end
        win.dialogs[1].pick(1)
        file_lines.write_text = real
        t.ok(wrote and failed, "written, then failed")
    end)
    t.ok(linked(), "undone")
    t.eq(read(dots), before)
    window(h).run().pick(1)
    t.ok(linked(), "migrated")
    t.eq((options(h)).quality, 28)
end)

t.test("a file edited after a crash is kept when the migration is undone", function()
    local h = home({ ["tachytome/tachytome.conf"] = "configs=work,user\n", ["tachytome/work.conf"] = "mine\n", ["tachytome/work.conf.bak"] = "old\n" }, "2.0.0")
    write(h.state .. "/migration.json", string.format("[{\"path\":\"%s\",\"bak\":\"%s\",\"text\":\"half\\n\"}]", h.conf .. "/work.conf", h.conf .. "/work.conf.bak"))
    window(h)
    t.eq(read(h.conf .. "/work.conf"), "old\n")
    t.eq(read(h.conf .. "/work.conf.bak2"), "mine\n")
end)

t.test("an older .bak is never overwritten", function()
    local files = old_2_0_0()
    files["tachytome/work.conf.bak"] = "from before\n"
    local h = home(files, "2.0.0")
    window(h).run().pick(1)
    t.eq(read(h.conf .. "/work.conf.bak"), "from before\n")
    t.eq(read(h.conf .. "/work.conf.bak2"), files["tachytome/work.conf"])
end)
