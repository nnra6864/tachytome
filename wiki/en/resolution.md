# Resolution

Scales, crops and pads the output.<br>
`v-r` in the menu opens the Resolution list, the chain you start with is the `resolution` option.

- It's applied while Resolution is on, `resolution_enabled`, which stays on across files.
- It's off with Lossless Cut, turning either on turns the other off.
- It runs before the [effects](effects.md).

## Resolution List

| Key                              | Does                                                                 |
|----------------------------------|----------------------------------------------------------------------|
| `Tab`                            | Turns Resolution on or off.                                          |
| `Enter`                          | Types the chain, opens Presets or replaces the layer.                |
| `a`                              | Adds layers after the selected one, or at the end.                   |
| `p`                              | Opens [Presets](#presets).                                           |
| `s`                              | [Saves](preset-manager.md#saving) the chain as a preset.             |
| `m`                              | Picks the layer's mode, Default follows `resolution_mode`.           |
| `S`                              | Picks the layer's scaler, Default follows `scaler_down`/`scaler_up`. |
| `d`                              | Deletes the layer.                                                   |
| `x`                              | Expands a preset into its layers.                                    |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves the layer.                                                     |

- The title shows the source and output size.
- Hovering a layer previews it, e.g. `After 0.5x: 1920x1080 -> 960x540`.<br>
  `layer_preview=no` shows each layer's from and to next to it instead.
- Modes and scalers set on a layer are highlighted, `-` means they don't apply.
- The Chain row is the whole chain as one line.
- Inputs show the size as you type, take several layers at once, e.g. `5:4 crop 0.5x`, and keep a history.
- Setting a chain or a preset turns Resolution on.

## Chain

Layers are applied in order, each size starts a new one, a mode or scaler after it applies to it.

| Layer         | Does                                                 |
|---------------|------------------------------------------------------|
| `0.5x`, `50%` | Multiplies, keeps the aspect.                        |
| `1920x1080`   | Box, the mode decides how the frame gets in.         |
| `1280w`       | Width, keeps the aspect.                             |
| `720h`        | Height, keeps the aspect.                            |
| `720p`        | Short side, keeps the aspect, so vertical works too. |
| `4:3`         | Aspect, the mode decides the box.                    |
| `auto`        | Crops black bars, see [Auto Crop](#auto-crop).       |
| `halfres`     | A [preset](#presets), its layers run in place.       |

| Mode      | Does                                                                 |
|-----------|----------------------------------------------------------------------|
| `fit`     | Fits inside, pads the rest with `pad_color`. Default.                |
| `cover`   | Covers it, crops the overflow from the center.                       |
| `stretch` | Exact size, ignores the aspect.                                      |
| `crop`    | Cuts the center out without scaling, can't be bigger than the frame. |

- Modes only matter for boxes and aspects, layers without one use `resolution_mode`.
- An aspect is the largest box inside the frame for `cover` and `crop`, the smallest around it for `fit`, and keeps the height for `stretch`.
- Scalers: `lanczos`, `spline`, `bicubic`, `area`, `bilinear`, `neighbor`, `fast_bilinear`, `bicublin`, `gauss`, `sinc`.<br>
  Layers without one use `scaler_down` when shrinking and `scaler_up` when growing, both `lanczos`.
- Sizes are rounded to even numbers, `av1` and `nv_h264` keep odd ones.

## Examples

| Chain             | 1920x1080 source becomes                                          |
|-------------------|-------------------------------------------------------------------|
| `0.5x`            | 960x540                                                           |
| `720p`            | 1280x720                                                          |
| `1080x1920 cover` | Vertical 1080x1920, sides cut off.                                |
| `1080x1920`       | Vertical 1080x1920, the whole frame with bars.                    |
| `4:3 stretch`     | 1440x1080, squeezed.                                              |
| `200% neighbor`   | 3840x2160, hard pixel edges.                                      |
| `5:4 crop 0.5x`   | Side bars cut off a stretched 5:4 game, halved, 675x540 with av1. |
| `auto 720p`       | Black bars gone, then 720p.                                       |

> [!TIP]
> Recorded a 1280x1024 game stretched to 2560x1440?<br>
> `1280x1024 stretch` gives back the native frame, `1024p` keeps it looking like it did on screen.<br>
> `auto` won't help, there are no bars, the game covers the whole frame.

## Auto Crop

`auto` finds black bars with ffmpeg's `cropdetect` and cuts them off, e.g. a 4:3 game with side bars or a letterboxed movie.

- Samples 8 spots over the cut range and keeps the box that fits them all, a dark scene can't cut into the picture.
- Ignores fully black moments, like fades, and bars under 0.5% of the frame.
- Detects as soon as Resolution is on, the layer shows `detecting...`, then the size or `no bars`.
- Results are kept per file and cut range, moving a mark detects again, so does turning Resolution off and on.
- Renders wait for a running detection.
- Put it first, it measures the source, modes and scalers don't apply to it.

## Presets

Named chains in `.res` files, one per line:
```
fhd      = 1080p
vertical = 1080x1920 cover
cs       = 1280x1024 stretch
disabled 4k = 2160p
```

- Use them anywhere in a chain, e.g. `cs 0.5x`, they can use other presets.
- A mode or scaler after a preset applies to all its layers, e.g. `vertical fit`.
- Names can't hold spaces, `=` or `/`, or be a size, mode or scaler.
- `p` in the list shows them with the size each gives, Enter adds one after the selected layer.
- Files, `disabled`, `file/name` and descriptions work like every other preset, see [Preset Manager](preset-manager.md#preset-files).

The [`tachytome` pack](packs.md) comes with `autocrop`, `midres` and `halfres`, plus disabled `hd` to `8k`, `vertical` and `cs` to turn on.
