# Presets

Options you turn on and off from the menu, e.g. `sharing` for quality 50 mp4s you can send anywhere.<br>
`P` in the menu lists the presets that come with Tachytome, then your [configs](config.md#configs), except `user`.

| Key                   | Does                                       |
|-----------------------|--------------------------------------------|
| `Tab`/`Enter`/`0`-`9` | Turns the preset on or off.                |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves it, lower ones win.       |

- Hovering one shows what it sets.
- On sets its options right away, you can still change them from the menu after.
- Off, or moving it, puts the options it touches back to your configs and the presets still on.
- Only Output, Video, Audio, Resolution, Tracks, Effects and Screenshot options apply.
- It lasts the session, Load Current in the [Config Editor](settings.md#config-editor) saves it.

## Making one

Any config is a preset, e.g. `share.conf`:
```
fps=60
quality=40
container=mp4
```

Yours named like one that comes with Tachytome replaces it, those are in [`presets`](../../presets).
