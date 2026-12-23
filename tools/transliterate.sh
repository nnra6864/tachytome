#!/bin/sh
set -e
cd "$(dirname "$0")/.."
exec luajit - "$@" <<'EOF'
local scripts = {
    {
        from  = "sr-Latn",
        to    = "sr",
        names = { language_name = "Српски" },
        pairs = {
            Lj = "Љ", LJ = "Љ", lj = "љ", Nj = "Њ", NJ = "Њ", nj = "њ", ["Dž"] = "Џ", ["DŽ"] = "Џ", ["dž"] = "џ",
            A = "А", a = "а", B = "Б", b = "б", V = "В", v = "в", G = "Г", g = "г", D = "Д", d = "д",
            ["Đ"] = "Ђ", ["đ"] = "ђ", E = "Е", e = "е", ["Ž"] = "Ж", ["ž"] = "ж", Z = "З", z = "з",
            I = "И", i = "и", J = "Ј", j = "ј", K = "К", k = "к", L = "Л", l = "л", M = "М", m = "м",
            N = "Н", n = "н", O = "О", o = "о", P = "П", p = "п", R = "Р", r = "р", S = "С", s = "с",
            T = "Т", t = "т", ["Ć"] = "Ћ", ["ć"] = "ћ", U = "У", u = "у", F = "Ф", f = "ф", H = "Х", h = "х",
            C = "Ц", c = "ц", ["Č"] = "Ч", ["č"] = "ч", ["Š"] = "Ш", ["š"] = "ш"
        },
        split  = { "injekc", "konjug", "konjunk", "nadživ", "podžanr" },
        single = "aiousk",
        keep   = {
            "mpv", "ffmpeg", "lua", "luajit", "git", "opus", "vorbis", "flac", "mkv", "mp4", "webm", "avi", "mov", "ogg", "jpeg", "jpg", "png", "gif", "avif", "jxl",
            "linux", "macos", "bsd", "windows", "hyprland", "wayland", "github", "gitlab", "forgejo", "gitea", "codeberg", "cgit", "scoop", "winget", "podman",
            "enter", "esc", "tab", "ctrl", "shift", "alt", "space", "backspace", "del", "home", "end", "pgup", "pgdn", "up", "down", "left", "right",
            "keep", "drop", "mix", "move", "at", "all", "none", "start", "auto", "latest", "master", "yes", "no", "on", "off", "string", "bool", "number", "list",
            "en", "sr", "ru", "de", "latn", "cyrl", "or", "int", "float", "sub", "mixed", "average", "paeth", "area", "bilinear", "bicubic", "spline", "lanczos", "neighbor",
            "aac", "crf", "bezier", "negate", "hue", "sigma", "monospace", "black", "gio", "arch", "flatpak", "discord", "nvidia", "intel", "mac", "mic", "desktop", "voice", "game", "local", "pair", "resume",
            "user", "agent", "referrer", "handler", "issue", "commit", "remote", "origin", "shell", "updater", "portable", "simple", "mark", "in", "out", "tachos", "tome",
            "version", "server", "relative", "menu", "language", "updates", "presets", "packs", "path", "clipboard", "trash", "method", "timecode",
            "fade", "blur", "gblur", "ramp", "default", "encoder", "scaler", "chain", "easing", "linear", "cover", "crop", "combined", "configs", "sources", "mixes", "param", "color", "libjpeg"
        }
    }
}

local check = arg[1] == "--check"
local stale = {}

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

