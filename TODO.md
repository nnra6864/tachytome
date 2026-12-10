# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. Installing packs
- From a repo by git clone or submodule when git is there, from an
  archive otherwise, the same way the updater gets Tachytome.
- From the UI and the installer, the updater updates packs too.

## 2. Translation mode
- While on, every key drawn is recorded, so it lists what's on the current
  screen, English on the left, the translation on the right, Enter edits.
- Writes to the user `lang/` dir, or the pack's `lang/` for pack strings,
  never the script's, with a way to export it for contributing.
- Warns when a translation drops a `{placeholder}`.

## 3. Later features
- Customizing more of the UI than menus, e.g. lists and dialogs.
- The installer configures some things, e.g. the menu, minimal, standard
  or advanced.

## 4. Sharing
- Sharing settings as a code with the version in it, maybe through a small
  server. A config, as applied from Presets, is the natural unit to share.

## 5. A wiki
- Last before the release, so it's split from a README that has stopped
  changing.

## 6. URL and ytdl sources [?]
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
