# Options

Every option, its type and default.<br>
Set them in the [Config Editor](settings.md#config-editor) or a [config](config.md), e.g. `quality=40`.

## General

See [Translations](translations.md) and [Upgrading](upgrading.md#update).

| Option         | Description                                                                                                      | Type   | Default  |
|----------------|------------------------------------------------------------------------------------------------------------------|--------|----------|
| `language`     | auto follows the system language                                                                                 | string | `auto`   |
| `version`      | Version Update installs<br>`latest` the latest release<br>`master` a branch<br>`2.1` the newest matching version | string | `latest` |
| `update_check` | Checks for an update when the menu first opens, shows it once per version                                        | bool   | `no`     |

## Menu

See [Menu](menu.md), [Interface](interface.md) and [Path](path.md#display).

| Option                 | Description                                                                                                                                              | Type                                | Default   |
|------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------|-----------|
| `selected_menu`        | default, simple or one of your .menu files                                                                                                               | string                              | `default` |
| `tips`                 | Descriptions under lists and hints under inputs                                                                                                          | bool                                | `yes`     |
| `key_hints`            | Keys at the bottom of lists, inputs and dialogs                                                                                                          | bool                                | `yes`     |
| `help_viewer`          | Where `?` opens the docs<br>`browser` the wiki online<br>`mpv` the wiki here, offline                                                                    | `browser`, `mpv`                    | `browser` |
| `help_hint`            | The `? help` hint under menus and screens<br>`auto` until you first use `?`<br>`show` always<br>`hide` never                                             | `auto`, `show`, `hide`              | `auto`    |
| `key_repeat_delay`     | Ms a held key waits before repeating                                                                                                                     | int                                 | `250`     |
| `key_repeat_rate`      | Repeats per second, 0 turns it off                                                                                                                       | int                                 | `25`      |
| `layer_preview`        | Previews the hovered layer in Resolution and Tracks<br>`on` the title shows the result after it<br>`off` each layer shows its own                        | bool                                | `yes`     |
| `menu_path_separator`  | Between submenus in titles, e.g. Tac/Video                                                                                                               | string                              | `/`       |
| `menu_path_display`    | How titles show where you are<br>`full` Tachytome/Video<br>`short` Tac/Video<br>`last` Video                                                             | `full`, `short`, `last`             | `short`   |
| `menu_path_dir_length` | Letters short titles keep per part                                                                                                                       | int                                 | `3`       |
| `file_path_display`    | How file paths are shown<br>`absolute` /home/me/Videos/clips/test.mkv<br>`full` ~/Videos/clips/test.mkv<br>`short` ~/Vid/cli/test.mkv<br>`last` test.mkv | `absolute`, `full`, `short`, `last` | `short`   |
| `file_path_dir_length` | Letters short paths keep per folder                                                                                                                      | int                                 | `3`       |

## Output

See [Path](path.md) and [Containers](containers.md).

| Option              | Description                                                                                                                                                        | Type            | Default              |
|---------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------|----------------------|
| `output_dir`        | Dir renders go to, empty uses the source's                                                                                                                         | path            | `~/Videos/tachytome` |
| `container`         | Output format, empty uses the source's<br>Tracks it can't hold are converted or dropped after asking<br>mka, opus, ogg, m4a, mp3, aac, flac and wav are audio only | string          | `mkv`                |
| `suffix`            | Added to the default name so it doesn't overwrite the source                                                                                                       | string          | ` Remuxed`           |
| `trash_source`      | Trashes the source once its renders finish                                                                                                                         | bool            | `yes`                |
| `join_next`         | Where next goes from a [joined](join.md) video<br>`after` the file after its clips, its next clip if there's none<br>`clip` its next clip                          | `after`, `clip` | `after`              |
| `space_replacement` | Replaces spaces in output names, empty removes them                                                                                                                | string          | `_`                  |

## Video

See [Video and Audio](video-audio.md).

| Option              | Description                                                                                                                           | Type                               | Default |
|---------------------|---------------------------------------------------------------------------------------------------------------------------------------|------------------------------------|---------|
| `video_encoder`     | nv_, amd_ and intel_ run on the GPU, faster but larger files                                                                          | [encoder](video-audio.md#encoders) | `av1`   |
| `quality`           | Lower is better quality and a larger file                                                                                             | int                                | `35`    |
| `fps`               | FPS of renders, empty keeps the source's, variable stays variable                                                                     | float                              |         |
| `preset`            | More effort gives a smaller file at the same quality                                                                                  | string                             | `4`     |
| `lossless_cut`      | Cuts without re-encoding, instant but larger files<br>Turns off Accurate Cut, Resolution and Effects                                  | bool                               | `no`    |
| `accurate_cut`      | Cuts at the exact frame, not the nearest keyframe                                                                                     | bool                               | `yes`   |
| `keyframe_interval` | Max frames, e.g. 120, or seconds, e.g. 2s, between keyframes<br>Shorter seeks faster but makes larger files, empty matches the source | int or `Ns`                        |         |

## Audio

See [Video and Audio](video-audio.md#audio).

| Option          | Description                                                                        | Type                                                  | Default |
|-----------------|------------------------------------------------------------------------------------|-------------------------------------------------------|---------|
| `audio_encoder` | copy keeps the source audio, the rest re-encode every kept track                   | `copy`, `opus`, `aac`, `mp3`, `flac`, `vorbis`, `pcm` | `copy`  |
| `audio_bitrate` | e.g. 128k, re-encodes every kept track, empty keeps the source's or picks the best | string                                                |         |

## Resolution

See [Resolution](resolution.md).

| Option               | Description                                                                                                                                                                                       | Type                              | Default   |
|----------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------|-----------|
| `resolution_enabled` | Applies the resolution chain to renders                                                                                                                                                           | bool                              | `no`      |
| `resolution`         | Layers applied in order, empty keeps the source<br>A mode or scaler after a size applies to it, e.g. `4:3 crop`                                                                                   | [chain](resolution.md#chain)      |           |
| `resolution_mode`    | Mode for boxes and aspects that don't set one<br>`fit` fits inside, pads the rest<br>`cover` covers, crops the overflow<br>`stretch` ignores the aspect<br>`crop` cuts the center out, no scaling | `fit`, `cover`, `stretch`, `crop` | `fit`     |
| `scaler_down`        | For shrinking, lanczos is the sharpest, area softer                                                                                                                                               | [scaler](resolution.md#chain)     | `lanczos` |
| `scaler_up`          | For growing, neighbor keeps hard pixel edges                                                                                                                                                      | [scaler](resolution.md#chain)     | `lanczos` |
| `pad_color`          | Color of the bars fit adds, e.g. black or 0x202020                                                                                                                                                | ffmpeg color                      | `black`   |

```resolution
0.5x, 50%  multiplier    1920x1080  box, filled by the mode
1280w      width         720h       height
720p       short side    4:3        aspect
auto       crops black bars
halfres    a preset
```

## Tracks

See [Tracks](tracks.md).

| Option        | Description                                                                                                           | Type                     | Default |
|---------------|-----------------------------------------------------------------------------------------------------------------------|--------------------------|---------|
| `tracks`      | Layers applied in order, empty keeps every track<br>Lists are numbers or names, `all`, `none`, `@mixes` or `@sources` | [chain](tracks.md#chain) |         |
| `tracks_type` | Type the Tracks list opens on                                                                                         | `audio`, `video`         | `audio` |

```tracks
keep <list>                 keeps only these
drop <list>                 drops these
mix [list] ["name"] [at N]  adds a mix
rename <track> "name"       sets a title
move <track> at N           moves a track
video <list>                video tracks kept
combined                    a preset
```

## Effects

See [Effects](effects.md).

| Option            | Description                                    | Type | Default |
|-------------------|------------------------------------------------|------|---------|
| `effects_enabled` | Applies the selected effects to renders        | bool | `no`    |
| `effects_presets` | Effects selected on start, e.g. fade,blur_fade | list |         |

## Screenshot

See [Screenshot](screenshot.md).

| Option                          | Description                                                                              | Type                                | Default                           |
|---------------------------------|------------------------------------------------------------------------------------------|-------------------------------------|-----------------------------------|
| `screenshot_save`               | Also saves screenshots, they're always copied                                            | bool                                | `no`                              |
| `screenshot_dir`                | Dir screenshots go to, empty uses Output Dir                                             | path                                |                                   |
| `screenshot_format`             | Format screenshots are copied and saved in                                               | `png`, `jpg`, `webp`, `jxl`, `avif` | `png`                             |
| `screenshot_subtitles`          | Includes the subtitles                                                                   | bool                                | `yes`                             |
| `screenshot_tag_colorspace`     | Tags the video's colorspace, off converts to sRGB                                        | bool                                | `yes`                             |
| `screenshot_high_bit_depth`     | Keeps the source's bit depth, 10-bit can give huge PNGs                                  | bool                                | `yes`                             |
| `screenshot_jpeg_quality`       | 0 to 100, higher is better                                                               | int                                 | `90`                              |
| `screenshot_jpeg_source_chroma` | Keeps the video's chroma subsampling                                                     | bool                                | `yes`                             |
| `screenshot_png_compression`    | 0 to 9, higher is smaller and slower, always lossless                                    | int                                 | `7`                               |
| `screenshot_png_filter`         | 0 none, 1 sub, 2 up, 3 average, 4 Paeth, 5 mixed, best for most                          | int                                 | `5`                               |
| `screenshot_webp_lossless`      | Ignores the quality                                                                      | bool                                | `no`                              |
| `screenshot_webp_quality`       | 0 to 100, higher is better                                                               | int                                 | `75`                              |
| `screenshot_webp_compression`   | 0 to 6, higher is smaller and slower                                                     | int                                 | `4`                               |
| `screenshot_jxl_distance`       | 0 to 15, lower is better, 0 lossless, 0.1 visually lossless                              | float                               | `0`                               |
| `screenshot_jxl_effort`         | 1 to 9, higher is smaller and slower                                                     | int                                 | `5`                               |
| `screenshot_avif_encoder`       | e.g. libaom-av1 or libsvtav1                                                             | string                              | `libaom-av1`                      |
| `screenshot_avif_pixfmt`        | e.g. yuv420p, empty picks one close to the source                                        | string                              |                                   |
| `screenshot_avif_opts`          | key=value,..., crf is quality, lower is better<br>The default only works with libaom-av1 | string                              | `usage=allintra,crf=0,cpu-used=8` |
| `screenshot_sw`                 | Renders them in software instead of on the GPU                                           | bool                                | `no`                              |

## Devices

See [Devices](devices.md).

| Option               | Description                                                                                                                       | Type           | Default |
|----------------------|-----------------------------------------------------------------------------------------------------------------------------------|----------------|---------|
| `device_grace`       | Seconds a device that drops keeps its render, then another one gets it                                                            | int            | `60`    |
| `device_unreachable` | What to do when a device that's on can't be reached<br>`next` warns and uses the next one<br>`stop` warns and pauses the queue    | `next`, `stop` | `next`  |

## Stats

See [Stats](stats.md).

| Option                 | Description                                                                                | Type             | Default   |
|------------------------|--------------------------------------------------------------------------------------------|------------------|-----------|
| `show_stats_screen`    | Shows the stats after a render                                                             | bool             | `yes`     |
| `show_stats_terminal`  | Prints the stats after a render                                                            | bool             | `yes`     |
| `show_stats_with_menu` | Shows the stats overlay with the menu                                                      | bool             | `no`      |
| `stats_osd_time`       | Seconds the stats stay up                                                                  | float            | `8`       |
| `stats_scope`          | What the stats overlay counts<br>`trashed` sources Tachytome trashed<br>`all` every render | `trashed`, `all` | `trashed` |

## Text

| Option            | Description                                 | Type   | Default    |
|-------------------|---------------------------------------------|--------|------------|
| `font`            | Keep it monospace, empty picks the system's | string |            |
| `font_size`       | Size of the text                            | int    | `18`       |
| `small_font_size` | Size of hints and descriptions              | int    | `16`       |
| `glow_size`       | Glow around the text, 0 turns it off        | float  | `2.5`      |
| `glow_blur`       | 0 hard edges to 1 fully blurred             | float  | `0.5`      |
| `glow_color`      | RRGGBB or RRGGBBAA                          | color  | `000000FF` |

## Colors

| Option           | Description                            | Type   | Default  |
|------------------|----------------------------------------|--------|----------|
| `text_color`     | Color of the text                      | color  | `c3e6ed` |
| `dim_text_color` | Hints, descriptions and current values | color  | `a3c5cc` |
| `value_color`    | Values, e.g. 30                        | color  | `51a6b8` |
| `on_text`        | Next to toggles and selected items     | string | `🞜`      |
| `on_color`       | Color of on                            | color  | `5eb97e` |
| `off_text`       | Text for off                           | string | `🞖`      |
| `off_color`      | Color of off                           | color  | `ba5b64` |
| `warning_color`  | Config mistakes under the menu         | color  | `98b95d` |
| `error_color`    | Color of errors                        | color  | `ba5b64` |
| `flash_color`    | Color a triggered item flashes         | color  | `4eb0b5` |

## Input Cursor

See [Interface](interface.md#inputs).

| Option              | Description                                                                                           | Type                        | Default    |
|---------------------|-------------------------------------------------------------------------------------------------------|-----------------------------|------------|
| `cursor_style`      | Shape of the input cursor<br>`bar` thin line<br>`underline` line under<br>`block` fills the character | `bar`, `underline`, `block` | `bar`      |
| `cursor_color`      | Empty uses the value color                                                                            | color                       | `c3e6ed`   |
| `cursor_glow_size`  | 0 turns it off                                                                                        | float                       | `1.5`      |
| `cursor_glow_blur`  | 0 hard edges to 1 fully blurred                                                                       | float                       | `0.5`      |
| `cursor_glow_color` | Color of the cursor glow                                                                              | color                       | `000000FF` |
| `cursor_text_color` | Character under the block cursor, empty inverts                                                       | color                       |            |

## Animations

| Option               | Description                                        | Type                         | Default          |
|----------------------|----------------------------------------------------|------------------------------|------------------|
| `flash_in_duration`  | Seconds a triggered item flashes                   | float                        | `0.1`            |
| `flash_in_easing`    | e.g. ease_out_expo or bezier(0.22, 1, 0.36, 1)     | [easing](effects.md#easings) | `ease_out_expo`  |
| `flash_out_duration` | Seconds it takes to fade back                      | float                        | `0.5`            |
| `flash_out_easing`   | Easing of the fade back                            | [easing](effects.md#easings) | `ease_out_cubic` |
| `start_stagger`      | Seconds between items flashing when the menu opens | float                        | `0.03`           |
| `start_in_duration`  | Flash when the menu opens, -1 uses Flash In        | float                        | `0.25`           |
| `start_in_easing`    | Empty uses Flash In                                | [easing](effects.md#easings) | `ease_out_sine`  |
| `start_out_duration` | Fade back when the menu opens, -1 uses Flash Out   | float                        | `0.75`           |
| `start_out_easing`   | Empty uses Flash Out                               | [easing](effects.md#easings) | `ease_out_cubic` |
