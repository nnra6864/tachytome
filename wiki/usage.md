# Usage

Tachytome is entirely keyboard driven.<br>
Its keys live in the Tachytome menu, opened with `t`, so they don't clash with mpv's own.

## Quickstart

- `t` to open the Tachytome menu.
- `g` and type in `10` to go to 10 seconds of your video.
- `i` to mark in.
- `g` and type in `90%` to go to 90% of your video.
- `o` to mark out.
- `g` and `i`/`o` to make sure mark in and out are good.
- `p` to set the name of your video.
- `Enter` to start the render.
- `r` then `q` to access the render queue.

Changes made in the menu, like the quality or the encoder, last the session, Load Current in the [Config Editor](config.md#config-editor) saves them.

## Keymap

| Keybind | Action     | Description                                                                             |
|---------|------------|-----------------------------------------------------------------------------------------|
| t       | Menu       | Open the Tachytome menu.                                                                |
| -       | Go To      | Open the Go To prompt.                                                                  |
| -       | Trash      | Trash current file.                                                                     |
| -       | Screenshot | Copy the current frame to the clipboard.<br>Learn more about [Screenshot](screenshot.md). |

Go To, Trash and Screenshot have no key by default, bind them in your `mpv/input.conf`, the menu too to change its key:
```
t script-binding tachytome/menu
g script-binding tachytome/goto
d script-binding tachytome/trash
s script-binding tachytome/screenshot
```
Replace `t`, `g`, `d` and `s` with keys of your choice, `s` here replaces mpv's own screenshot.

Go To and Trash hide the Tachytome menu while they're open and bring it back where you left it once they close.<br>
They do nothing while another list, prompt or dialog is open, close it first.<br>
Screenshot works any time, the menu or a list being open doesn't end up in it.

## Menu

The `default` menu groups related items into the Video and Audio submenus.<br>
Keys like `s-i` are pressed one after another, `s` then `i`.<br>
Esc steps back out of a partially typed key or a submenu, the title shows where you are, e.g. `< Tac/Video >`, lists and inputs continuing it, e.g. `Tac/Vid/Resolution`.<br>
The `simple` menu shows only what cutting needs, its other keys still work, switch to it with `selected_menu=simple`, in [Settings](config.md#settings) or your config.

| Keybind | Action            | Description                                                                                  |
|---------|-------------------|----------------------------------------------------------------------------------------------|
| g       | Go To             | Go to a precise location in the video.<br>Learn more about [Go To](go-to.md).                  |
| i       | Mark In           | Mark the start of the video.                                                                 |
| o       | Mark Out          | Mark the end of the video.                                                                   |
| s-i     | Set In            | Type in the Mark In, same input as [Go To](go-to.md).                                          |
| s-o     | Set Out           | Type in the Mark Out, same input as [Go To](go-to.md).                                         |
| <hr>    | <hr>              | <hr>                                                                                         |
| v       | Video             | Open the [Video](#video) submenu.                                                            |
| a       | Audio             | Open the [Audio](#audio) submenu.                                                            |
| T       | Tracks            | Pick the tracks kept in the output.<br>Learn more about [Tracks](tracks.md#tracks-list).              |
| e       | Effects           | Select the effects applied to the output.<br>Learn more about [Effects](effects.md).           |
| P       | Presets           | Layer presets' output options on top of yours.<br>Learn more about [Presets](config.md#presets).      |
| <hr>    | <hr>              | <hr>                                                                                         |
| p       | Path              | Set Output path.<br>Learn more about [Path](path.md).                                          |
| _       | Space Replacement | Set the character to replace spaces with.                                                    |
| t       | Trash Source      | Trash the source once its last queued render finishes, playback moves on.                   |
| <hr>    | <hr>              | <hr>                                                                                         |
| Enter   | Render            | Start the render of the output file.                                                         |
| r-q     | Render Queue      | Open the render queue menu.                                                                  |
| r-p     | Pause Render      | Pause the current render and render queue.<br>Can only pause the render queue on Windows.    |
| y       | Screenshot        | Copy the current frame to the clipboard, the menu stays open.<br>Learn more about [Screenshot](screenshot.md). |
| d       | Trash Source Now  | Trash the source and move on, or once its queued renders finish.                            |
| <hr>    | <hr>              | <hr>                                                                                         |
| s-s     | Settings          | Manage configs, menus and packs, and update Tachytome.<br>Learn more about [Settings](config.md#settings). |
| S       | Stats             | Toggle the Tachytome stats overlay, it counts the sources Tachytome trashed and their renders.<br>Set `stats_scope=all` to count every render.<br>`show_stats_with_menu=yes` shows it with the menu. |
| Esc     | Close             | Close the currently active menu.                                                             |

### Video

| Keybind | Action       | Description                                                                                                   |
|---------|--------------|---------------------------------------------------------------------------------------------------------------|
| e       | Encoder      | Set the video encoder, each one says what it's good at.<br>Picking a different one sets its recommended Quality and Preset. |
| q       | Quality      | Set the video encoder quality parameter, the hint shows the range and the recommended value.                  |
| f       | FPS          | Set the FPS of renders, empty uses the source's, it stays when the next file loads.                           |
| k       | Keyframes    | Set the keyframe interval, e.g. `120` frames or `2s`.<br>Empty matches the source, shown like `2s`.           |
| p       | Preset       | Set the video encoder preset, listed from most to least effort, the recommended one is marked.                |
| r       | Resolution   | Set the output resolution.<br>Learn more about the [Resolution List](resolution.md#resolution-list) and [Resolution](resolution.md). |
| l       | Lossless Cut | Toggle the lossless cut option.                                                                               |
| a       | Accurate Cut | Toggle accurate cut.<br>Makes cuts millisecond precise, however far into the video they are.                 |

### Audio

| Keybind | Action           | Description                                                                         |
|---------|------------------|-------------------------------------------------------------------------------------|
| e       | Audio Encoder    | Set the audio encoder, `copy` keeps the source audio.                               |
| b       | Audio Bitrate    | Set the bitrate, e.g. `128k`, shows the source or `Best`.<br>Empty resets it.       |
| c       | Combine Audio    | Mix the kept tracks into a first track, `mix "Combined" at 1` in [Tracks](tracks.md). |
| o       | Combined Only    | Keep only the mix, a trailing `keep @mixes`, turns Combine Audio on too.            |
