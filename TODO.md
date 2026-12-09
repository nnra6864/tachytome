# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Item 5 builds on the view stack, items 6-8 on the one job record and the
probe split, all from the restructure.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.
- Low priority: sharing settings as a code with the version in it, maybe
  through a small server.

## Later
- Rework the keymap to be consistent and intuitive, e.g. `s` saves
  everywhere, scaling in the Resolution List moves off it, and Enter on
  the Effects toggle closes the list back to the menu.
- Shorten config comments, hints and UI strings to the minimum, and
  generalize strings so fewer, clearer ones are shared; details go in the
  wiki.
- A wiki.
- Picking what a tracks layer keeps with no file loaded, today only `e`
  types it.
- Path display like shells, full, `~/Vi/ta/test.mkv`, `~/V/t/test.mkv`
  and so on, picked in the config.
- Headers nest too deep, shorten them like paths or show only the
  current menu.
- Recovering unsaved edits to effects, presets and the like.
- Investigate the video maybe jumping to the mark in when changing the
  path, unconfirmed.

## 1. Keyframes for effects
One way to say "this value changes over time", replacing `duration`,
`anchor`, windows and the special timed atoms in new effects.
- Syntax: `value@time` keyframes, a curve between two keyframes shapes
  the change between them, linear without one, values hold before the
  first and after the last, e.g.
  `fade 0@start {in_curve} 1@{in}   1@-{out} {out_curve} 0@end`.
- Times: `1.5` seconds from the start, `-0.5` before the end,
  `start`/`end`, `50%`, `{param}`.
- Built-in fade gets `in`/`out` durations and `in_curve`/`out_curve`
  params, a duration of 0 turns that side off.
- Old syntax (`duration`, `anchor`, plain `fade`, `ramp`, `vanimate`)
  keeps parsing, translated to keyframes, no migration; the effects that
  come with Tachytome are rewritten in the new syntax.
- Steps:
  1. Keyframe module, parse, resolve times, evaluate, with tests.
  2. Atoms take keyframes, old syntax maps onto them, built-ins rewritten.
  3. Keyframes in raw filters, `[0@start 0.2@50% 0@end]` as an option
     value, through sendcmd, only for `name=` options ffmpeg can change
     while playing, `!` otherwise.
  4. Effect Editor edits keyframes: add, remove, retime, curves.
  5. Tweak an effect in the stack: the Effect Editor on a session copy,
     Enter applies, save as preset still there; queued renders carry
     the copy.
  6. Target tracks, see item 2.

## 2. Target tracks with effects
- Audio effects already run per output track when the tracks chain is
  used, targeting builds each track's chain from the effects meant for
  it, the plain `-af` path switches to it when targets differ.
- A Tracks value on the instance when tweaking it, all by default, and
  an optional `tracks "Mic", 2` line in a preset, names or output
  positions.

## 3. Expand nested presets, rename keeps references
- A key on a preset layer in the Resolution and Tracks Lists replaces it
  with the preset's own layers, one level, in your copy of the chain.
- Renaming a preset lists what uses it by name, other presets,
  `resolution=`/`tracks=` in configs, `effects_presets`, and asks to
  update them in one dialog.

## 4. Effect labels from language files
- An effect's `label` and `param_label` can name a key from the language
  files instead of the text, so the effects that come with Tachytome, and
  anyone's own, are translated in `lang/*.lua` like the rest of the UI.
- `label [sr] ...` keeps working.

## 5. Menu editor [?]
Menus are written by hand in the config today.
- An editor in the UI for menus: binds, submenus, labels, hiding, and the
  `show` line that picks the values next to a submenu's row.
- Open question: what else it covers and where it lives in Settings.

## 6. Reorder renders in the Render Queue
- Keys in the Render Queue move the selected queued render up or down,
  e.g. Shift+Up/Down like the Config Manager. The running render stays
  first.
- The new order is saved with the queue, so it survives a restart and
  recovery.

## 7. Edit renders in the Render Queue
- A key in the Render Queue, e.g. `e`, opens the whole Tachytome menu for
  the selected queued or failed render: marks, quality, encoder, effects,
  tracks, path and everything else.
- Confirming puts the edited render back in the queue, failed ones
  included, going through the same losses dialog as a new render.
- The Render Queue also shows each render's progress and an ETA, from the
  `speed=` and `out_time_us` ffmpeg's `-progress` already writes, and a
  render's settings can be viewed.
- Big step, not started. Much easier with the one job record from the
  restructure.

## 8. URL and ytdl sources [?]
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
