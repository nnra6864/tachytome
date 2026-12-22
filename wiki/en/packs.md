# Packs

Presets, effects, menus and translations someone bundled up, usually a git repo.<br>
They live in `mpv/script-opts/tachytome/packs/`, one dir each:
```
packs/nnra/
  fades.eff
  vertical.res
  mine.menu
  lang/sr.lua
```

| Thing               | Named            | e.g.                 |
|---------------------|------------------|----------------------|
| Presets and effects | `pack/file/name` | `nnra/fades/blur_in` |
| Menus               | `pack/name`      | `nnra/mine`          |

- A bare name picks your own files first, then packs.
- Its `lang/` adds to Tachytome's [translations](translations.md), your own `lang/` wins.
- Pack files are yours to change, nothing restores them, but an update asks before replacing them.
- The effects and presets that come with Tachytome are the [`tachytome`](../../packs/tachytome) pack, the [installer](installation.md#installer) offers it, the Pack Manager adds it later.

## Pack Manager

`p` in [Settings](settings.md), lists your packs and where they come from.

| Key             | Does                                                      |
|-----------------|-----------------------------------------------------------|
| `Enter`/`0`-`9` | Updates the pack, installs `tachytome` when it's missing. |
| `a`             | Installs one from a repo URL.                             |
| `d`             | Deletes it, asks first.                                   |

- Installing clones it with git, or downloads its latest release, or its default branch without one, from GitHub, GitLab or Forgejo/Gitea, cgit needs git.
- Updating pulls a git pack, downloads the latest release again otherwise, `tachytome` updates from Tachytome's own copy.
- Files you changed that an update would replace are listed first, No skips it.
- A pack you dropped in without git has nothing to update from.
- [Update](upgrading.md#update) in Settings updates packs too.

## Making one

Put your files in a repo, that's it, people add it with `a`.<br>
`pack.conf` with `min_version=3.0.0` skips the pack on older Tachytome, with a warning.

Want people in other languages to get it? Use `@key` names and descriptions, see [Descriptions](preset-manager.md#descriptions), and ship a `lang/`.
