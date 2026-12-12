# Effects

Tachytome offers a powerful effects and presets engine.<br>
These are extremely useful for adding transitions such as video/audio fade and blur.

Effects are defined in `.eff` files in `mpv/script-opts/tachytome/` and in [packs](packs.md).<br>
The ones that come with Tachytome are [here](../packs/tachytome/effects.eff).

- Every `.eff` file in the dir is read in alphabetical order and shown as its own section in the Effects list:
  ```
  tachytome/effects
    fade
    blur_fade
  nnra6864
    dissolve
  ```
- Names only need to be unique within a file, the last one in a file wins with a warning, different files can each have their own `fade`.
- `effects_presets` picks a preset from a specific file with `file/name`, e.g. `nnra6864/dissolve`, a bare name picks the last file that defines it, so yours win over [packs](packs.md).
- `disabled` before `effect` turns an effect off, e.g. `disabled effect grain`, removing it turns the effect back on.<br>
  A disabled effect isn't listed, a bare name skips it for the previous file that defines it, and `effects_presets` warns that it's disabled.<br>
  The [`tachytome`](packs.md) pack comes with `fade` and `blur_fade`, and disabled examples to turn on in the [Preset Manager](preset-manager.md): `drop_in`, `color_in`, `grain` and `duck_out`.
- The `#` lines right above `effect` are its [description](preset-manager.md#preset-descriptions).

```
effect blur_fade
    label Blur Fade
    param in 0.5
    param_label in Fade In (s)
    param out 0.5
    param_label out Fade Out (s)
    param blur 200
    param_label blur Blur
    param curve ease_out_expo
    param_label curve @my_curve Curve

    ramp {blur}@start {curve} 0@{in}   0@-{out} {curve} {blur}@end
    fade 0@start {curve} 1@{in}   1@-{out} {curve} 0@end
end
```

- `param` values can be changed from the menu, and are used in the effect as `{name}`.
- `param_label` gives a `param` the name shown next to it in the Effect Editor, `{name}` stays the same inside the effect.
- `param` defaults that are numbers make numeric params, an easing default is checked as an easing in the menu.
- `label @key <text>` and `param_label <key> @key <text>` read the name from a language file key, `<text>` without it.
- Keyframes are `value@time`, times are seconds from the start, `-0.5` before the end, `start`, `end`, `50%` or a `{param}`.<br>
  An easing between two keyframes shapes the change, linear without one, the value holds before the first and after the last, two at the same time jump.
- Older lines still work, `anchor <start|end>` and `duration <seconds>` place `fade [easing]`, `ramp <from> <to> [angle] [easing]`, `vanimate <filter> <option> <from> <to> [easing]`, `blur` and the `{st}` and `{d}` vars at the start or end.
- `video` and `audio` accept raw ffmpeg filters for everything else, `[keyframes]` animates a `name=` option ffmpeg can change while playing, e.g. `hue=s=[0@start 1@2]`.
- Easings follow [easings.net](https://easings.net) in snake_case, custom curves can be made with `bezier(x1, y1, x2, y2)`.

| Line                                     | Does                                                                                                          |
|------------------------------------------|---------------------------------------------------------------------------------------------------------------|
| `label <text>`                           | Display name, the effect's name without it.                                                                   |
| `param <key> <default>`                  | Value set in the menu, used as `{key}`.                                                                       |
| `param_label <key> <text>`               | Name shown for the param.                                                                                     |
| `fade <keyframes>`                       | Video and audio fade, 0 is black and silent, 1 untouched.                                                     |
| `vfade <keyframes>`, `afade <keyframes>` | Video or audio fade only.                                                                                     |
| `ramp <keyframes> [angle]`               | Directional blur, the keyframes are its amount, angle 0 is the x axis, 90 the y axis, anything else diagonal. |
| `blur <amount> [angle]`                  | Static directional blur.                                                                                      |
| `tmix <frames>`                          | Motion blur, blends frames together.                                                                          |
| `vanimate <filter> <option> <keyframes>` | Animates an option of a video filter that accepts commands, name it to target it, e.g. `gblur@soft`.          |
| `aanimate <filter> <option> <keyframes>` | The same for an audio filter.                                                                                 |
| `video <filter>`, `audio <filter>`       | Raw ffmpeg filter, may be repeated, `{param}`, `{d}`, `{st}` and `{duration}` are filled in.                  |
| `tracks "Mic", 2`                        | Audio only on these output tracks, by name or position, all without it.                                       |

## Effects List

| Keybind   | Action | Description                                       |
|-----------|--------|---------------------------------------------------|
| Tab/Enter | Toggle | Select or deselect the preset, or toggle Effects. |
| e         | Edit   | Edit the effect for this session.                 |
| m         | Manage | Open the [Preset Manager](preset-manager.md).       |
| Esc       | Close  | Close the list, keeping the changes.              |

`e` opens the [Effect Editor](preset-manager.md#editing-presets) on a copy of the effect, its file stays as it is.<br>
Esc brings the copy back to the list, `s` saves it as a new effect, deselecting drops it.<br>
An effect with audio shows a `tracks` row in the copy, all tracks until set.
