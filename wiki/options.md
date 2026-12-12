# Options

Every option, as listed in the [builtin config](../tachytome.conf), the Config Editor sums each one up.

## General

| Option | Default | Description |
|---|---|---|
| `language` | `auto` | UI language, auto detects the system language on every start.<br>Missing languages and translations fall back to English.<br>`e` in its list types a new code, e.g. `de`, to start a language. |
| `version` | `latest` | Version Update installs.<br>`latest` the release marked Latest, or the highest version tag<br>`master` a branch name follows that branch<br>`2.1` the newest matching version, e.g. 3 for 3.x.x, 1.2.5 for exactly that<br>A git clone uses its remote, otherwise the GitHub repo. |

## Menu

| Option | Default | Description |
|---|---|---|
| `selected_menu` | `default` | Menu to use, default, simple or one of your .menu files. |
| `tips` | `yes` | Shows descriptions under lists, hints under inputs and the configs dir in Settings. |
| `key_hints` | `yes` | Shows the keys at the bottom of lists, inputs and dialogs. |
| `key_repeat_delay` | `250` | Milliseconds a held key waits before repeating in Tachytome. |
| `key_repeat_rate` | `25` | Repeats per second of a held key in Tachytome, 0 turns it off. |
| `layer_preview` | `yes` | Previews the hovered layer in the Resolution and Tracks lists.<br>`on` the title shows the result after the hovered layer<br>`off` every layer shows its own result, e.g. 1920x1080 -> 960x540 |
| `menu_path_separator` | `/` | Separator between submenus in the menu title, e.g. < Tac/Video >. |
| `menu_path_display` | `short` | How headers show where you are.<br>`full` < Tachytome/Video ><br>`short` every part but the last cut short, < Tac/Video ><br>`last` < Video > |
| `menu_path_dir_length` | `3` | Letters short headers keep of each part but the last. |
| `file_path_display` | `short` | How file paths are shown.<br>`absolute` /home/me/Videos/clips/test.mkv<br>`full` ~/Videos/clips/test.mkv<br>`short` every folder cut short, ~/Vid/cli/test.mkv<br>`last` test.mkv |
| `file_path_dir_length` | `3` | Letters short file paths keep of each folder. |

## Output

| Option | Default | Description |
|---|---|---|
| `output_dir` | `~/Videos/tachytome` | Dir renders go to, a typed path is relative to it.<br>Empty uses the source's dir, a path starting with ./ does too, mpv's working dir for a URL. |
| `container` | `mkv` | Output container, mkv supports the most, empty uses the source's.<br>Tracks another container can't hold are converted or left out after asking, video it can't hold stops the render.<br>An extension typed in the path wins for that render, e.g. clip.mp4.<br>mka, opus, ogg, oga, m4a, mp3, aac, flac and wav are audio only.<br>opus, mp3, aac, flac and wav hold one track, the first mix or kept track.<br>With no video kept, the default name uses the track's own format, or mka for several. |
| `suffix` | ` Remuxed` | Added to the default output name next to the source, so it doesn't overwrite it. |
| `trash_source` | `yes` | Moves the source to the trash after a render, never a URL.<br>It waits for the source's other queued renders, then playback moves on to the next file. |
| `space_replacement` | `_` | Replaces spaces in output names, a space keeps them, empty removes them. |

## Video

| Option | Default | Description |
|---|---|---|
| `video_encoder` | `av1` | Video encoder, the nv_, amd_ and intel_ ones run on the GPU.<br>GPU encoders are much faster, the others give smaller files at better quality. |
| `quality` | `35` | Encoder quality, lower is better quality and a larger file. |
| `fps` |  | FPS of renders, empty uses the source's. |
| `preset` | `4` | Compression effort, more effort gives a smaller file at the same quality. |
| `lossless_cut` | `no` | Cuts without re-encoding, instant and untouched, but the files are larger.<br>Turns off Accurate Cut, Resolution and Effects, mixes still get encoded. |
| `accurate_cut` | `yes` | Cuts at the exact frame instead of the nearest keyframe, keep it on.<br>Turns off Lossless Cut. |
| `keyframe_interval` |  | Max distance between keyframes, shorter seeks faster but makes larger files.<br>Frames, e.g. 120, or seconds, e.g. 2s.<br>Empty matches the source, or the encoder's default when the source's is under a second.<br>Lossless Cut ignores it. |

## Audio

| Option | Default | Description |
|---|---|---|
| `audio_encoder` | `copy` | Audio encoder, all but copy re-encode every kept track.<br>copy keeps the source audio, re-encoding with its codec only when needed, e.g. for effects, mixes or a set bitrate.<br>An audio only format that can't hold the codec uses its own, e.g. aac into .opus. |
| `audio_bitrate` |  | Audio bitrate, e.g. 128k, setting it re-encodes every kept track.<br>Empty keeps the source's with the same codec, or uses the best quality:.<br>256k per channel for opus and aac, 320k for mp3, quality 10 for vorbis.<br>flac and pcm ignore it, lossless sources aren't re-encoded just for it. |

## Resolution

