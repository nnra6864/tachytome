# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## 2. Only what the devices can do
- Talk about it with the maintainer before building.
- With only the PC on it offers its Nvidia encoders, with only the laptop on
  none of them, a farm has those of all its machines.
- Says when a render waits for a device that can do it, and for which.
- The daemon knows all of it already, what is there and the open questions are
  in the TODO of `tachytome-cli` under "What devices can do".
- Cut-outs need FFmpeg 5.0 for the `drop` of `noise` wherever packets are
  copied. The daemon only asks for `setts`, so a device with FFmpeg 4.4,
  e.g. Ubuntu 22.04, gets such renders and would fail, never tried. It needs a
  feature of its own in the daemon and in `needs` in `src/daemon_jobs.lua`.

## 3. The daemon does everything
- The daemon can do all that Tachytome in mpv can, mpv is only the nice UI for
  it.
- First, finishing a render. Now one that's done with no mpv open stays a hidden
  `.tachytome_tmp_` file until the next mpv renames it, trashes the source
  or its clips, and counts the stats, so it looks like it crashed. The daemon
  does all that as soon as it's done, as `src/render.lua` does now.
- Then the rest: starting renders from files, marks, options, presets and
  effects, cut-outs, joining, downloads, cutting what's sent to devices, also
  from the command line.
- "Finishing" in `doc/DESIGN.md` of `tachytome-cli` says the daemon never
  trashes, renames or counts stats, that changes first.
- `[?]` A source that's still playing is trashed when it's left. Does the
  daemon ask the open mpvs, or do they tell it?
- `[?]` Without the daemon installed: mpv keeps its own renderer, or the daemon
  becomes required.
- `[?]` Where the logic lives: written again in Zig, or the Lua one run
  without a window.

## 4. Test for real
- Never tried: `ufw` and `firewalld` through the question in
  `tachytome remote on` and `pair`, Windows and macOS, the daemon started at
  login, GitLab.
- On Windows, by hand: `tachytome` in a shell opens its panel in its own
  window, the arrows, `q` and Ctrl+C work there, the installer and autostart
  open none. `p` pauses there.
- A [farm](wiki/en/devices.md#render-farm) and `tachytome pause` between real
  machines, tests only had them on one, also with its
  [containers](wiki/en/devices.md#containers).
- An Nvidia card in a container.

## 5. Rewrite AGENTS.md
- Right before 3.0.0, once people tested it and the icon is made. The
  maintainer starts it.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.
- Testing: `FFMPEG=1` also renders generated clips with real ffmpeg,
  `SHARD=1/4` runs a quarter of the tests.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## 6. Animations in the wiki
- Right before 3.0.0, one for each confusing feature, like joining.

## 7. Release 3.0.0
- Release notes are written last, things may still change until then, the
  update dialog points to them.
- `tachytome-cli` 3.0.0 first, it's 0.0.x until then, so the installers have
  a daemon to download.
- `version` in its `build.zig.zon` and the tag must match, the maintainer
  pushes both, a plain `git push` leaves the tag behind.
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals, now `files` and `urls`, old ones are read as those.
- Push `tachytome-wiki` first, until then the live site shows Serbian Latin,
  `/sr-Latn/`, in English. The 3.0.0 tag triggers the wiki build on its own,
  Forgejo skips `paths:` for tags.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.

### Joining other clips
- Clips from two recorders, or encoded again, have no packets in common. Match
  the audio first, then the frames around it.
- Different formats, they need encoding to join.

### Lossless and accurate cuts together
- Encode only from the mark to the next keyframe, copy the rest.
- The encoded part must match the codec and headers of the rest, for every
  encoder, or players break at the seam. Joins don't need it, replays start
  on a keyframe.
