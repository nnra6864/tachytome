# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## Before bumping the version
- Release `tachytome-cli` 3.0.0 first, it's 0.0.x until then, so the
  installers have a daemon to download.
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals, now `files` and `urls`, old ones are read as those.
- Check that pushing the 3.0.0 tag triggers the wiki build:
  `.forgejo/workflows/wiki.yaml` has `tags: ["*"]` and a `paths:` filter,
  a tag push may not count as changing those paths.
- The wiki site builds `wiki/sr/` (Cyrillic) and the new `wiki/sr-Latn/`,
  its language switcher may need both names.

## Bugs found while building the cut only extract
Not ordered, pick them up between items.
- An mp4 with `mov_text` subtitles fails to render to mkv, "Subtitle codec
  mov_text is not supported", they need converting like other containers do.
- AAC copied from an mp4 into mkv, cut mid-file, gets a 21 ms priming
  delay, the first 21 ms of audio is skipped on playback.
- Probed keyframe times are absolute, marks relative to the start, so on a
  source whose start time isn't 0 accurate and lossless seeks are off by it.
- Extracts refuse VFR (`extract_frame_rate`), the frame loss blamed on it
  was ffmpeg's `-fps_mode auto` in encodes, fixed. Check extracts keep VFR
  and allow it.
- On VFR sources progress counts frames at the guessed rate, so it sits at
  99% for the faster part.

## Rendering on devices, follow-ups
- Cancelling a daemon job leaves a downloaded input behind, release it
  once no daemon job uses it.
- Queue Manager on the daemon's queue only ran in the stubbed suite, try
  it live: two mpvs, reorder, edit, cancel, retry, close one mid render.

## 1. Rewrite AGENTS.md
- Last, the maintainer starts it.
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