| Option | Default | Description |
|---|---|---|
| `resolution_enabled` | `no` | Applies the resolution chain to renders, stays on across files.<br>Turns off Lossless Cut, and Lossless Cut turns it off. |
| `resolution` |  | Resolution chain, layers applied in order before the effects, empty keeps the source.<br>A mode or scaler right after a size or preset applies to it, e.g. 4:3 crop 0.5x.<br>Syntax in [Resolution](resolution.md). |
| `resolution_mode` | `fit` | Mode for layers that don't set one, only boxes and aspects use it.<br>`fit` scales to fit inside, pads with the pad color<br>`cover` scales to cover, crops the overflow from the center<br>`stretch` scales to the exact size, ignoring the aspect<br>`crop` cuts the center out without scaling |
| `scaler_down` | `lanczos` | Scaler for layers that shrink the frame and don't set one.<br>lanczos is the sharpest, area is softer. |
| `scaler_up` | `lanczos` | Scaler for layers that grow the frame and don't set one.<br>neighbor keeps hard pixel edges, e.g. for pixel art. |
| `pad_color` | `black` | Color of the bars fit adds, any ffmpeg color, e.g. black or 0x202020. |

## Tracks

| Option | Default | Description |
|---|---|---|
| `tracks` |  | Tracks chain every file starts with, layers applied in order, empty keeps every track.<br>Lists are track numbers or names, all, none, @mixes or @sources.<br>A - excludes, e.g. all -2, numbers count what the layers before left.<br>e.g. mix keep @mixes mixes every track into one.<br>Syntax in [Tracks](tracks.md). |
| `tracks_type` | `audio` | Track type the Tracks list opens on. |

## Effects

| Option | Default | Description |
|---|---|---|
| `effects_enabled` | `no` | Applies the selected effects to renders, turns off Lossless Cut. |
| `effects_presets` |  | Effects selected on start from the .eff files, comma separated, e.g. fade,blur_fade.<br>file/name picks one from a specific file, e.g. mine/fade. |

## Screenshot

See [Screenshot](screenshot.md).

## Stats

| Option | Default | Description |
|---|---|---|
| `show_stats_screen` | `yes` | Shows the stats screen after a render. |
| `show_stats_terminal` | `yes` | Prints the stats to the terminal after a render. |
| `show_stats_with_menu` | `no` | Shows the stats overlay while the menu is open, Stats in the menu hides it for the session. |
| `stats_osd_time` | `8` | Seconds the stats screen stays up. |
| `stats_scope` | `trashed` | Which renders the stats overlay counts, Render Time always counts every render.<br>`trashed` only sources Tachytome trashed, each counted once with its renders<br>`all` every render, a source cut 3 times counts 3 times, URLs included, they keep their own totals in `stats.json` |

## Text

| Option | Default | Description |
|---|---|---|
| `font` |  | Font for all text, keep it monospace for the menu columns and the input cursor.<br>Empty picks Consolas on Windows, Menlo on macOS, monospace elsewhere. |
| `font_size` | `18` | Font size. |
| `small_font_size` | `16` | Font size of smaller text, e.g. hints and descriptions. |
| `glow_size` | `2.5` | Size of the glow around text, 0 turns it off. |
| `glow_blur` | `0.5` | Blur of the text glow, 0 for hard edges to 1 for fully blurred. |
| `glow_color` | `000000FF` | Color of the text glow, RRGGBB or RRGGBBAA. |

## Colors

| Option | Default | Description |
|---|---|---|
| `text_color` | `B8DEE6` | Color of the text. |
| `dim_text_color` | `8FADB3` | Color of dim text, e.g. hints, descriptions and current values. |
| `value_color` | `369DB2` | Color of values, e.g. 30. |
| `on_text` | `🞜` | Text for on, next to toggles and selected list items. |
| `on_color` | `47B270` | Color of on. |
| `off_text` | `🞖` | Text for off. |
| `off_color` | `B24754` | Color of off. |
| `warning_color` | `8EB247` | Color of warnings, like the config mistakes listed under the menu. |
| `error_color` | `B24754` | Color of errors. |
| `flash_color` | `45CAE5` | Color a triggered item flashes. |

## Input Cursor

| Option | Default | Description |
|---|---|---|
| `cursor_style` | `bar` | Shape of the input cursor.<br>`bar` thin line before the character<br>`underline` line under the character<br>`block` fills the character, redrawn on top in the cursor text color |
| `cursor_color` | `B8DEE6` | Color of the input cursor, empty uses the value color. |
| `cursor_glow_size` | `1.5` | Size of the cursor glow, 0 turns it off. |
| `cursor_glow_blur` | `0.5` | Blur of the cursor glow, 0 for hard edges to 1 for fully blurred. |
| `cursor_glow_color` | `000000FF` | Color of the cursor glow. |
| `cursor_text_color` |  | Color of the character under the block cursor, empty inverts the cursor color. |

## Animations

| Option | Default | Description |
|---|---|---|
| `flash_in_duration` | `0.1` | Seconds a triggered item takes to flash. |
| `flash_in_easing` | `ease_out_expo` | Easing of the flash, a name from easings.net.<br>or a cubic bezier, e.g. bezier(0.22, 1, 0.36, 1). |
| `flash_out_duration` | `0.5` | Seconds a triggered item takes to fade back. |
| `flash_out_easing` | `ease_out_cubic` | Easing of the fade back, like the flash's. |
| `start_stagger` | `0.03` | Seconds between items starting to flash when the menu opens. |
| `start_in_duration` | `0.25` | Seconds of the flash when the menu opens, -1 uses the flash's. |
| `start_in_easing` | `ease_out_sine` | Easing of the flash when the menu opens, empty uses the flash's. |
| `start_out_duration` | `0.75` | Seconds of the fade back when the menu opens, -1 uses the fade back's. |
| `start_out_easing` | `ease_out_cubic` | Easing of the fade back when the menu opens, empty uses the fade back's. |
