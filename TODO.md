# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Items 1-5 come before the restructure (item 6): they settle how Settings
looks and behaves, so the restructure extracts helpers from finished
screens instead of chasing moving ones. Items 7-9 come after it, because
they lean on the one job record and the probe split it brings.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. Flatten the Settings submenu
Getting to an option is `t`, `s`, `s`, `c`, Enter today, the Settings
submenu nests too much.
- In the `default` menu in `tachytome.conf`, the `s-s settings { ... }`
  submenu goes away. Right after where it was, in this order:
  - `s-s` Settings, the `config_manager` action, labeled Settings, not
    Config Manager.
  - `U` Update, the `update` action.
  - `S` Stats, the `stats` action.
- Menu, Language and Version leave the default layout, they're already
  options in the Config Editor (`selected_menu`, `language`, `version`)
  with pickers. Their actions (`menu_preset`, `language`, `version`) stay
  so custom menus can still bind them.
- In the `simple` menu, `S settings { ... }` becomes `S` straight to
  `config_manager`. `s` stats and `U` update are already top-level there.
- Check the README's Menu and Settings tables and every key it names, e.g.
  "switch to it with `s-s` `m`" in the Menu section, and the example menu
  comments in `tachytome.conf`.
- The Config Manager is renamed Settings everywhere: the menu row, its
  screen title, `menu_config_manager` in every language file and the
  README, which now calls the section Settings.

## 2. Translatable option names
The Config Editor shows raw keys like `screenshot_jxl_effort`, only the
descriptions (`opt_<key>` in the language files) and section headers
(`section_<id>`) are translated today. The pasted "Translate config" item
is this one.
- Every option gets a translated display name, e.g. `Screenshot JXL
  effort` / `Napor za JXL snimke ekrana`, shown in the Config Editor
  instead of the key. The key stays visible somewhere, e.g. dimmed after
  the name or in the description, since that's what goes in the file.
- Fixed values shown to the user translate too where it makes sense:
  `yes`/`no`, `stats_scope` `trashed`/`all`, `resolution_mode` and
  similar. What's written to the file never changes.
- Make adding a translation easy: one entry per option in the language
  file holding both the name and the description lines, e.g.
  `opt_quality = { name = "Kvalitet", "Kvalitet enkodera, ..." }`, read
  through `options.describe` and a new `options.name`. A missing name
  falls back to English, then to the key, like other strings.
- Fill in every option in `lang/sr.lua`, using words Serbs actually say
  (e.g. klipbord, not međuspremnik).
- README: the Translations section says how to translate options.

## 3. Settings list with headings and better search
`src/ui_settings.lua` (the Config Editor) shows one flat list, with the
hovered option's group only in the title.
- The list shows the builtin config's `## ` groups (`conf.section`,
  `section_<id>`) as headings between the options, like separators in the
  menu, not submenus. Submenus only if something later needs one, e.g. a
  menu maker. Headings aren't selectable, the cursor skips them.
- Search (`src/list_search.lua`, `/`) matches, best first:
  1. option names, translated and the raw key,
  2. headings: searching `video` keeps the Video heading and every option
     under it,
  3. current values: `jxl` finds `screenshot_format` when it's set to
     jxl, ranked below name and heading matches.
- Enter on a single match still edits it, see commit 32c3c37.
- Headings stay visible above the matching options while filtering, so
  you can tell which group a match is in.

## 4. Descriptions while editing a value
- Editing an option in the Config Editor (text input, list or picker)
  shows that option's description, the same lines shown under the list,
  under the input. Today it shows at most a range hint (`options.hint`).
- Applies to the pickers it opens too (encoder, quality, preset,
  resolution, tracks, effects) where there's room.

## 5. Proper limits on option values
Setting `pad_color=a` gives no warning anywhere: config warnings only
catch unknown keys and wrong types (number, yes/no). Strings aren't
checked, so `pad_color=a` reaches ffmpeg and the render fails.
- `options.valid` covers every option, not just the ranges in
  `options.ranges` and easings:
  - colors: theme colors as hex (`theme` channels), `pad_color` through
    `ffmpeg.color_hex`,
  - fixed sets: `container`, `screenshot_format`, `resolution_mode`,
    scalers, `cursor_style`, `stats_scope`, `selected_menu`, `language`,
  - encoders, quality and preset against the encoder's table,
  - numbers that have a sensible range but no entry yet.
- The Config Editor refuses invalid values with the reason, like typed
  numbers already do.
- Loading a config checks values too: an invalid one is a config warning
  (`notify.config("conf", ...)`, listed under the menu) and the option
  keeps its previous value, like a wrong type does now.

## 6. Restructure
- Audit section 4 (`AUDIT.md`): one job record, data-driven encoders, a
  view helper for every OSD screen, a preset store factory, one file
  module with atomic writes, `common.lua` split up, one owner for state,
  tests for the pure logic and `ffmpeg.build_args` snapshots.
- Fold the performance fixes into the `common.lua` split, where the
  ffprobe calls end up in one probe module:
  - autocrop runs at most 2-3 ffmpeg decoders at once, waits for marks to
    settle and forgets old results per file,
  - the ffprobes at render start, creation time and stream info, run in
    the background.

## 7. Reorder renders in the Render Queue
- Keys in the Render Queue move the selected queued render up or down,
  e.g. Shift+Up/Down like the Config Manager. The running render stays
  first.
- The new order is saved with the queue, so it survives a restart and
  recovery.

## 8. Edit renders in the Render Queue
- A key in the Render Queue, e.g. `e`, opens the whole Tachytome menu for
  the selected queued or failed render: marks, quality, encoder, effects,
  tracks, path and everything else.
- Confirming puts the edited render back in the queue, failed ones
  included, going through the same losses dialog as a new render.
- The Render Queue also shows each render's progress and an ETA, from the
  `speed=` and `out_time_us` ffmpeg's `-progress` already writes, and a
  render's settings can be viewed.
- Big step, not started. Much easier with the one job record from item 6.

## 9. URL and ytdl sources [?]
- ffmpeg reads plain http(s) media URLs directly, so those mostly need the
  output name taken from `media-title`, no Trash Source, and no size from
  `file_info`.
- ytdl sources aren't trivial: mpv plays the page URL through
  `stream-open-filename`, often an `edl://` joining separate video and audio
  streams with their own headers, which ffmpeg can't read, and the stream
  URLs expire.
- Open question: read the streams mpv resolved, one `-i` per stream with
  their headers, or hand the cut to `yt-dlp --download-sections` and render
  from that.