local function write(path, text)
    if read(path) == text then return end
    stale[#stale + 1] = path
    if check then return end
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

local function list(cmd)
    local out = {}
    local p   = io.popen(cmd .. " 2>/dev/null")
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function len(s)
    return select(2, s:gsub("[^\128-\191]", ""))
end

local function word(s, w)
    local lower = w:lower()
    local core  = w:gsub("[%.:%-]+$", "")
    if core == "" then return w end
    if core:find("[qwxyQWXY%d_/~#+]") or core:find("[%.:]") then return w end
    if select(2, core:gsub("%u", "")) >= 2 then return w end
    if core:find("[^@]@") or s.keep_set[core:lower()] or s.keep_set[core:lower():match("^[^-]+")] then return w end
    if #core == 1 and core:find("%a") and not s.single:find(core:lower(), 1, true) then return w end
    for _, stem in ipairs(s.split) do
        local at = lower:find(stem, 1, true)
        if at then
            local mid = stem:find("[nld][jž]")
            return word(s, w:sub(1, at + mid - 1)) .. word(s, w:sub(at + mid))
        end
    end
    local out = {}
    local i   = 1
    while i <= #w do
        local three = w:sub(i, i + 2)
        local two   = w:sub(i, i + 1)
        if s.pairs[three] then
            out[#out + 1] = s.pairs[three]
            i             = i + 3
        elseif s.pairs[two] then
            out[#out + 1] = s.pairs[two]
            i             = i + 2
        else
            local c = w:match("^[%z\1-\127\194-\244][\128-\191]*", i)
            out[#out + 1] = s.pairs[c] or c
            i             = i + #c
        end
    end
    return table.concat(out)
end

local function prose(s, text)
    return (text:gsub("[%w\128-\255_%-%./:~@#+]+", function(w) return word(s, w) end))
end

local function spans(s, text, patterns)
    local out = {}
    local i   = 1
    while i <= #text do
        local first, last
        for _, p in ipairs(patterns) do
            local a, b = text:find(p, i)
            if a and (not first or a < first) then first, last = a, b end
        end
        if not first then
            out[#out + 1] = prose(s, text:sub(i))
            break
        end
        out[#out + 1] = prose(s, text:sub(i, first - 1))
        out[#out + 1] = text:sub(first, last)
        i             = last + 1
    end
    return table.concat(out)
end

local lua_spans = { "{[%w_]+}", "%%%a", "\\.", "&%a+;" }
local md_spans  = { "``.-``", "`[^`]*`", "<[^>]*>", "%]%b()", "https?://[^%s)>]+", "{[%w_]+}", "\\.", "&%a+;" }

local function lang_file(s, text)
    local out = {}
    local i   = 1
    while true do
        local a = text:find('"', i, true)
        if not a then break end
        local b = a + 1
        while text:sub(b, b) ~= '"' do b = b + (text:sub(b, b) == "\\" and 2 or 1) end
        out[#out + 1] = text:sub(i, a)
        out[#out + 1] = spans(s, text:sub(a + 1, b - 1), lua_spans)
        out[#out + 1] = '"'
        i             = b + 1
    end
    out[#out + 1] = text:sub(i)
    text = table.concat(out)
    for key, name in pairs(s.names) do
        text = text:gsub("(\n%s*" .. key .. "%s*=%s*)\"[^\"]*\"", "%1\"" .. name .. "\"")
    end
    return text
end

local function cells(line)
    local out  = {}
    local cell = {}
    local code = false
    local i    = 2
    while i <= #line do
        local c = line:sub(i, i)
        if c == "\\" then
            cell[#cell + 1] = line:sub(i, i + 1)
            i               = i + 1
        elseif c == "`" then
            code            = not code
            cell[#cell + 1] = c
        elseif c == "|" and not code then
            out[#out + 1] = table.concat(cell):match("^%s*(.-)%s*$")
            cell          = {}
        else
            cell[#cell + 1] = c
        end
        i = i + 1
    end
    return out
end

local function table_block(rows)
    local grid  = {}
    local width = {}
    for r, line in ipairs(rows) do
        grid[r] = cells(line)
        for c, cell in ipairs(grid[r]) do
            if not cell:find("^:?%-+:?$") then width[c] = math.max(width[c] or 0, len(cell)) end
        end
    end
    local out = {}
    for r, row in ipairs(grid) do
        local parts = {}
        for c, cell in ipairs(row) do
            if cell:find("^:?%-+:?$") then
                parts[c] = ("-"):rep(width[c] + 2)
            else
                parts[c] = " " .. cell .. (" "):rep(width[c] - len(cell)) .. " "
            end
        end
        out[r] = "|" .. table.concat(parts, "|") .. "|"
    end
    return out
end

local function md_file(s, text)
    local out   = {}
    local rows  = {}
    local fence = false
    local function flush()
        for _, line in ipairs(#rows > 0 and table_block(rows) or {}) do out[#out + 1] = line end
        rows = {}
    end
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if line:find("^%s*```") then
            flush()
            fence         = not fence
            out[#out + 1] = line
        elseif fence then
            out[#out + 1] = line
        elseif line:find("^|.*|%s*$") then
            rows[#rows + 1] = spans(s, line, md_spans)
        else
            flush()
            out[#out + 1] = spans(s, line, md_spans)
        end
    end
    flush()
    out[#out] = nil
    return table.concat(out, "\n")
end

for _, s in ipairs(scripts) do
    s.keep_set = {}
    for _, k in ipairs(s.keep) do s.keep_set[k] = true end
    local langs = list("ls -d lang packs/*/lang")
    for _, dir in ipairs(langs) do
        local text = read(dir .. "/" .. s.from .. ".lua")
        if text then write(dir .. "/" .. s.to .. ".lua", lang_file(s, text)) end
    end
    local wiki = "wiki/" .. s.to
    os.execute("mkdir -p '" .. wiki .. "'")
    local seen = {}
    for _, name in ipairs(list("ls wiki/" .. s.from)) do
        seen[name] = true
        local text = read("wiki/" .. s.from .. "/" .. name)
        if name:find("%.md$") then text = md_file(s, text) end
        write(wiki .. "/" .. name, text)
    end
    for _, name in ipairs(list("ls " .. wiki)) do
        if not seen[name] then
            stale[#stale + 1] = wiki .. "/" .. name
            if not check then os.remove(wiki .. "/" .. name) end
        end
    end
end

for _, path in ipairs(stale) do print((check and "stale " or "wrote ") .. path) end
if check and #stale > 0 then os.exit(1) end
EOF
