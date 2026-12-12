# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals. Check that naming still fits the
  release it ships in.

## 1. Option docs from the wiki
- The Config Editor reads option descriptions from the tables in
  `wiki/<lang>/options.md`, falling back to English, and the `opt_`
  descriptions leave the lang files, names and `values` stay.
- The `resolution` and `tracks` cheat sheets, column aligned in `en.lua`
  now, go in a code block under the Options table tagged with the option,
  e.g. ```` ```resolution ````, shown under its description.

## 2. Help mode
- `?` starts help mode, cancelable, then a key shows that entry's wiki
  docs.
- Opens the browser by default, the git remote at the installed tag, or
  GitHub without git, a setting shows it in mpv instead.
- The in-mpv view reads markdown as plain text, no table layout: each row
  on its own line with its cells cleanly separated, `<br>` as a line
  break, headers, lists, code and links readable, markup stripped.

## 3. Serbian wiki
- `wiki/sr/`, translated from `wiki/en/` once that's settled.

## 4. Wiki site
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
