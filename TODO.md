# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Items 2-3 build on the view helper and the preset store factory, items 4-6
on the one job record and the probe split, all from the restructure.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. View stack
Left over from the restructure. Every screen now opens, binds, renders and
closes through `src/view.lua`, but going back to the parent is still an
`on_close`/`open_ui` callback passed down by hand.
- A view stack, `view.push(v)`/`view.pop()`, where closing a screen
  reopens the one under it, replacing those chains. Needs testing in mpv
  through every screen-to-screen path, so it got its own step.

## 2. Preset editors [?]
Effects, resolution and track presets can be picked, toggled, tuned for
the session and saved, but writing a new one or changing what an existing
one does means editing its `.eff`, `.res` or `.trk` file by hand.
- An editor for each kind that creates, edits and deletes presets from
  the UI, writing the file the way the Preset Manager already does and
  keeping its comments.
- Open questions:
  - effects: build an effect atom by atom from a list with their params,
    or edit its text with live validation,
  - whether resolution and track presets need more than the save-as they
    have now, since their lists already build the chain layer by layer.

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
- Big step, not started. Much easier with the one job record from item 1.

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
