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

## 1. A finished render doesn't pull the file you're watching
- Local sources only, URLs are never trashed.
- `trash.unload` removes the source from the playlist right when its
  renders finish, even mid watch, e.g. while looking for a second cut.
- If it's the playing file, trash it once playback leaves it (`end-file`).
- Found: URLs and downloads are already never trashed, the source waits
  for its last queued or failed job, then `trash.unload` removes it from
  the playlist even while it plays.
- Plan: when it's the playing file, keep it pending and trash it on the
  next `end-file` that isn't `quit`, `trash_now` stays immediate.
- [?] Quitting mpv while it's pending: keep the file (trashing on quit
  can be cut off), or trash it anyway.
- [?] `keep-open=yes` or a loop never ends the file, it then waits until
  you move on. Fine?
- [?] A short OSD line at render end, e.g. "Trashes when you leave it"?

## 2. Dialog keys
- [?] Open discussion. Confirms use `y`/`n` (`ui_confirm`), choice dialogs
  number their choices `1`/`2`/`3`, `deps.manual` has `c` Copy (copies the
  install command) and `n` Close. All take Enter and Esc.
- Numbers are a reach, find one scheme for all dialogs, e.g. mnemonic keys
  with numbers as well.

## 3. Old FFmpeg
- Tested on Ubuntu 22.04: mpv 0.34 works (after the Lua 5.2 fix),
  FFmpeg 4.4 has no libsvtav1, the default AV1 render fails with
  "Unrecognized option 'svtav1-params'", nothing warns before.
  `-svtav1-params` needs FFmpeg 5.0+.
- FLV takes Opus, FLAC and AC3 only from FFmpeg 8.0, `ffmpeg.lua` offers
  them for FLV always, 4.4 refuses with "codec not compatible with flv".
- [?] Check the encoder and FLV codecs against what the installed FFmpeg
  has and list re-encodes in the lossy dialog, or only say it in the wiki.
- MKV subtitles end at Mark Out only with FFmpeg newer than 4.4 (`setts`
  `duration`), older ones keep the whole line.

## 4. Rewrite AGENTS.md
- [?] Open discussion.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.
- Testing: `FFMPEG=1 luajit tests/run.lua` also renders a generated clip
  with real ffmpeg.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
