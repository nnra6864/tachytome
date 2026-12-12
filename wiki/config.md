# Config

You can configure Tachytome with the `mpv/script-opts/tachytome/user.conf` file, generated empty on the first launch.<br>
Put only what you want to change in it, everything else comes from the defaults in the [builtin config](../tachytome.conf), loaded first.<br>
Mistakes in it or in any other config, menu or preset file, like an unknown option, an invalid value or a line Tachytome can't read, are listed under the menu every time it opens until they're fixed, with the file and line.<br>
An invalid value, like a color that isn't one or a quality the encoder can't take, keeps the previous value, and the Config Editor refuses it with the reason.

The easiest way to change settings is the [Config Editor](#config-editor): open [Settings](#settings) with `s-s` in the menu, then Enter on a config.<br>
It describes every option in your language and shows the change right away, the builtin config only lists the options and their defaults, grouped under `## ` headers like Video, Audio and Colors.<br>
The chains for `resolution` and `tracks` are only summed up in their description, their full syntax is in [Resolution](resolution.md) and [Tracks](tracks.md).

> [!NOTE]
> Coming from 1.0.0, which used `mpv/script-opts/tachytome.conf`? See [Upgrading](upgrading.md).

To access exposed Tachytome functions, add the following to your `mpv/input.conf`:
```
t script-binding tachytome/menu
g script-binding tachytome/goto
d script-binding tachytome/trash
s script-binding tachytome/screenshot
```
Replace `t`, `g`, `d` and `s` with keys of your choice, `s` here replaces mpv's own screenshot.

## Configs

`mpv/script-opts/tachytome/` can hold more `.conf` files next to `user.conf`, e.g. `work.conf` and `stream.conf`, loaded in the order of the `configs` line in `mpv/script-opts/tachytome/tachytome.conf`:
```
configs=work,user,!old,stream
```

- Configs are named without `.conf`, later ones override earlier ones.
- `!name` disables a config while keeping its place in the list.
- `user` is always loaded, last when it isn't listed, `default` and `tachytome` are reserved names.
- Names can't hold spaces, `/`, `\`, `,`, `!`, `#` or `=`, or start with `.`.
- `tachytome.conf` only holds the order, options go in the configs, a `configs` line in a config is ignored with a warning.
- `.conf` files in the dir that aren't listed show up as disabled.
- Manage them from the menu with [Settings](#settings), `s-s` in the menu, which writes `tachytome.conf` and reloads options and menus.<br>
  Options changed from the menu during the session are reset to the config values on reload, save them first with Load Current in the [Config Editor](#config-editor).
- The `menu_preset`, `language` and `version` actions, for your own menus, save what they switch to `user.conf`.
- `P` in the menu applies one on top of the current options, see [Presets](#presets).

## Presets

`P` in the menu lists the presets in [`presets`](../presets), e.g. `sharing` with quality 50 and mp4, then your [configs](#configs) but `user`, enabled or not, hovering one shows what it sets.<br>
A config of yours named like a built-in preset replaces it.

| Keybind       | Action | Description                                                         |
|---------------|--------|---------------------------------------------------------------------|
| Tab/Enter/0-9 | Toggle | Turn the preset under the cursor, or by number, on or off.          |
| Shift+Up/Down | Move   | Move the preset, lower ones win, J/K too.                           |

Turning one on sets its options right away, you can still change them from the menu after.<br>
Turning one off or moving it sets the options it touches back to your configs and the presets still on.<br>
Only Output, Video, Audio, Resolution, Tracks, Effects and Screenshot options apply, the rest are skipped.<br>
It lasts the session, Load Current in the [Config Editor](#config-editor) saves the result.<br>
e.g. `share.conf`:
```
fps=60
quality=40
container=mp4
```

## Settings

Lists every config in load order, `user` included, then the `.conf` files that aren't listed, disabled.<br>
Creating, renaming and deleting change the file right away, the list itself is saved to `script-opts/tachytome.conf` when it closes.<br>
`user` moves like any config, toggling, renaming or deleting it says it's always loaded instead.<br>
The selected config's options show below the list, the first 10 of them.<br>
Menus, Packs and Update sit below the configs, Enter opens them, or their key from anywhere in the list.<br>
Translation Mode sits last, Tab or Enter turns it on for the session, see [Translation Mode](translations.md#translation-mode).

| Keybind      | Action    | Description                                                                     |
|--------------|-----------|---------------------------------------------------------------------------------|
| Tab          | Toggle    | Enable or disable the config, `user` is always loaded.                          |
| Enter        | Edit      | Save the list, then open the config in the [Config Editor](#config-editor).     |
| Shift+Up/K   | Move Up   | Move the config up, before the one above.                                       |
| Shift+Down/J | Move Down | Move the config down, after the one below.                                      |
| n            | New       | Create an empty config, enabled right after the selected one.                   |
| r            | Rename    | Rename the config's file and its entry.                                         |
| d            | Delete    | Delete the config's file, asks first.                                           |
| e            | Export    | Copy the config as a code to paste to someone.                                  |
| i            | Import    | Paste a code to add its config, asks first.                                     |
| R            | Reset     | Go back to the defaults, asks first.                                            |
| u            | Update    | Update Tachytome, see [Update](upgrading.md#update).                                        |
| m            | Menus     | Open the [Menu Manager](menus.md#menu-manager).                                         |
| p            | Packs     | Open the [Pack Manager](packs.md#pack-manager).                                         |
| Esc          | Close     | Save the list to `tachytome.conf` and reload when it changed.                   |

Reset offers to empty `user.conf`, keeping your other configs, or to delete every config and empty `user.conf` too.<br>
It lists the options set in `user.conf` and the configs there are, Enter empties `user.conf`, deleting one lists the options it sets.<br>
The defaults apply right away.

A code carries every option the config sets, with your own presets it uses, and packs it uses by their repo URL.<br>
Importing lists what it sets, adds and gets, the presets go in files named after the config and missing packs are installed.<br>
A name that's taken offers to overwrite, rename or cancel, a reserved one like `user` asks for another.

## Config Editor

Lists every option of one config file in the builtin config's order, under headings for its groups like Video and Colors, the hovered one's description shows under the list and its group in the title.<br>
The cursor skips the headings.<br>
Option names, descriptions and fixed values like the resolution mode follow the UI language, yes/no options show the menu's on and off texts, the config file keeps the English key and value, and the description starts with the key, e.g. `font_size`.<br>
Quality and Preset show the range, values and recommended one of the current encoder.<br>
An option set in the file shows its name bright, marked `*` until saved, one it doesn't set shows its name dim, highlighted like the rest when hovered, with the value it gets from the defaults and the other configs.<br>
A set option that a later config or `user.conf` overrides says what it's overridden to.<br>
Color options show their value outlined in that color, with its alpha, in white on a dark color and black on a light one, `pad_color` too for any ffmpeg color, e.g. `black` or `red@0.5`.

- Every change applies to the session right away, so you see a color, font or encoder change as you make it.<br>
  A config that isn't enabled is previewed as if it were.
- Yes/no options toggle, options with a picker in the menu, like the encoder, quality, preset, resolution, tracks and effects, open it, the rest take text.<br>
  A picker that changes other options too, like the encoder resetting the preset, sets those as well.<br>
  The option's description shows while you edit it too.
- Options with a fixed set of values, like the container, modes, scalers, cursor style and easings, open a list.<br>
  `e` in the list types a value instead where other values work too, like another container, an empty one or a `bezier(...)` easing.
- Typed numbers are checked against their range, e.g. 0 to 1 for the glow blur, the hint shows it.
- Saving writes only the options you changed and keeps the file's other lines and comments, a new option goes at the end.<br>
  An option set back to the value it inherits, or reset, loses its line.
- Saving a config that isn't enabled asks to enable it in `user.conf`, No saves the file and puts the session back.
- Closing with unsaved changes asks to Save, Discard or Cancel, Discard also puts the session back.<br>
  It lists each change, e.g. `Quality 35 -> 40`, and so do saving, Reset All and Load Current, which ask first too.
- Reset, Reset All, Load Current and Save say so when there's nothing for them to do, e.g. an option that isn't set or no changes to save.

| Keybind | Action       | Description                                                                                 |
|---------|--------------|---------------------------------------------------------------------------------------------|
| Enter   | Edit         | Toggle, pick or type the option's value.                                                    |
| r       | Reset        | Remove the option from the file, it inherits again.                                         |
| R       | Reset All    | Remove every option from the file, asks first.                                              |
| l       | Load Current | Set every option whose current value differs from what the file inherits, e.g. menu changes, asks first. |
| s       | Save         | Write the changes to the file, asks first.                                                  |
| /       | Search       | Filter the options by name, group or current value, see below.                              |
| Esc     | Close        | Back to Settings, asks first with unsaved changes.                                          |

Search lists the best matches first, the cursor starting on the top one:
1. options whose name matches, translated or the key, e.g. `/quality` or `/screenshot_format`,
2. every option of a group whose name matches, e.g. `/video` keeps the Video heading and the options under it,
3. options whose current value matches, e.g. `/jxl` finds Screenshot Format when it's set to `jxl`.

Each match keeps its group's heading above it, so you can tell where it is, and Enter on one match or one exact name edits it.
