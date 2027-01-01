# Settings

`s-s` in the menu.<br>
Lists your [configs](config.md#configs) in load order, then Language, Menus, Packs, Devices, Version, Update, Stats, Translation Mode and Dev Mode, each opens with Enter or its key.

| Key                              | Does                                                                       |
|----------------------------------|----------------------------------------------------------------------------|
| `Tab`                            | Turns the config on or off.                                                |
| `Enter`                          | Opens it in the [Config Editor](#config-editor).                           |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves it.                                                                  |
| `n`                              | New config, on, right after the selected one.                              |
| `r`                              | Renames it.                                                                |
| `d`                              | Deletes it, asks first.                                                    |
| `e`                              | [Exports](#sharing) it as a code.                                          |
| `i`                              | [Imports](#sharing) a code.                                                |
| `R`                              | Resets to the defaults, asks first.                                        |
| `l`                              | [Language](translations.md), saved to `user.conf`.                         |
| `v`                              | [Version](upgrading.md#update), picking another asks to update.            |
| `u`                              | [Updates](upgrading.md#update) Tachytome.                                  |
| `m`                              | [Menu Manager](menus.md#menu-manager).                                     |
| `p`                              | [Pack Manager](packs.md#pack-manager).                                     |
| `D`                              | [Devices](devices.md) that render for you.                                 |
| `s`                              | Shows or hides the [Stats](stats.md) overlay.                              |
| `t`                              | Turns [Translation Mode](translations.md#translation-mode) on or off.      |
| `Ctrl+h`                         | Turns [Dev Mode](contributing.md#dev-mode) on or off, works on any screen. |
| `Esc`                            | Saves the order and reloads if it changed.                                 |

- The selected config's first 10 options show below.
- New, rename and delete change the files right away, the order is saved on close.
- `user` moves like any other, but it's always loaded, so it can't be turned off, renamed or deleted.
- Reset empties `user.conf`, or deletes every config and empties `user.conf`, listing what goes.
- Translation Mode turns on [Translation Mode](translations.md#translation-mode) for the session.
- Dev Mode shows [everything that's hidden](contributing.md#dev-mode) for the session.

## Sharing

`e` copies a config as a code, paste it to whoever.<br>
It carries every option it sets, your presets it uses, and the packs it uses by repo URL.

`i` pastes one, listing what it sets, adds and gets first.
- Its presets go in files named after the config, missing packs get installed.
- A taken name offers overwrite, rename or cancel, a reserved one like `user` asks for another.

## Config Editor

Every option of one config, grouped like Video and Colors, with the hovered one's description below.

| Key     | Does                                                              |
|---------|-------------------------------------------------------------------|
| `Enter` | Toggles, picks or types the value.                                |
| `r`     | Resets the option, it inherits again.                             |
| `R`     | Resets every option, asks first.                                  |
| `l`     | Load Current, sets every option your session changed, asks first. |
| `s`     | Saves, asks first.                                                |
| `/`     | Searches.                                                         |
| `Esc`   | Back, asks first when something isn't saved.                      |

- Options the file sets are bright, marked `*` until saved, the rest dim, showing what they inherit.
- One overridden by a later config says what it's overridden to.
- Colors show outlined in that color.
- Quality and Preset show the current encoder's range and recommended values.
- Names, descriptions and fixed values are in your language, the file keeps the English ones, the description starts with the key, e.g. `font_size`.

### Editing

- Changes apply live, a config that's off is previewed as if it were on.
- Yes/no toggles, options with a picker in the menu open it, e.g. the encoder or tracks, the rest are typed.
- A picker that changes other options too, like the encoder setting the preset, sets those as well.
- Fixed values open a list, `e` there types one where others work too, e.g. a `bezier(...)` easing.
- Numbers are checked against their range, the hint shows it.

### Saving

- Only the options you changed are written, the file's other lines and comments stay, new ones go at the end.
- An option set back to what it inherits loses its line.
- Saving a config that's off asks to turn it on, No saves it and puts the session back.
- Closing unsaved asks Save, Discard or Cancel, Discard puts the session back.
- Every confirm lists the changes, e.g. `Quality 35 -> 40`.

### Search

Best matches first:
1. Options by name or key, e.g. `/quality`, `/screenshot_format`.
2. Every option of a group, e.g. `/video`.
3. Options by value, e.g. `/jxl` finds Screenshot Format set to `jxl`.

Matches keep their group's heading, Enter on one match edits it.
