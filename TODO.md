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

## 1. Dialog keys
- [?] Open discussion. Confirms use `y`/`n` (`ui_confirm`), choice dialogs
  number their choices `1`/`2`/`3`, `deps.manual` has `c` Copy (copies the
  install command) and `n` Close. All take Enter and Esc.
- Numbers are a reach, find one scheme for all dialogs, e.g. mnemonic keys
  with numbers as well.

## 2. Cyrillic Serbian
- `sr` becomes Cyrillic, the default like everywhere else, Latin moves to
  `sr-Latn` (BCP 47 / CLDR names), for the UI and the wiki.
- `sr` shipped in 2.0.0: `language=sr` users get Cyrillic now, the
  3.0.0 migration keeps them on `sr-Latn` or asks.
- `language=auto` picks `sr-Latn` from a `sr_RS@latin` locale.

## 3. Rewrite AGENTS.md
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
