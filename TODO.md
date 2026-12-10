# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. User translations
- `~~/script-opts/tachytome/lang/<code>.lua` adds and overrides keys on top
  of the script's `lang/<code>.lua`, so they survive updates.
- Loose `.eff`, `.res` and `.trk` files translate through `@key` labels
  read from there.
- Inline `[code]` blocks and `label [code]` lines stay only if keeping
  them is small, undocumented, with no promise to support them later.

## 2. Packs
- `~~/script-opts/tachytome/packs/<pack>/` holds one pack, e.g. a cloned
  repo or a submodule, with any kind of files, `.eff`, `.res`, `.trk`,
  `.menu`, and its own `lang/<code>.lua` for its `@key` labels.
- Loose files stay in the base dir as now, no per-kind subdirs.
- Packs show per pack in the Preset Manager and the lists.
- A pack can name the lowest Tachytome version it works with.

## 3. Builtins as a pack
- Tachytome's own effects and presets become a pack instead of always
  existing, the `default/name=on/off` states go away.
- The installer offers it, the 3.0.0 migration installs it for existing
  users so chains and menus using `fade` and the like keep working.
- Moving it to its own repo waits until the pack system is done.

## 4. Installing packs
- From a repo by git clone or submodule when git is there, from an
  archive otherwise, the same way the updater gets Tachytome.
- From the UI and the installer, the updater updates packs too.

## 5. Translation mode
- While on, every key drawn is recorded, so it lists what's on the current
  screen, English on the left, the translation on the right, Enter edits.
- Writes to the user `lang/` dir, or the pack's `lang/` for pack strings,
  never the script's, with a way to export it for contributing.
- Warns when a translation drops a `{placeholder}`.

## 6. Later features
- Customizing more of the UI than menus, e.g. lists and dialogs.
- The installer configures some things, e.g. the menu, minimal, standard
  or advanced.

## 7. Sharing
- Sharing settings as a code with the version in it, maybe through a small
  server. A config, as applied from Presets, is the natural unit to share.

## 8. A wiki
- Last before the release, so it's split from a README that has stopped
  changing.

## 9. URL and ytdl sources [?]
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
