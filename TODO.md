# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`,
option descriptions in every `wiki/<lang>/options.md`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals. Check that naming still fits the
  release it ships in.

## 1. Serbian wiki
- `wiki/sr/`, translated from `wiki/en/` once the English wiki and help
  mode work, `options.md` is already there, moved from `sr.lua`.
- `?` finds sections by English heading anchors, so in Serbian the in-mpv
  viewer shows the whole page, keep the anchors working when translating.

## 2. Wiki site
- A separate repo builds wiki.tachytome.nnstdios.com from `wiki/`, one
  build per release tag, 1.0.0 and 2.0.0 showing their README.
- [?] What serves it, no codegen in this repo.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
