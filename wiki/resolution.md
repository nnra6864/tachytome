# Resolution

The `resolution` option sets the chain you start with, layers applied in order, empty keeps the source.<br>
It defaults to `auto` with `resolution_enabled` off, so turning Resolution on crops black bars right away.<br>
Change it on the fly in the [Resolution List](#resolution-list), Video > Resolution.<br>
It's applied while `resolution_enabled` is on, which stays on across files like Effects, and is incompatible with Lossless Cut, turning either on turns the other off.<br>
Each size token starts a new layer, a mode or scaler word right after it applies to that layer.

| Token          | Layer                                               |
|----------------|-----------------------------------------------------|
| `0.5x`, `50%`  | Multiplier, keeps the aspect.                       |
| `1920x1080`    | Box, how the frame gets into it is set by the mode. |
| `1280w`        | Width, keeps the aspect.                            |
| `720h`         | Height, keeps the aspect.                           |
| `720p`         | Short side, keeps the aspect, so vertical works.    |
| `4:3`          | Aspect, keeps the res, the box depends on the mode. |
| `halfres`      | A [preset](#resolution-presets), expands in place.  |
| `auto`         | Crops black bars, see [Auto Crop](#auto-crop).      |

An aspect is the largest box of it inside the frame for `cover` and `crop`, the smallest one around it for `fit`, and keeps the height for `stretch`.

| Mode      | Description                                                                 |
|-----------|-----------------------------------------------------------------------------|
| `fit`     | Scales the frame to fit inside, pads the rest with `pad_color`. Default.    |
| `cover`   | Scales the frame to cover it, crops what's left over from the center.       |
| `stretch` | Scales to the exact size, ignoring the aspect.                              |
| `crop`    | Cuts the center out without scaling, can't be bigger than the frame.        |

Scalers are `lanczos`, `spline`, `bicubic`, `area`, `bilinear`, `neighbor`, `fast_bilinear`, `bicublin`, `gauss` and `sinc`.<br>
Layers without one use `scaler_down` when they shrink the frame and `scaler_up` when they grow it, both `lanczos` by default.<br>
`resolution_mode` sets the mode for layers without one, modes only matter for boxes and aspects.<br>
Sizes are rounded to even numbers for encoders that need it, `av1` and `nv_h264` keep odd sizes, the chain runs before the effects.

| Chain               | 1920x1080 source                                                                  |
|---------------------|-----------------------------------------------------------------------------------|
| `0.5x`              | 960x540.                                                                          |
| `720p`              | 1280x720.                                                                         |
| `5:4 crop 0.5x`     | Cuts the side bars off a stretched 5:4 game, then halves it to 675x540 with av1.  |
| `1080x1920 cover`   | Vertical 1080x1920, cutting the sides off.                                        |
| `1080x1920`         | Vertical 1080x1920, the whole frame with bars above and below.                    |
| `4:3 stretch`       | 1440x1080, squeezed.                                                              |
| `200% neighbor`     | 3840x2160, keeping hard pixel edges.                                              |

Recorders that stretch a lower game res over the whole screen, e.g. 1280x1024 recorded as 2560x1440, are undone with `1280x1024 stretch`, which gives back the native frame.<br>
Use `1024p` instead to keep it looking the way it did on screen.<br>
`auto` doesn't help there, those recordings have no black bars, the game is stretched over the whole frame.

## Resolution List

| Keybind      | Action    | Description                                                              |
|--------------|-----------|--------------------------------------------------------------------------|
| Tab          | Toggle    | Turn Resolution on or off on the toggle row, Enter too.                  |
| Enter        | Edit      | Type the chain, open Presets or replace the selected layer.              |
| a            | Add       | Add layers after the selected one, or at the end.                        |
| p            | Presets   | Open the Presets list from any row.                                      |
| s            | Save      | [Save the chain](preset-manager.md#saving-presets) as a new preset, from any row.         |
| m            | Mode      | Pick the layer's mode from a list, Default follows `resolution_mode`.    |
| S            | Scaler    | Pick the layer's scaler from a list, Default follows the scaler options. |
| d            | Delete    | Delete the layer.                                                        |
| x            | Expand    | Replaces the preset with its own layers.                                 |
| Shift+Up/K   | Move Up   | Move the layer up, before the one above.                                 |
| Shift+Down/J | Move Down | Move the layer down, after the one below.                                |
| Esc          | Close     | Close the list.                                                          |

The title shows the source and output size, the chain's layers are listed under Layers, each with its mode and the scaler it uses.<br>
Hovering a layer previews it, the title shows the size after that layer, e.g. `After 0.5x: 1920x1080 -> 960x540`.<br>
With `layer_preview=no` the title keeps the output size and each layer shows the size it goes from and to instead.<br>
The Chain row, the whole chain as one line, sits under the layers.<br>
Modes and scalers set on the layer are highlighted, the rest come from the defaults, `-` means it doesn't apply.<br>
The Presets row shows the [preset](#resolution-presets) in use, its list shows each preset's chain and the size it gives, numbered and searchable like the other lists.<br>
In it 0-9/Enter adds the preset after the selected layer or at the end, `m` opens the [Preset Manager](preset-manager.md) and `s` [saves the chain](preset-manager.md#saving-presets) as a new preset.<br>
With no presets left the list says so, `m` and `s` still work there.<br>
The inputs show the resulting size while typing and share a history kept across restarts, an input can hold several layers, e.g. `5:4 crop 0.5x`.<br>
Setting a chain or using a preset turns Resolution on, an empty Chain keeps the source.<br>
Layers added with `a`, or from the Presets list, get the cursor.

## Auto Crop

`auto` finds black bars with ffmpeg's `cropdetect` and cuts them off, e.g. a 4:3 game recorded with side bars, or a letterboxed movie.<br>
- It samples 8 spots spread over the cut range, never just its start, and keeps the box that fits all of them, so a dark scene can't cut into the picture.
- Fully black moments, like fades, are ignored.
- Bars thinner than 0.5% of the frame are left alone.
- Detection starts as soon as Resolution is on with `auto` in the chain, the layer shows `detecting...`, then the size or `no bars`, while off it shows `detects when on`.
- Results are kept per file and cut range, moving a mark detects again, and so does turning Resolution off and on, to retry a bad result.
- A render waits for a running detection before it starts.
- Mode and scaler don't apply, put `auto` first, e.g. `auto 720p`, it measures the bars on the source.

## Resolution Presets

Presets are named chains in `.res` files in `mpv/script-opts/tachytome/` and in [packs](packs.md).<br>
Every `.res` file is read in alphabetical order, one preset per line as `name = chain`, `#` starts a comment:
```
fhd      = 1080p
vertical = 1080x1920 cover
cs       = 1280x1024 stretch
disabled 4k = 2160p
```
- A preset name works anywhere in a chain, e.g. `fhd`, `cs 0.5x` or `vertical`, and can use other presets.
- A mode or scaler right after a preset applies to all of its layers, e.g. `vertical fit` or `4k neighbor`.
- Names ignore case and can't hold spaces, `=` or `/`, or be a size, mode or scaler.
- In one file the last of a name wins with a warning, the same name in two files is fine, `file/name` picks a specific one, e.g. `mine/vertical`, a bare name picks the last file, so yours win over [packs](packs.md).
- The Resolution List opens them with `p` or the Presets row, 0-9/Enter adds one to the chain, `s` there or in the Resolution List saves the chain as one.
- `disabled` before a preset turns it off, e.g. `disabled vertical = 1080x1920 cover`, removing it turns the preset back on.<br>
  A disabled preset isn't listed, a bare name skips it for the previous file that defines it, and using it says it's disabled.
- The `#` lines right above a preset are its [description](preset-manager.md#preset-descriptions).

The [`tachytome`](packs.md) pack comes with `autocrop`, `midres` and `halfres`, and disabled examples to turn on in the [Preset Manager](preset-manager.md): `hd` to `8k` on the short side, `vertical` and `cs`.
