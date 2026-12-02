# TODO

Items are ordered for implementation, one at a time. `[?]` marks an open
question that needs an answer before that item starts.

New strings go in every language file, `lang/en.lua` and `lang/sr.lua`.

Items 1-3 are urgent. Items 4-6 come before the restructure (item 7):
they settle how Settings looks and behaves, so the restructure extracts
helpers from finished screens instead of chasing moving ones. Item 8
comes right after it, on the view helper and preset store factory it
brings, items 9-11 lean on the one job record and the probe split.

## Before bumping the version
- `stats.json` went to `"version": 2`, with the old totals kept in a
  `legacy` block and in `stats.v1.json`. Check that naming still fits the
  release it ships in.

## 1. Wrong log order
A render that trashes its source logs the trash before the render start:
```
[tachytome] Render started: Def_kit_wilding_Dust_2_A.mkv
[tachytome] Trashed the source video
```
- Check which order the messages are meant to come in and why they don't,
  `render.lua` shows `render_started`, `trash.lua` shows `trash_done`.

## 2. Confirm discarding the queue
- Check that every way of throwing away queued renders asks first, e.g.
  recovery's Discard. Add a confirm where one is missing.

## 3. Info next to menu items
- Show useful info next to menu items, e.g. the output quality, fps and
  resolution next to Video, and the same kind of thing next to Audio.
- Maybe make what's shown customizable.

## 4. Proper limits on option values
Setting `pad_color=a` gives no warning anywhere: config warnings only
catch unknown keys and wrong types (number, yes/no). Strings aren't
checked, so `pad_color=a` reaches ffmpeg and the render fails.
- `options.valid` covers every option, not just the ranges in
  `options.ranges` and easings:
  - colors: theme colors as hex (`theme` channels), `pad_color` through
    `ffmpeg.color_hex`,
  - fixed sets: `container`, `screenshot_format`, `resolution_mode`,
    scalers, `cursor_style`, `stats_scope`, `selected_menu`, `language`,
  - encoders, quality and preset against the encoder's table,
  - numbers that have a sensible range but no entry yet.
- The Config Editor refuses invalid values with the reason, like typed
  numbers already do.
- Loading a config checks values too: an invalid one is a config warning
  (`notify.config("conf", ...)`, listed under the menu) and the option
  keeps its previous value, like a wrong type does now.

## 5. Reset instead of unset
- Setting a value equal to the one it would inherit drops its line from
  the config, instead of writing it.
- `u`/`U` in the Config Editor become Reset/Reset All, and the "unset"
  wording goes.

## 6. Load order in tachytome.conf
The `configs=` line lives in `user.conf` today and `user` is pinned on
top of Settings, so a config can't load after `user.conf`, and the order
is mixed in with option values. Configs stay flat, none loads another.
- `script-opts/tachytome.conf` holds the setup, just the load order for
  now, in the same `key=value` format, e.g.
  `configs=work,user,!old,stream`. No options go in it.
- Settings owns it: Shift+Up/Down moves any config, `user` included,
  Tab enables, `n` creates. `user` stays always enabled, the menu's
  language, version and selected_menu actions still save to it.
- `configs=` in any config, `user.conf` included, is a config warning.
- The 2.0.0 migration treats `tachytome.conf` as a 1.0.0 config only when
  it has options other than `configs`.
- The 3.0.0 migration moves `user.conf`'s `configs=` line into
  `tachytome.conf`, with `user` where the line sat. When `user.conf` has
  options both above and below the line, it lists them and asks where
  `user` goes.

## 7. Restructure
From the 2026-11-23 audit. The problems are duplication across parallel
modules and state with no single owner, in rough order of payoff:
- **One job record.** The same ~25 fields are copied by hand in
  `actions.start_render`, `render.start`, `queue.build_job`,
  `queue.item_from_job` and `recovery.adopt_orphan_queue`, and they drift
  (`rename_callback` is lost on recovery, `input_size` only flows through
  some). Shape: `job = { settings = {...frozen...}, runtime = {pid, temp,
  args...} }`, serialise `settings` as-is, `build_job(input, output,
  settings)` derives the rest. Do this first.
- **Data-driven encoders.** Encoder knowledge is split across
  `options.encoders`, the if-chain of args in `ffmpeg.lua` (with a second
  quality clamp), `resolution.odd_sizes` and the lang labels. Move args
  into the encoder table, `args = function(q, preset) ... end`, with
  `pix_fmt`, `odd_sizes` and `metadata` as fields, so a new encoder is one
  entry.
