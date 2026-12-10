# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Item 1 builds on the view stack, items 2-3 on the one job record and the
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
- Recovering unsaved edits to effects, presets and the like.
- Users' own translation files for effects, presets and the like, found
  by a naming convention, so community effects translate without
  `label [code]` lines.
- Installing effects and presets others share, like sharing settings as
  a code.

## 1. Menu editor [?]
Menus are written by hand in the config today.
- An editor in the UI for menus: binds, submenus, labels, hiding, and the
  `show` line that picks the values next to a submenu's row.
- Open question: what else it covers and where it lives in Settings.

## 2. Render Queue progress
- The Render Queue shows each render's progress and an ETA, from the
  `speed=` and `out_time_us` ffmpeg's `-progress` already writes.

## 3. URL and ytdl sources [?]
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
