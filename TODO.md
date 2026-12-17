# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals. Check that naming still fits the
  release it ships in.
- Check that pushing the 3.0.0 tag triggers the wiki build:
  `.forgejo/workflows/wiki.yaml` has `tags: ["*"]` and a `paths:` filter,
  a tag push may not count as changing those paths.
- The wiki site builds `wiki/sr/` (Cyrillic) and the new `wiki/sr-Latn/`,
  its language switcher may need both names.

## 1. Keep the source's frame timing
- Only add `fps=` when FPS is set, phone VFR stays VFR.
- Keyframes, effects and progress keep using the average FPS.

## 2. Warn when HDR10+ is lost
- Probe the first frame for HDR10+ side data.
- Encoders say if they keep it, only libaom does through ffmpeg,
  tested on ffmpeg 9.1: SVT-AV1, x265 and NVENC drop it.
- List it in the lossy changes dialog.

## 3. libaom AV1 encoder
- Keeps HDR10+ per frame, slower than SVT-AV1, which stays the default.
- [?] Defaults: `cpu-used`, CRF, `row-mt` and tiles.
- H265 HDR10+ via `hdr10plus-tool` is left to contributors.

## 4. Offer libaom for HDR10+ files
- In the lossy changes dialog when queueing, choices:
  1. Switch to libaom, like picking it in Encoder: recommended quality
     and preset, nothing queued, the dialog doesn't come back.
  2. Render with libaom defaults, this render only, settings untouched.
  3. Render without HDR10+, today's "queue anyway".
  4. Cancel.
- Details list HDR10+ and the libaom values, e.g. `CRF 30, cpu-used 4`.
- 1 and 2 only when a build with libaom loses nothing else and works,
  checked on the machine that renders, remote included.
- Renders queued for later offer only 2, 3 and 4.

## 5. Rewrite AGENTS.md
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
