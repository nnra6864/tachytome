# Menus

Don't like builtin menus? Make your own.<br>
Menus are `.menu` files, yours go in `mpv/script-opts/tachytome/`, e.g. `mine.menu`.
Pick one with `selected_menu`.

- `default` and `simple` come with Tachytome, in [`menus`](../../menus), updates replace them.
- A file of yours named like those isn't read.
- Names can't hold spaces, `/`, `\`, `=`, `#`, `"` or braces, or start with `.`.

## Menu Manager

`m` in [Settings](settings.md) lists every menu.
The selected one marked.

| Key             | Does                                                                 |
|-----------------|----------------------------------------------------------------------|
| `0`-`9`/`Enter` | Uses the menu, saved to `user.conf`.                                 |
| `e`             | Opens one of yours in the [Menu Editor](#menu-editor).               |
| `n`             | Copies the menu to a new one of yours and edits it.                  |
| `r`             | Renames one of yours, asks to update the menus and configs using it. |
| `d`             | Deletes one of yours, asks first, `default` gets selected if it was. |

The ones that come with Tachytome can't be changed, `n` copies them.

## Menu Editor

Lists the file's Base and its menus, `tachytome` first, Enter opens one with a row per line.

| Key                              | Does                                                                                         |
|----------------------------------|----------------------------------------------------------------------------------------------|
| `a`                              | Adds an item, submenu, separator or `show` line, on a free key, a menu on the top level.     |
| `Enter`                          | Picks the line's keys, action, label or hidden, opens a menu, or changes the base or a name. |
| `e`                              | Types the whole line, or a `#` comment.                                                      |
| `d`                              | Deletes the line or menu.                                                                    |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves the line or menu.                                                                      |
| `s`                              | Saves and closes.                                                                            |
| `Esc`                            | Backs out of a menu, or closes, asking when something changed.                               |

- Menus of the base you haven't changed show dim, Enter on one starts changing it.
- A red `!` marks a line that isn't valid, e.g. an unknown action.
- Renaming a menu renames the lines that open it.
- Comments and lines you don't touch stay as they are.

## Writing menus

```
tachytome {
    i   mark_in
    o   mark_out
    s-i set_mark_in Set In

    v   video
}

video {
    show quality fps
    e encoder
    q quality
}
```

`tachytome` is the main menu, every other block is a menu some line opens by name, so one menu can be in several places.

| Line                      | Does                                                                          |
|---------------------------|-------------------------------------------------------------------------------|
| `<name> {` ... `}`        | A menu.                                                                       |
| `<keys> <action>`         | Binds a key, `v-e` is `v` then `e`.                                           |
| `<keys> <action> <label>` | Same, with your own label.                                                    |
| `<keys> <menu>`           | Opens another menu as a [submenu](#submenus).                                 |
| `hide <keys> <action>`    | Binds without showing it, the key still works.                                |
| `show <items>`            | Shows those values on the rows opening this menu, e.g. `Video > 35 · 60 fps`. |
| Empty line                | Separator.                                                                    |

- Labels starting with `@` are [translation](translations.md) keys, e.g. `@menu_set_mark_in Set In`, the rest is the fallback, `@@` for a real `@`.
- A key bound on its own makes binds starting with it unreachable, they're ignored with a warning.

### Submenus

- A line ending in `{` makes one right there, e.g. `x extras {`, it can't be opened from elsewhere.
- Labeled by `submenu_<name>` from the language file, a label after the name replaces it, e.g. `v video Clips`.
- A hidden one, e.g. `hide s-s settings`, still opens, only its row is gone.
- A menu can't open itself, or be named like an action.
- Ones with nothing bound are dropped.
- `show` works with menu items or any option, a lone `show` clears it.
- The title shows the path, e.g. `< Tac/Opt/Extras >`, see `menu_path_*` in [Options](options.md#menu).

### Base

`base <file>` builds on another menu, each menu in it patches the one with the same name, new names add menus:
```
base default

tachytome {
    s-i set_mark_in
    add x mark_in
    t none
    s-s hide
}

video {
    Q quality
}
```

| Line                       | Does                                                    |
|----------------------------|---------------------------------------------------------|
| `<keys> <action>`          | Rebinds the item, it keeps its spot, new items go last. |
| `add <keys> <action>`      | Adds another key, shown as `i,x -> Mark In`.            |
| `add hide <keys> <action>` | Adds a key and hides the item.                          |
| `<keys> none`              | Unbinds the key, `ignore` works too.                    |
| `<keys> hide`              | Hides the item, its keys still work.                    |

- Patches find the action anywhere in that menu, `{` submenus included.
- An action in a menu twice patches the first, with a warning.

## Actions

Everything a menu line can bind:

| Action                                             | Does                                         |
|----------------------------------------------------|----------------------------------------------|
| `goto`                                             | [Go To](go-to.md).                           |
| `mark_in`, `mark_out`                              | Marks in or out.                             |
| `set_mark_in`, `set_mark_out`                      | Types in a mark.                             |
| `cut_out`                                          | Starts or ends a cut-out.                    |
| `cut_outs`                                         | [Cut-outs](cut-out.md) list.                 |
| `encoder`, `quality`, `fps`, `keyframes`, `preset` | [Video](video-audio.md) settings.            |
| `resolution`                                       | [Resolution](resolution.md) list.            |
| `lossless_cut`, `accurate_cut`                     | [Cut](video-audio.md#cuts) toggles.          |
| `audio_encoder`, `audio_bitrate`                   | [Audio](video-audio.md#audio) settings.      |
| `combine_audio`, `combined_audio_only`             | [Combine Audio](tracks.md#combine-audio).    |
| `tracks`                                           | [Tracks](tracks.md) list.                    |
| `effects`                                          | [Effects](effects.md) list.                  |
| `presets`                                          | [Presets](presets.md).                       |
| `path`, `space_replacement`                        | [Path](path.md).                             |
| `trash_source`, `trash_source_now`                 | Trashing the source.                         |
| `join`                                             | [Join](join.md) list.                        |
| `screenshot`                                       | [Screenshot](screenshot.md).                 |
| `render`, `render_queue`, `render_pause`           | [Rendering](render-queue.md).                |
| `stats`                                            | [Stats](stats.md) overlay.                   |
| `config_manager`                                   | [Settings](settings.md).                     |
| `menu_preset`                                      | Switches the menu, saved to `user.conf`.     |
| `language`                                         | Switches the language, saved to `user.conf`. |
| `version`                                          | Switches the version, then updates.          |
| `update`                                           | [Updates](upgrading.md#update) Tachytome.    |
| `help`                                             | [Help](interface.md#help) mode.              |
| `close`                                            | Closes the menu.                             |
| `video`                                            | [Video](video-audio.md) submenu.             |
| `audio`                                            | [Audio](video-audio.md#audio) submenu.       |
