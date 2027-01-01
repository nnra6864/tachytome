# Menu

`t` opens it.<br>
`s-i` means `s` then `i`, Esc steps back out of a half typed key or a submenu.

Two menus come with Tachytome:
- `default`, everything, with Video and Audio as submenus, rarely used items are hidden.
- `simple`, only what cutting needs, the hidden keys still work.

Switch with `selected_menu=simple`, in [Settings](settings.md) or with the [installer](installation.md).<br>
Want your own? See [Menus](menus.md).

## Main

| Key     | Item              | Does                                                                                         |
|---------|-------------------|----------------------------------------------------------------------------------------------|
| `g`     | Go To             | Jumps to a time, see [Go To](go-to.md).                                                      |
| `i`     | Mark In           | Marks the start.                                                                             |
| `o`     | Mark Out          | Marks the end.                                                                               |
| `s-i`   | Set In            | Types in Mark In, same input as Go To.                                                       |
| `s-o`   | Set Out           | Types in Mark Out.                                                                           |
| `x`     | Cut Out           | Starts cutting a part out, again ends it, see [Cut Out](cut-out.md).                         |
| `X`     | Cut-outs          | List of cut-outs, to delete them or bring them back.                                         |
| `v`     | Video             | [Video](#video) submenu.                                                                     |
| `a`     | Audio             | [Audio](#audio) submenu.                                                                     |
| `T`     | Tracks            | Tracks kept in the output, see [Tracks](tracks.md).                                          |
| `e`     | Effects           | Effects applied to the output, see [Effects](effects.md).                                    |
| `P`     | Presets           | Layers presets' options on top of yours, see [Presets](presets.md).                          |
| `p`     | Path              | Output path, see [Path](path.md).                                                            |
| `_`     | Space Replacement | Character spaces in names become. Hidden.                                                    |
| `t`     | Trash Source      | Trashes the source once its last render finishes and you leave it.                           |
| `Enter` | Render            | Renders, or queues it behind the running one.                                                |
| `r-q`   | Render Queue      | See [Render Queue](render-queue.md).                                                         |
| `r-p`   | Pause Render      | Pauses the render and the queue, on Windows only the queue without the [daemon](devices.md). |
| `y`     | Screenshot        | Copies the frame, the menu stays open, see [Screenshot](screenshot.md).                      |
| `d`     | Trash Source Now  | Trashes the source and moves on, or once its renders finish.                                 |
| `J`     | Join              | Joins clips, without what overlaps, see [Join](join.md).                                     |
| `s-s`   | Settings          | Configs, menus, packs and updates, see [Settings](settings.md).                              |
| `S`     | Stats             | Toggles the stats overlay, see [Stats](stats.md). Hidden.                                    |
| `?`     | Help              | Then a key, shows its docs, see [Help](interface.md#help).                                   |
| `Esc`   | Close             | Closes the menu.                                                                             |

## Video

| Key | Item         | Does                                                                    |
|-----|--------------|-------------------------------------------------------------------------|
| `e` | Encoder      | Video encoder, picking one sets its recommended Quality and Preset.     |
| `q` | Quality      | Encoder quality, the hint shows the range and the recommended value.    |
| `f` | FPS          | FPS of renders, empty uses the source's, stays for the next file.       |
| `k` | Keyframes    | Keyframe interval, e.g. `120` frames or `2s`, empty matches the source. |
| `p` | Preset       | Encoder preset, from most to least effort, the recommended one marked.  |
| `r` | Resolution   | See [Resolution](resolution.md).                                        |
| `l` | Lossless Cut | Cuts without re-encoding.                                               |
| `a` | Accurate Cut | Cuts at the exact frame.                                                |

All of it explained in [Video and Audio](video-audio.md).

## Audio

| Key | Item          | Does                                                             |
|-----|---------------|------------------------------------------------------------------|
| `e` | Audio Encoder | Audio encoder, `copy` keeps the source audio.                    |
| `b` | Audio Bitrate | e.g. `128k`, shows the source's or `Best`, empty resets it.      |
| `c` | Combine Audio | Mixes the kept tracks into a first track, `mix "Combined" at 1`. |
| `o` | Combined Only | Keeps only the mix, `keep @mixes`, turns Combine Audio on too.   |

## Global keys

Work without opening the menu, only `t` is bound by default.

| Bind         | Does                                   |
|--------------|----------------------------------------|
| `menu`       | Opens the menu.                        |
| `goto`       | Opens Go To.                           |
| `trash`      | Trashes the current file.              |
| `screenshot` | Copies the frame, works on any screen. |

Bind them in `mpv/input.conf`:
```
t script-binding tachytome/menu
g script-binding tachytome/goto
d script-binding tachytome/trash
s script-binding tachytome/screenshot
```

- `s` here replaces mpv's own screenshot.
- Go To and Trash hide the menu while open and bring it back after.
- They do nothing while another list, prompt or dialog is open.
- The menu and lists never end up in a screenshot.