- **A view helper for every OSD screen.** `ui_list`, `queue_manager`,
  `ui_effects`, `ui_presets`, `ui_configs`, `ui_settings`,
  `ui_resolution`, `ui_tracks`, `ui_choice`, `ui_input` and `ui_goto` each
  hand-roll the overlay, the list of bindings to remove, `state.ui_owner`,
  cursor, visible rows, search and `teardown`/`cleanup`/`on_close`
  chains. Shape: `view.new{ owner = ..., draw = ... }`, `v:bind(...)`,
  `v:open()`/`v:close()` removing its own bindings, and a view stack
  (`push`/`pop`) replacing the `on_close`/`open_ui` chains.
- **A preset store factory.** `tracks`, `resolution` and `effects` each
  have their own `presets`, `upsert`, `find_preset`, near-identical
  `parse_presets_file`, and `reload`/`all`/`presets()`. Make it
  `preset_files.store{ ext = ..., valid_name = ..., parse_block = ... }`
  returning `reload/all/list/find/labelled`.
- **One file module with atomic writes.** `read_lines`/`write_lines` exist
  in `conf.lua`, both migrations and `file_lines.lua`, with different CRLF
  handling. User files (`user.conf`, `.res/.trk/.eff`, history, stats) are
  written straight onto the target, so a crash mid-write truncates them.
  Write to a tmp file and rename, like `queue.save` does, through
  `file_lines.write`.
- **Split `common.lua`:** `platform.lua` (platform, dirs, ensure_dir,
  trash), `paths.lua` (output resolution, display), `probe.lua` (ffprobe,
  keyframes, creation time, async), `fmt.lua` (bytes, durations).
- **One owner for state.** `state.opts` holds both the loaded config and
  session edits, with parallel copies (`state.resolution`/`opts.resolution`,
  `state.effects_enabled`, `state.tracks`) and some code writing straight
  into `opts`. The lossless/accurate/effects/resolution exclusion rules
  are re-implemented in `actions.toggle_lossless`, `actions.toggle_accurate`,
  `ui_effects.set_enabled`, `ui_resolution.set_enabled`,
  `effects.seed_from_opts` and `resolution.seed`. Shape: `state.config`
  (from files, read-only), `state.session` (overrides), `state.get(key)`
  and `state.set(key, val)` applying the rules in one place.
- **Tests for the pure logic:** `tracks.parse/run/format/toggle/
  rename_text/move_text` round-trips most of all, `resolution.filters`,
  `common.resolve_absolute_path`, `ui_goto` `parse_input`,
  `version.parse/compare`, `conf.parse_file`, and snapshot tests of
  `ffmpeg.build_args` for a matrix of settings. A ~30-line `mp` stub
  (`mp.msg`, `utils.join_path/split_path/file_info`, `get_property`
  returning fixtures) is enough to run them with `luajit tests/run.lua`.
- Keep the migrations' `detect/prepare/plan/apply/skip` pattern. With
  state owned in one place, the menu's `get_val` can become a declarative
  `value = "quality"` for the simple cases.
- Fold the performance fixes into the `common.lua` split, where the
  ffprobe calls end up in one probe module:
  - autocrop runs at most 2-3 ffmpeg decoders at once, waits for marks to
    settle and forgets old results per file,
  - the ffprobes at render start, creation time and stream info, run in
    the background.

## 8. Preset editors [?]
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

## 9. Reorder renders in the Render Queue
- Keys in the Render Queue move the selected queued render up or down,
  e.g. Shift+Up/Down like the Config Manager. The running render stays
  first.
- The new order is saved with the queue, so it survives a restart and
  recovery.

## 10. Edit renders in the Render Queue
- A key in the Render Queue, e.g. `e`, opens the whole Tachytome menu for
  the selected queued or failed render: marks, quality, encoder, effects,
  tracks, path and everything else.
- Confirming puts the edited render back in the queue, failed ones
  included, going through the same losses dialog as a new render.
- The Render Queue also shows each render's progress and an ETA, from the
  `speed=` and `out_time_us` ffmpeg's `-progress` already writes, and a
  render's settings can be viewed.
- Big step, not started. Much easier with the one job record from item 7.

## 11. URL and ytdl sources [?]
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
