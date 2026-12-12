# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals. Check that naming still fits the
  release it ships in.

## 1. A wiki
- Last before the release, so it's split from a README that has stopped
  changing.

## 2. ytdl sources [?]
- Plain media URLs render, ytdl ones are refused with a message for now.
- mpv plays the page URL through `stream-open-filename`, often an `edl://`
  joining separate video and audio streams with their own headers, which
  ffmpeg can't read, and the stream URLs expire.
- Open question: read the streams mpv resolved, one `-i` per stream with
  their headers, or hand the cut to `yt-dlp --download-sections` and render
  from that.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
