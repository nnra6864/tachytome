local t      = ...
local forge  = require 'src.forge'
local remote = require 'src.remote'

local gh  = remote.parse("https://github.com/me/fx")
local gl  = remote.parse("git@gitlab.com:me/fx.git")
local fj  = remote.parse("https://codeberg.org/me/fx")
local any = remote.parse("https://git.example.com/me/fx")

t.test("known hosts get their forge, others try Forgejo, GitLab and cgit", function()
    t.eq(forge.kinds(gh), { "github" })
    t.eq(forge.kinds(gl), { "gitlab" })
    t.eq(forge.kinds(fj), { "forgejo" })
    t.eq(forge.kinds(remote.parse("https://gitlab.gnome.org/a/b")), { "gitlab" })
    t.eq(forge.kinds(any), { "forgejo", "gitlab", "cgit" })
end)

t.test("file links follow each forge's layout", function()
    t.eq(forge.file("github", gh, "abc", "commit", "wiki/en/a.md", "x"), "https://github.com/me/fx/blob/abc/wiki/en/a.md#x")
    t.eq(forge.file("gitlab", gl, "dev", "branch", "wiki/en/a.md", ""), "https://gitlab.com/me/fx/-/blob/dev/wiki/en/a.md")
    t.eq(forge.file("forgejo", fj, "1.0.0", "tag", "wiki/en/a.md"), "https://codeberg.org/me/fx/src/tag/1.0.0/wiki/en/a.md")
    t.eq(forge.file("cgit", any, "abc", "commit", "wiki/en/a.md", "x"), "https://git.example.com/me/fx/tree/wiki/en/a.md?id=abc#x")
    t.eq(forge.file("cgit", any, "dev", "branch", "wiki/en/a.md"), "https://git.example.com/me/fx/tree/wiki/en/a.md?h=dev")
end)

t.test("archives and release APIs follow each forge's layout", function()
    t.eq(forge.archive("github", gh, "1.0"), "https://github.com/me/fx/archive/1.0.tar.gz")
    t.eq(forge.archive("forgejo", fj, "1.0"), "https://codeberg.org/me/fx/archive/1.0.tar.gz")
    t.eq(forge.archive("gitlab", gl, "1.0"), "https://gitlab.com/me/fx/-/archive/1.0/fx-1.0.tar.gz")
    t.eq(forge.archive("cgit", any, "1.0"), "https://git.example.com/me/fx/snapshot/fx-1.0.tar.gz")
    t.eq(forge.latest("github", gh), "https://api.github.com/repos/me/fx/releases/latest")
    t.eq(forge.latest("forgejo", fj), "https://codeberg.org/api/v1/repos/me/fx/releases/latest")
    t.eq(forge.latest("gitlab", gl), "https://gitlab.com/api/v4/projects/me%2Ffx/releases/permalink/latest")
    t.eq(forge.latest("cgit", any), nil)
    t.eq(forge.list(any, function(kind) return forge.latest(kind, any) end), {
        "https://git.example.com/api/v1/repos/me/fx/releases/latest",
        "https://git.example.com/api/v4/projects/me%2Ffx/releases/permalink/latest"
    })
end)
