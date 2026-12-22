# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## Before bumping the version
- Release `tachytome-cli` 3.0.0 first, it's 0.0.x until then, so the
  installers have a daemon to download.
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`, and renders split into `local` and
  `remote` totals, now `files` and `urls`, old ones are read as those.
- Check that pushing the 3.0.0 tag triggers the wiki build:
  `.forgejo/workflows/wiki.yaml` has `tags: ["*"]` and a `paths:` filter,
  a tag push may not count as changing those paths.
- The wiki site builds `wiki/sr/` (Cyrillic) and the new `wiki/sr-Latn/`,
  its language switcher may need both names.

## Bugs found while building the cut only extract
Not ordered, pick them up between items.
- An mp4 with `mov_text` subtitles fails to render to mkv, "Subtitle codec
  mov_text is not supported", they need converting like other containers do.
- AAC copied from an mp4 into mkv, cut mid-file, gets a 21 ms priming
  delay, the first 21 ms of audio is skipped on playback.
- Probed keyframe times are absolute, marks relative to the start, so on a
  source whose start time isn't 0 accurate and lossless seeks are off by it.
- Extracts refuse VFR (`extract_frame_rate`), the frame loss blamed on it
  was ffmpeg's `-fps_mode auto` in encodes, fixed. Check extracts keep VFR
  and allow it.
- On VFR sources progress counts frames at the guessed rate, so it sits at
  99% for the faster part.

## 1. Keep the source's frame timing
- Only add `fps=` when FPS is set, phone VFR stays VFR.
- Keyframes, effects and progress keep using the average FPS.

## 2. Warn when HDR10+ is lost
- Probe the first frame for HDR10+ side data.
- Encoders say if they keep it, only libaom does through ffmpeg,
  tested on ffmpeg 9.1: SVT-AV1, x265 and NVENC drop it.
- List it in the lossy changes dialog.

## 3. libaom AV1 encoder
- Keeps HDR10+ per frame, slower than SVT-AV1, which stays the default.
- [?] Defaults: `cpu-used`, CRF, `row-mt` and tiles.
- H265 HDR10+ via `hdr10plus-tool` is left to contributors.

## 4. Offer libaom for HDR10+ files
- In the lossy changes dialog when queueing, choices:
  1. Switch to libaom, like picking it in Encoder: recommended quality
     and preset, nothing queued, the dialog doesn't come back.
  2. Render with libaom defaults, this render only, settings untouched.
  3. Render without HDR10+, today's "queue anyway".
  4. Cancel.
- Details list HDR10+ and the libaom values, e.g. `CRF 30, cpu-used 4`.
- 1 and 2 only when a build with libaom loses nothing else and works,
  checked on the machine that renders, remote included.
- Renders queued for later offer only 2, 3 and 4.

## 5. Render through the daemon
- `tachytome-cli` (`~/Projects/nnra6864/tachytome-cli`) is a layer on
  top, its `doc/DESIGN.md` is the contract. Without it Tachytome renders
  as now, and its own renderer keeps getting features.
- Looks for `bin/tachytome[.exe]` in Tachytome's folder, then `PATH`.
  Found and no daemon running, starts `tachytome --exit-when-idle`
  detached.
- With a daemon, jobs go to its one queue, Lua still builds `args` with
  `{input}`, `{output}`, `{headers}` and `needs`, and keeps `settings`
  in the job.
- Queue Manager, the progress OSD, pause, cancel, edit (`hold`,
  `replace`), move and retry work on the daemon's queue, from any mpv.
- Finishing a `done` job (rename, trash, stats, stats screen) by
  `claim` and `ack`, the owner first.
- Leftover `queue-<pid>.json` files are handed to the daemon instead of
  the recovery prompts.

### Item 5 follow-ups
- Cancelling a daemon job leaves a downloaded input behind, release it
  once no daemon job uses it.
- Queue Manager on the daemon's queue only ran in the stubbed suite, try
  it live: two mpvs, reorder, edit, cancel, retry, close one mid render.

## 6. Cut only sources
- Extract the cut with stream copy before rendering it elsewhere, from
  the keyframe before the coarse `-ss` to past `mark_out`, every stream,
  attachments included, timestamps kept, so the render args work on it
  unchanged.
- Pure function from the render settings to the extract args, tested.
- `FFMPEG=1` test: decoded frames (`-f framemd5`) and audio samples of a
  render from the extract match a render from the source, for an mkv
  H264, a phone VFR mp4 HEVC with audio, and one with subtitles.
- Only used by devices, local renders read the source as now.

## 7. Devices list
- Kept in `device_list.json` in the state dir, per machine like the
  pairings and the remote switch. Each has a name, addresses and on or
  off, order is who gets the next job when several are free.
  `local` can be turned off, e.g. to game.
- Several addresses per device, e.g. LAN and NetBird, the first that
  answers is used. The daemon takes them as `addresses` in `devices`.
- A screen like Configs: toggle, move, rename, delete, add with a
  default name, pair, each row shows offline, idle, busy or unpaired,
  and its encoders, shows this machine's pairing code. Opens from
  Settings like Configs.
- Pairing a name that's already paired asks to overwrite, rename or
  cancel, never overwrites silently. Not urgent.
- `device_grace=60` seconds a dropped device keeps its job,
  `device_unreachable=next|stop`: warn and use the next device, or warn
  and pause the queue.
- Without the daemon the list says so, and only `local` renders.
- Stats `local`/`remote` renders become `files`/`urls`, "remote" never
  means two things.

## 9. Daemon in the installers
- The installer asks where the daemon goes: for the user, for the system
  or not at all. It's the `tachytome-cli` release binary for the OS and CPU.
  The newest release with Tachytome's own major version, 0.0.x until 3.0.0, `tachytome-<os>-<arch>`,
  checked against its `SHA256SUMS`.
- Tachytome and the daemon both come from the server picked in the
  installer, `github.com` by default, nothing is tied to one server:
  - Server takes a host, `host/user` or a repo URL, the user is `nnra6864`
    when left out. `host/user` doesn't work yet.
  - The daemon is `tachytome-cli` of the same server and user.
  - Installing without git uses that server too, now it's always GitHub.
  - Updates and the daemon download in Tachytome use the server it was
    installed from, without git it has to be saved. `forge.lua` has the
    URLs of each kind of server.
- For the user is preselected, it needs no sudo. Not at all stays, for a
  self contained install that renders like before.
- For the user is `~/.local/bin`, no sudo. It isn't in `PATH` everywhere, so
  Tachytome also looks there itself, and the installer says how to add it.
- Only the system one and the firewall rule use sudo. The whole install works
  without it, dependencies are skippable or already there.
- Without it, Tachytome offers the download like other dependencies
  (`deps.lua`).
- Opt in: start it with the system, only needed to render for other
  machines. Startup folder shortcut on Windows, LaunchAgent on macOS,
  systemd user service on Linux, XDG autostart without systemd, else
  print the command.

## 10. Post-install experience
- Polish before 3.0.0, after the daemon is in the installers.
- An older install just works after an update: what's missing is offered
  when it's first needed, like FFmpeg now, e.g. the daemon in Devices.
- The firewall rule is offered in the terminal too, by `tachytome remote on`
  and `tachytome pair`, with the same Don't ask again. The rule and its
  `firewall` record are in `src/firewall.lua`, the CLI needs the same ones.
- A machine with remote on but no rule gets asked too, not only when `R`
  turns it on.

## 11. Rewrite AGENTS.md
- Last, the maintainer starts it.
- "No comments in code" becomes: sparingly, for what's hard to follow,
  edge cases and specific bug workarounds.
- Testing: `FFMPEG=1 luajit tests/run.lua` also renders a generated clip
  with real ffmpeg.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## Maybe later

### Sharing server
- Config codes pasted by hand cover sharing for now.

### UI customization
- Customizing more of the UI than menus, e.g. lists and dialogs.
- Only if someone asks, e.g. for layout-specific keys or packs restyling
  the whole UI, their keys are modal and follow conventions, and styling
  is already global.
