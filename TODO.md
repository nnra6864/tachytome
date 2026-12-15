# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr.lua` and `lang/ru.lua`,
option descriptions in every `wiki/<lang>/options.md`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals. Check that naming still fits the
  release it ships in.
- Check that pushing the 3.0.0 tag triggers the wiki build:
  `.forgejo/workflows/wiki.yaml` has `tags: ["*"]` and a `paths:` filter,
  a tag push may not count as changing those paths.

## 1. `?` opens the wiki site
- `help.M.url` opens the page on GitHub at the installed commit, it was
  built before wiki.tachytome.nnstdios.com existed.
- A release tag opens `https://wiki.tachytome.nnstdios.com/<tag>/<lang>/<page>/#<anchor>`,
  `index.md` is `/<tag>/<lang>/`.
- `master` installs open `/master/`. Forks keep their forge.

## 2. Pack translations can't run code
- `lang.lua` loads `lang/*.lua` with `dofile`, a pack's translation gets
  `os`, `io` and `mp`, and packs come from any git URL, also through
  config codes and pack updates.
- Pack `lang/*.lua` load with `loadfile` and `setfenv(fn, {})`, they're
  only data. The bundled ones already load that way.
- Effects keep every ffmpeg filter.
- [?] Later: restricting effects to what they're for too, if it's easy and
  doesn't limit them.

## 3. Config import shows the effects' filters
- The import dialog lists effect preset names only, some filters write
  files, e.g. `vidstabdetect=result=.bashrc` lands in mpv's cwd.
- List each imported effect's lines under its name, the dialog scrolls.

## 4. Same file through a relative path
- `mpv clip.mkv` gives `path` `clip.mkv`, the output resolves to
  `./clip.mkv`, `paths.same_path` says they differ.
- With empty `suffix` and `output_dir`, rendering over the source isn't
  noticed, the new render is then trashed as the source. The "another
  render overwrites this source" check misses it too.
- `same_path` compares absolute, normalized paths, like `dir_key`.

## 5. Leftover temp renders: Enter keeps them
- The leftovers dialog pops up at startup with Delete first, so Enter
  deletes a possibly hours long partial render.
- Keep goes first.

## 6. Reinstall keeps the old install until the new one is there
- `install.sh` removes the current install, then downloads. If that fails
  (offline, rate limit, bad version) nothing is left.
- Clone or extract next to it, swap when it worked. Same check in
  `install.ps1`.

## 7. Finding tools without `which`
- `platform.check_ffmpeg`, `platform.check_trash` and `deps` use `which`,
  Arch's `base` doesn't have it, FFmpeg then shows as missing and
  trashing is off.
- Use `sh -c 'command -v "$1"' sh <exe>`, like the installer.

## 8. MKV subtitles stretch the clip
- A subtitle running past Mark Out is copied whole, a 0.5-5s cut of a file
  with a 1-9s line is 8.5s long in MKV. MP4 is fine.
- `-bsf:s setts=duration=min(DURATION\,<end>/TB-PTS)` clamped it in a quick
  test, the exact expression needs working out for accurate, fast and
  lossless cuts.
- Related: a line already showing at Mark In is dropped. Check whether
  that's fixable too.

## 9. A finished render doesn't pull the file you're watching
- [?] Look into it first.
- Local sources only, URLs are never trashed.
- `trash.unload` removes the source from the playlist right when its
  renders finish, even mid watch, e.g. while looking for a second cut.
- If it's the playing file, trash it once playback leaves it (`end-file`).

## 10. Dialogs list every line
- The recovery dialogs and the migration dialog cut lists off with
  "+N more" (`more_count`, `ui_choice.join`) and put details in the body.
- Details go in `lines`, one per line, scrollable, like the other dialogs.

## 11. Render queue: Enter edits
- Enter edits the row like `e`, `P` pauses and resumes, `p` stays Change
  Path.
- Wiki `render-queue.md` and the key hints follow.

## 12. Dialog keys
- [?] Open discussion. Confirms use `y`/`n` (`ui_confirm`), choice dialogs
  number their choices `1`/`2`/`3`, `deps.manual` has `c` Copy (copies the
  install command) and `n` Close. All take Enter and Esc.
- Numbers are a reach, find one scheme for all dialogs, e.g. mnemonic keys
  with numbers as well.

## 13. README
- Typo "carefuly".
- Features line says "if you want it to", say it's on by default instead.

## 14. sr and ru installation pages
- `wiki/sr/installation.md` and `wiki/ru/installation.md` miss f9148cd:
  the mpv dir row, and Version lists `master` above `latest`.

## 15. Wiki site (tachytome-wiki repo)
- Source links are Forgejo style, `/src/branch/master/...`, on GitHub they
  404. GitHub stays the main forge: files `/blob/<ref>/`, dirs `/tree/<ref>/`.
- The README says it builds on every push, only `master` pushes and
  Tachytome's dispatch deploy.
- To check:
  - `angie.conf`: cache `fonts/` and `*/_astro/` as `immutable` like the
    README says. An `add_header` in a `location` drops the server level
    ones from `security.conf`, repeat them there.
  - `location = / { return 302 /latest/en/; }` instead of the meta refresh.
  - `build.mjs <repo> master` locally points `/latest` at master and lists
    only master in `versions.json`, CI isn't affected.
- The version picker opens the same page in the other version when it has
  it, its index otherwise.

## 16. Comments only where they help
- Comments are fine for what's hard to follow, edge cases and specific
  bug workarounds, not for the obvious.
- Check the existing ones, e.g. `render.lua` (progress from `frame=`),
  `queue.lua` (`total_frames`), `ffmpeg.lua` (`parse_fps`), keep what
  explains something non obvious, shorten the rest.

## 17. Tests for what deletes and kills
- `trash`, `recovery`, `probe`, `process` and `screenshot` have none.
- An opt-in test running real ffmpeg on a generated clip, skipped without
  ffmpeg: every container, lossless, accurate and fast cuts, mixes,
  effects, checking output streams and duration. That's how 8 was found.

## 18. Compatibility checks
- The wiki says mpv 0.33+, test on an old one, e.g. Ubuntu 22.04's 0.34.
- FLV copies Opus as is, older ffmpeg refuses it, check which versions.

## 19. Rewrite AGENTS.md
- [?] Open discussion.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
