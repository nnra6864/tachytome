# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. Recovering unsaved edits
- Effects, presets, menus and the like being edited survive a crash or an
  accidental close, and are offered back like render queues.

## 2. Later features
- Picking what a tracks layer keeps with no file loaded, today only `e`
  types it.
- Users' own translation files for effects, presets and the like, found
  by a naming convention, so community effects translate without
  `label [code]` lines.
- Customizing more of the UI than menus, e.g. lists and dialogs.
- The installer configures some things, e.g. the menu, minimal, standard
  or advanced.

## 3. Sharing
- Sharing settings as a code with the version in it, maybe through a small
  server. A config, as applied from Presets, is the natural unit to share.
- Installing effects and presets others share the same way.

## 4. A wiki
- Last before the release, so it's split from a README that has stopped
  changing.

## 5. URL and ytdl sources [?]
- Builds on the one job record and the probe split from the restructure.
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
