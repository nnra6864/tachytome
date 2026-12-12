# Packs

A pack is a dir in `mpv/script-opts/tachytome/packs/`, e.g. a cloned repo or a submodule, holding `.eff`, `.res`, `.trk` and `.menu` files and its own `lang/<code>.lua`:
```
packs/nnra/
  fades.eff
  vertical.res
  lang/sr.lua
```
- Its presets are named `pack/file/name`, e.g. `nnra/fades/blur_in`, and listed under `pack/file`, a bare name picks your own files first, then packs.
- Its menus are named `pack/name`, e.g. `nnra/mine`.
- Its `lang/` keys add to Tachytome's, your own `lang/` wins over them, see [Translations](translations.md).
- Pack files are yours to change like any other, nothing restores them.
- The effects and presets that come with Tachytome are the [`tachytome`](../packs/tachytome) pack, the [installer](installation.md#installer) offers it.

## Pack Manager

`p` in [Settings](config.md#settings) lists your packs with where they come from.

| Keybind   | Action | Description                                                  |
|-----------|--------|--------------------------------------------------------------|
| Enter/0-9 | Update | Update the pack under the cursor, or by number.              |
| a         | Add    | Install a pack from a repo URL.                              |
| d         | Delete | Delete the pack's dir, asks first.                           |
| Esc       | Back   | Back to Settings.                                            |

- Adding clones the repo with git, or downloads its latest release, or its default branch without one, from GitHub or Forgejo/Gitea hosts.
- Updating a git pack pulls its branch, a downloaded one gets the latest release again, `tachytome` is updated from Tachytome's own copy.
- Files you changed that an update would replace are listed first, No skips the update.
- A pack you put there yourself without git has nothing to update from.
- A `pack.conf` with `min_version=3.0.0` skips the pack on older Tachytome versions, with a warning.
