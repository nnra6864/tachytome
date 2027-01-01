# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua`, `lang/sr-Latn.lua` and `lang/ru.lua`, then `tools/transliterate.sh`,
option descriptions in every `wiki/<lang>/options.md`.

## 0. Join clips

Replay buffers save the last 2 minutes, so clips overlap. Join them into one
video without the repeated part, then cut that like any other.

`J` in the main menu, agreed with the maintainer, like vim's join. Steps 0.1
to 0.5 are one item each, stop and report after every one.

### Decided
- The join is a real file, a lossless copy made when you confirm, opened in
  mpv like any video. Marks, effects, tracks, keyframes, autocrop, the queue
  and devices then work on it without knowing about joins.
- It's only the input. Renders use your encoder and settings as always, or
  Lossless Cut if that's on, so the video is encoded once at most.
- All joined clips go to the trash after the render, if `trash_source` is on.
- Not an mpv `edl://` timeline: it plays fine, but ffmpeg and ffprobe can't
  read it, and most of `src/` passes the playing path to them.

### Measured on the maintainer's GSR clips, ffmpeg 9.1
- The overlap is the same packets in both files, video and audio. In all 6
  overlapping pairs the next clip started on a keyframe of the one before,
  and everything from there to its end was identical.
- Modified time minus duration is when a clip started, within 0.2 s.
- Hashing 6 s around the expected spot takes 0.1 s, a whole clip up to 1.2 s.
- Joining 5 clips, 600 MB, takes about 1 s.
- A track's audio can sit one packet, 20 ms, off from where the video says.
- Clips without an overlap join losslessly too if their headers match.

### 0.1 Find what overlaps
- New `src/join_match.lua`, the matching pure and tested, `ffprobe` through
  `probe.async`.
- Nearby clips: playlist files whose time range, from modified time minus
  duration to modified time, is within 60 s of the current clip's or of one
  already found, so chains work. Check modified times first, they're free,
  and only ask `ffprobe` for the duration of files that could fit.
- Overlap of A and B, B started later:
  1. Hash the first video packet of B, it's a keyframe:
     `-show_data_hash crc32 -read_intervals %+#1 -show_entries packet=size,data_hash`.
  2. Look for the same size and hash in A, 3 s around the expected spot, then
     in all of A. Copied files lose their times, so then try B before A too.
  3. It only counts if everything in A from there on equals the start of B.
     Still pictures repeat small packets, one match proves nothing.
- Per audio track, find where A's packets equal the start of B's, within
  0.1 s of the video shift. Silent tracks match anywhere, take the closest.
- B completely inside A adds nothing, say so and leave it out.
- Clips can be joined if the video codec, size, pixel format and header
  (`extradata_hash`), and every track's codec, sample rate and channels match.

### 0.2 Write the join
- New `src/join.lua`, files go in a `joins` folder next to `downloads` in the
  state dir, with the first clip's extension.
- One ffmpeg run, `-f concat -safe 0 -i list -map 0 -c copy`. In the list
  every clip with an overlap after it gets `duration <video shift>`.
- **Don't use `outpoint`**, it ends a clip when any track gets there and lost
  up to 4 video frames at 2 of 4 seams.
- Drop the repeated packets by number instead, per track:
  `-bsf:<stream> noise=amount=0:drop='between(n\,2880\,14609)+...'`.
  `n` counts the packets of that track over all clips.
- Where a track's audio shift differs from the video's, move that clip's
  packets with `setts` after `noise`, so there's no gap or repeat:
  `setts=pts='PTS+between(N\,6299\,7599)*-20':dts='DTS+...'`. `N` counts after
  the drop. Shifts are in the track's time base, 1 ms in mkv, not in mp4.
  They add up over clips, but always to one packet at most.
- "DTS out of order" warnings come from the dropped packets, they're fine.
- Check what happens when an older ffmpeg has no `drop` in `noise`.
- Fail with a clear message when the disk is full, and delete the partial file.
- Test with real ffmpeg (`FFMPEG=1`): cut two overlapping clips out of one
  generated video with `-c copy`, join them, and compare every frame and the
  decoded audio with the original. Also mp4, 3 clips, and no overlap.

### 0.3 The `J` list
- Playlist clips by start time. Ones that overlap with the current clip's
  chain are ticked, nearby ones without an overlap are listed but not ticked,
  then the rest of the playlist.
- Every row says how it connects to the ticked one above: "1:38 overlap",
  "14 s apart", "inside the one above" or "different format". It opens right
  away, rows fill in as matches come in.
