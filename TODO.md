# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Item 3 builds on the view stack, items 4-6 on the one job record and the
probe split, all from the restructure.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. Effect labels from language files
- An effect's `label` and `param_label` can name a key from the language
  files instead of the text, so the effects that come with Tachytome, and
  anyone's own, are translated in `lang/*.lua` like the rest of the UI.
- `label [sr] ...` keeps working.

## 2. Target tracks with effects
- An effect, or one of its audio atoms, can optionally target some output
  audio tracks, all of them by default.
- Needs a filter chain per output track, built after the tracks chain so
  mixes and moves are already applied.

## 3. Menu editor [?]
Menus are written by hand in the config today.
- An editor in the UI for menus: binds, submenus, labels, hiding, and the
  `show` line that picks the values next to a submenu's row.
- Open question: what else it covers and where it lives in Settings.

## 4. Reorder renders in the Render Queue
- Keys in the Render Queue move the selected queued render up or down,
  e.g. Shift+Up/Down like the Config Manager. The running render stays
  first.
- The new order is saved with the queue, so it survives a restart and
  recovery.

## 5. Edit renders in the Render Queue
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

## 6. URL and ytdl sources [?]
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
