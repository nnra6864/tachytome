# Effects

Fades, blurs and anything else ffmpeg can do, applied to the output.<br>
`e` in the menu opens the Effects list, `effects_presets` picks the ones selected on start, e.g. `fade,blur_fade`.

- They apply while Effects is on, `effects_enabled`, which stays on across files.
- They're off with Lossless Cut, turning either on turns the other off.
- They run after [Resolution](resolution.md).

## Effects List

| Key             | Does                                             |
|-----------------|--------------------------------------------------|
| `Tab`/`Enter`   | Selects or deselects the effect, or toggles Effects. |
| `e`             | Edits the effect for this session.               |
| `m`             | Opens the [Preset Manager](preset-manager.md).   |
| `Esc`           | Closes, keeping the changes.                     |

Every `.eff` file is its own section:
```
tachytome/effects
  fade
  blur_fade
mine
  dissolve
```

`e` opens the [Effect Editor](preset-manager.md#effect-editor) on a copy, the file stays as it is.<br>
Esc brings the copy back to the list, `s` saves it as a new effect, deselecting it drops it.

## Writing effects

```
effect blur_fade
    label Blur Fade
    param in 0.5
    param_label in Fade In (s)
    param out 0.5
    param_label out Fade Out (s)
    param blur 200
    param curve ease_out_expo

    ramp {blur}@start {curve} 0@{in}   0@-{out} {curve} {blur}@end
    fade 0@start {curve} 1@{in}   1@-{out} {curve} 0@end
end
```

| Line                                     | Does                                                                     |
|------------------------------------------|--------------------------------------------------------------------------|
| `label <text>`                           | Name shown, the effect's name without it.                                |
| `param <key> <default>`                  | Value you set in the list, used as `{key}`.                              |
| `param_label <key> <text>`               | Name shown for the param.                                                |
| `fade <keyframes>`                       | Video and audio fade, `0` black and silent, `1` untouched.               |
| `vfade`, `afade <keyframes>`             | Video or audio fade only.                                                |
| `ramp <keyframes> [angle]`               | Directional blur of that amount, angle `0` is x, `90` is y.              |
| `blur <amount> [angle]`                  | Static directional blur.                                                 |
| `tmix <frames>`                          | Motion blur, blends frames together.                                     |
| `vanimate <filter> <option> <keyframes>` | Animates a video filter option that takes commands, e.g. `gblur@soft`.   |
| `aanimate <filter> <option> <keyframes>` | Same for audio.                                                          |
| `video`, `audio <filter>`                | Raw ffmpeg filter, as many as you want.                                  |
| `tracks "Mic", 2`                        | Audio only on these output tracks, every track without it.               |

- A number default makes a number param, an easing default is checked as an easing.
- `label @key <text>` and `param_label <key> @key <text>` are [translatable](translations.md), `<text>` is the fallback.
- An effect with audio shows a `tracks` row when editing, every track until set.

### Keyframes

`value@time`, with an easing between two to shape the change, e.g. `0@start ease_out_expo 1@0.5`.

| Time       | Means                          |
|------------|--------------------------------|
| `0.5`      | Seconds from the start.        |
| `-0.5`     | Seconds before the end.        |
| `start`, `end` | The start, the end.        |
| `50%`      | Half way.                      |
| `{in}`     | A param.                       |

- Linear without an easing, two at the same time jump.
- The value holds before the first and after the last.
- In raw filters `[keyframes]` animates an option ffmpeg can change while playing, e.g. `hue=s=[0@start 1@2]`.

### Vars

| Var          | Is                                   |
|--------------|--------------------------------------|
| `{param}`    | That param's value.                  |
| `{duration}` | Length of the cut.                   |
| `{d}`, `{st}` | Old style duration and start, below. |

### Easings

Every one from [easings.net](https://easings.net) in snake_case, e.g. `ease_out_expo`, or your own `bezier(x1, y1, x2, y2)`.

### Old style

Older lines still work: `anchor <start|end>` and `duration <seconds>` place `fade [easing]`, `ramp <from> <to> [angle] [easing]`, `vanimate <filter> <option> <from> <to> [easing]` and `blur` at the start or end, with `{st}` and `{d}` as their start and duration.

## Files

Effects live in `.eff` files, see [Preset Manager](preset-manager.md#preset-files) for where, `disabled`, `file/name` and descriptions.<br>
`disabled effect grain` turns one off, `effects_presets` warns when it picks a disabled one.

The [`tachytome` pack](packs.md) comes with [`fade` and `blur_fade`](../../packs/tachytome/effects.eff), plus disabled `drop_in`, `color_in`, `grain` and `duck_out` to turn on.