- Enter and `Tab` toggle, `J`/`K` move, `o` joins and opens, Esc goes back.
- Ticked clips that don't overlap are connected end to start. Different
  formats can't be ticked, pressing it says why.
- Nothing ticked besides the current clip, `o` says so on the OSD.
- Seams are chapters in the joined file, so mpv's chapter keys jump to them.
- Name, output folder and `creation_time` come from the first clip, not from
  the file in `joins`. See `paths.title`, `paths.source_dir` and
  `probe.get_creation_time` in `src/queue.lua`.

### 0.4 The next file
- Option `join_next`, where next goes from a join: `after` (default), the file
  after the last joined clip, or `clip`, the next joined clip. With `after`
  and nothing there it's the next joined clip too.
- No key overrides, only put the join in the right place in the playlist:
  right after the last joined clip, or right after the current one. Append and
  `playlist-move`, like `queue_edit.start`.

### 0.5 Trash, stats and cleanup
- Jobs keep `joined`, the list of clips with their sizes and durations, in
  `setting_keys`, so queue editing, retries, recovery and the daemon have it.
- Trash, `src/trash.lua`: a render asks for every clip in `joined`.
  `M.users` and the daemon's count must see clips inside other jobs' `joined`,
  so none goes while a queued render still uses it, by itself or in a join.
  While the join is playing, its clips count as playing.
- `d` in the menu on a join trashes all its clips.
- Stats: input size and time are the sums of the clips, overlap included,
  that's what was on the disk. `kept` in `src/stats.lua` is per file, so split
  the output between the clips by size, the parts must add up to the total.
- A joined file is deleted when it's not playing and no render needs it, also
  from a crashed mpv, like `M.clean` in `src/ytdl.lua`. Leaving it also takes
  it out of the playlist, `J` makes it again.
- Test: two cuts queued from one join, one clip also queued alone, the clips
  go only after the last one.

### Every step
- The [checklist](AGENTS.md), `wiki/en/join.md` from step 0.3 on.
- Real clips to try it on are in `~/Videos/GSR`, read only. The 5 in `VAC`
  from 05-05-04 to 05-07-36 (skip the mp4) join at 24, 86, 126 and 152 s.

## 1. Cut out parts

Leave parts out of a render, as many as you want, on any video. Also tidies
the seam between joined clips that don't overlap. Nothing here is tried yet,
test the render part with real ffmpeg before building the keys.

### Keys
- `x` in the main menu cuts out what's between mark in and out, like vim's
  delete. The marks go back to the whole video, so cut out first, then mark
  what to render.
- With nothing marked `x` says so on the OSD, it can't cut out everything.
- Cut-outs that touch or overlap become one.
- `X` opens the list of cut-outs, with the cursor on the one nearest to the
  playhead, so `X`, Enter brings that one back. Without any it says so.
- In the list, a row is start, end and length. Enter and `Tab` toggle it, off
  means the part is back in the video, `d` deletes it, Esc goes back.

### Playback and render
- Playback skips cut-outs that are on. Seeking into one still works, to see
  what's in there, playing on from inside doesn't skip the rest of it.
- Each one is a chapter, so mpv's chapter keys jump to them.
- Only the parts of cut-outs between mark in and out matter for a render.
- Every kept track is cut at the same times, audio must stay in sync after
  many cut-outs.
- Effect times, the render's progress, stats and the output length go by the
  video without the cut-outs.
- Lossless Cut: the part after a cut-out can only start on a keyframe, so it
  starts on the one before, like mark in does now. Some of the cut-out stays,
  the list shows the real end.
- If that keyframe is at or before the start of the cut-out, there's nothing
  to leave out: copy straight through as if it wasn't there, no seam and no
  repeated frames. The list says it's too short for Lossless Cut, it stays
  there and works again with Lossless Cut off. Test this one.
- Jobs keep them in `setting_keys`, so queue editing, retries, recovery and
  devices have them. They reset with the marks when another file loads.

## 2. Only what the devices can do
- Talk about it with the maintainer before building.
- With only the PC on it offers its Nvidia encoders, with only the laptop on
  none of them, a farm has those of all its machines.
- Says when a render waits for a device that can do it, and for which.
- The daemon knows all of it already, what is there and the open questions are
  in the TODO of `tachytome-cli` under "What devices can do".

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
  `SHARD=1/4` runs a quarter of the tests.
- Lua must run on 5.1, 5.2 and LuaJIT, mpv builds use any of them.

## 5. Release 3.0.0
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
