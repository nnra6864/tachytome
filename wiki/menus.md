# Menus

Menus are `.menu` files, the ones that come with Tachytome, `default` and `simple`, are in [`menus`](../menus), yours go in `mpv/script-opts/tachytome/`, e.g. `mine.menu`.<br>
Pick one with `selected_menu` or in the [Menu Manager](#menu-manager), which also makes and edits them.<br>
A file of yours named like one that comes with Tachytome isn't read, updates replace those.<br>
Names can't hold spaces, `/`, `\`, `=`, `#`, `"` or braces, or start with `.`.

## Menu Manager

`m` in [Settings](config.md#settings) or the `menu_preset` action opens it, listing every menu, the selected one marked, with the menus in each file.<br>
The ones that come with Tachytome can't be changed, `n` copies them.

| Keybind   | Action | Description                                                                          |
|-----------|--------|--------------------------------------------------------------------------------------|
| 0-9/Enter | Select | Use the menu, saved to `user.conf`.                                                  |
| e         | Edit   | Open one of your menus in the [Menu Editor](#menu-editor).                           |
| n         | New    | Copy the menu under the cursor to a new one of yours and edit it.                    |
| r         | Rename | Rename one of your menus, asks to update the menus built on it and configs using it. |
| d         | Delete | Delete one of your menus, asks first, `default` is selected if it was.               |
| /         | Search | Filter the menus by name.                                                            |
| Esc       | Back   | Go back to where it was opened from.                                                 |

## Menu Editor

Lists the file's Base and its menus, `tachytome` first as the main menu, Enter opens one with a row per line.<br>
Menus of the base the file doesn't change show dim, Enter on one starts changing it in the file.<br>
A menu has its Name on top, `x extras {` submenus also Keys, Label and Hidden, a red `!` marks a line that isn't valid, e.g. an unknown action.

| Keybind      | Action    | Description                                                                                  |
|--------------|-----------|----------------------------------------------------------------------------------------------|
| a            | Add       | Add an item, a menu to open, a separator or a show line after the cursor, on a free key.     |
| Enter        | Edit      | Pick the line's keys, action, label or hidden, open a menu, or change the base or a name.    |
| e            | Type      | Type the whole line, or a `#` comment.                                                       |
| d            | Delete    | Delete the line or menu.                                                                     |
| Shift+Up/K   | Move Up   | Move the line or menu up.                                                                    |
| Shift+Down/J | Move Down | Move the line or menu down.                                                                  |
| s            | Save      | Save the file and close.                                                                     |
| Esc          | Back      | Back out of a menu, or close, asking to save, discard or keep editing when it changed.       |

`a` on the top level adds a menu, renaming a menu renames the lines that open it, comments and lines you don't change stay as they are.

## Menu Files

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

`tachytome` is the main menu, every other block is a menu that a line opens by its name, e.g. `v video`, so one menu can be in several places.

| Line                      | Meaning                                                                         |
|---------------------------|---------------------------------------------------------------------------------|
| `<name> {`                | Starts a menu, closed with `}`.                                                 |
| `<keys> <action>`         | Bind a key to an action. Chain keys with `-`, e.g. `v-e`, to make nested binds. |
| `<keys> <action> <label>` | Same, with a custom label.                                                      |
| `<keys> <menu>`           | Open another menu of the file as a [submenu](#submenus).                        |
| `hide <keys> <action>`    | Bind a key to an action without showing it in the menu list.                    |
| `show <items>`            | Shows those items' or options' values on the rows that open this menu.          |
| empty line                | Separator.                                                                      |

Hidden items keep working from their keys.<br>
A hidden submenu, e.g. `hide s-s settings`, still opens and shows its items, only its row is gone from the parent list.

Labels starting with `@` are [translation](translations.md) keys, e.g. `@menu_set_mark_in Set In`, with the rest used as the fallback.<br>
Use `@@` for a label that starts with `@`.

### Submenus

- The key opens the submenu, Esc goes back to the parent.
- A submenu is labeled by `submenu_<name>` from the language file, e.g. `submenu_video`, a label after the name, e.g. `v video Clips`, replaces it, use `@key Fallback` to keep it translatable.
- A menu can't open itself, directly or through the menus it opens, and a menu can't be named like an action.
- A line ending in `{` makes a submenu right there, its items inside, closed with `}`, e.g. `x extras {`, it can't be opened from elsewhere.
- Submenus nest, the menu title shows the path, e.g. `< Tac/Opt/Extras >`, joined with `menu_path_separator`, styled by `menu_path_display`: `full`, `short` with all but the last cut to `menu_path_dir_length` letters, or `last` for only the last.
- Submenus without any bound items are dropped from the list.
- `show quality fps resolution` shows those values on the submenu's row, e.g. `Video > 35 · 60 fps · 1920x1080`, menu items or any option work, a lone `show` clears it.

### Base

`base <file>` at the top of a menu file builds on another one, each menu in it then patches the one of the same name, new names add menus:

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

| Line                  | Meaning                                                             |
|-----------------------|---------------------------------------------------------------------|
| `base <file>`         | Start from another menu file instead of an empty one.               |
| `<keys> <action>`     | Rebind an item, it keeps its place.<br>New items go at the end.     |
| `add <keys> <action>` | Add another key to an item, shown as `i,x -> Mark In`.              |
| `<keys> none`         | Unbind a key, `ignore` works too.                                   |
| `<keys> hide`         | Hide the item bound to a key from the list, its keys keep working.  |

- `hide` also works on patch lines and together with `add`, e.g. `add hide x mark_in` adds a key and hides the item.
- Patching an action finds it anywhere in that menu, `x extras {` submenus included.
- When an action appears more than once in a menu, the first one is patched with a warning.
- If a key is bound on its own, any nested binds starting with it are unreachable and will be ignored with a warning.

Actions are named after menu items in snake_case, e.g. `mark_in`, `goto`, `render_queue`, `trash_source_now`.<br>
See the [`default`](../menus/default.menu) menu for the full list, plus `menu_preset`, `language` and `version`, which switch the menu, language and version and save it to `user.conf`.
