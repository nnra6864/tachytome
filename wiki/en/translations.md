# Translations

Tachytome speaks English (`en`) and Serbian (`sr`, Latin).<br>
`language=auto`, the default, follows your system on every start, anything else forces that language.

| System     | Reads                                                                    |
|------------|--------------------------------------------------------------------------|
| Linux, BSD | `LC_ALL`, `LC_MESSAGES`, `LANG`, in that order.                          |
| macOS      | The same from a terminal, `defaults read -g AppleLanguages` otherwise.   |
| Windows    | `(Get-UICulture).Name` from PowerShell, the UI switches once it answers. |

- `sr_RS.UTF-8` or `sr-Latn-RS` try `sr_RS`, `sr-RS`, then `sr`.
- Nothing matching falls back to English.
- The menu shows what it found, e.g. `auto (sr)`.

## Translation Mode

The easy way to translate.<br>
Turn it on in [Settings](settings.md), then `Ctrl+t` on any screen lists its strings, English left, yours right.

| Key     | Does                                                                      |
|---------|---------------------------------------------------------------------------|
| `Enter` | Edits the translation, empty removes it.                                  |
| `e`     | Exports the whole language to `lang/export/<code>.lua`, to send it to me. |

- Edits go to the `language` you set, in `mpv/script-opts/tachytome/lang/`, a pack's strings to the pack's `lang/`.
- A translation missing a `{placeholder}` of the English one is marked.
- New language? Set `language` to its code first, e.g. `e` in its list types `de`.

## Language files

Or do it by hand, copy [`lang/en.lua`](../../lang/en.lua) to `mpv/script-opts/tachytome/lang/<code>.lua`:
```lua
return {
    menu_mark_in     = "Mark In",
    submenu_settings = "Settings",
    value_set        = "{label}: {value}"
}
```

| Key                        | Is                                                                                                                     |
|----------------------------|------------------------------------------------------------------------------------------------------------------------|
| `menu_<action>`            | A menu item, also the title of what it opens and its notifications.                                                    |
| `submenu_<name>`           | A submenu, its capitalized name without it, `my_stuff` is `My stuff`.                                                  |
| `key_hint`, `key_<action>` | The Keys at the bottom, e.g. `{keys} to {action}`.                                                                     |
| `opt_<option>`             | An option's `name`, description lines and `values`, e.g. `opt_font_size = { name = "Font Size", "Size of the text" }`. |
| `section_<group>`          | An option group, e.g. `section_input_cursor`.                                                                          |

- Missing keys fall back to English, a partial translation is fine.
- Keep `{placeholders}` as they are, their order can change.
- `values` only change what's shown, configs keep the English value.
- Your files add to and override Tachytome's, updates leave them alone.
- Chain words and names don't translate, `mix`, `all`, `Mix`, `Combined`, so chains work in every language.
- Presets, effects and menus can be translated too, with `@key`, see [Descriptions](preset-manager.md#descriptions) and [Menus](menus.md#writing-menus).
