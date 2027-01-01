# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## 2. The daemon as an engine
- The daemon can do all a render needs, so any player can use it, e.g. a VLC
  port, or your own UI. The player sends the file, the marks and the options
  when you press Enter, marks stay in the player, it knows the time.
- Tachytome in mpv keeps working fully without the daemon, with its own
  renderer, and always comes with everything it needs.
- The logic isn't written twice, a small Lua inside the daemon runs the files
  from `src/` that don't need mpv.
- Each is its own step, "The engine" in `TODO.md` of `tachytome-cli` has the
  daemon's side:
  1. Splitting what builds a render from what asks mpv, in `src/queue.lua`,
     `src/ffmpeg.lua` and what they use, so the daemon can run it.
  2. A render from a file, marks and options, with the presets, effects and
     configs of Tachytome.
  3. Cutting what's sent to devices.
  4. Cut-outs and joining.
  5. Downloads.
  6. The text a UI needs: names, descriptions and values of options, estimates,
     why something can't be rendered.
  7. `tachytome render` and a wiki page on making your own UI.

## 3. Test for real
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

## 4. Rewrite AGENTS.md
- Right before 3.0.0, once people tested it and the icon is made. The
  maintainer starts it.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.
- Testing: `FFMPEG=1` also renders generated clips with real ffmpeg,
  `SHARD=1/8` runs an eighth of one slow file's tests, e.g. `migrations`, other
  files need all of theirs.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## 5. Animations in the wiki
- Right before 3.0.0, one for each confusing feature, like joining.

## 6. Release 3.0.0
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
