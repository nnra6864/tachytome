# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## 1. Audit both repos
Tachytome here, the daemon in `~/Projects/nnra6864/tachytome-cli`. Report
first, a list sorted by severity with `file:line`, what goes wrong and the
fix, nothing changes until the maintainer picks what to fix.
- Bugs, races and lost files: anything that trashes, deletes or overwrites,
  and what happens when mpv, the daemon or ffmpeg dies halfway.
- Security: pairing, keys, frames and sizes from the network, paths and
  args a paired device sends, secrets or headers in logs and on disk.
- Upgrading from 1.0.0 and 2.0.0, all of `src/migrations/`.
- Both installers, every choice, with and without git, sudo and a daemon.
- Dead code, duplicates, strings and options nothing uses, `lang/*.lua`
  and `wiki/*/options.md` in step with `tachytome.conf`.
- Look at the new dialogs on screen, in all four languages: invalid config
  lines, daemon after a migration, firewall in Devices.
- Lua 5.1, 5.2 and LuaJIT, mpv builds use any of them.

Already known, decide on each:
- A source waiting for its other renders is only remembered by the mpv that
  asked, close it and cancel those renders, and it's never trashed.
- Cancelling a daemon job and closing mpv before the daemon drops it leaves
  its downloaded input behind.
- `daemon.read` can't tell a missing `queue.json` from one it failed to
  read, both count as an empty queue, which `trash.users` relies on.
- Frames for progress are only counted up to 512 MB of source
  (`scan_max` in `src/ffmpeg.lua`), above that it's a guess for VFR, and a
  VFR mkv whose header says it's constant isn't noticed.
- A mark set by hand between two frames can shift video by up to half a
  frame against copied audio, marks set while playing are on a frame.
- Mistakes in effect, preset and menu files are only listed, not offered
  for removal like config lines.
- The daemon's own list, "Loose ends" in its `TODO.md`.

Tests: `luajit tests/run.lua`, and against real ffmpeg, in parallel:
`for i in 1 2 3 4; do FFMPEG=1 SHARD=$i/4 luajit tests/run.lua ffmpeg_live & done; wait`

## 2. Wiki
- Go through every page of `wiki/en/` against the code: keys, options,
  screens, dialogs, defaults. Write what's missing.
- Look closest at what's new since 2.0.0: `devices.md`, `upgrading.md`,
  `config.md`, `recovery.md`, `menus.md`, `contributing.md`.
- Every screen and action opens the right page with `?`, `src/help.lua`.
- Then `wiki/sr-Latn/` and `wiki/ru/`, then `tools/transliterate.sh`.
- The daemon's README and `doc/DESIGN.md` match what it does.
- The wiki site builds `wiki/sr/` (Cyrillic) and the new `wiki/sr-Latn/`,
  its language switcher may need both names.

## 3. Release `tachytome-cli` 0.0.3
- `version` in `build.zig.zon` and the tag must match, the maintainer pushes
  both, a plain `git push` leaves the tag behind.
- 0.0.2 has no firewall question in `tachytome remote on` and `pair`.
- Keep 0.0.2 installed until then. Update (`u`) going from 0.0.2 to 0.0.3 is
  the first real test of it replacing the daemon.
- Never tried for real: `ufw` and `firewalld` through that question, Windows
  and macOS, the daemon started at login, GitLab.

## 4. Rewrite AGENTS.md
- The maintainer starts it.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.
- Testing: `FFMPEG=1` also renders generated clips with real ffmpeg,
  `SHARD=1/4` runs a quarter of the tests.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## 5. Release 3.0.0
- `tachytome-cli` 3.0.0 first, it's 0.0.x until then, so the installers have
  a daemon to download.
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals, now `files` and `urls`, old ones are read as those.
- Check that pushing the 3.0.0 tag triggers the wiki build:
  `.forgejo/workflows/wiki.yaml` has `tags: ["*"]` and a `paths:` filter,
  a tag push may not count as changing those paths.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
