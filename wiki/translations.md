# Translations

Every UI string comes from a language file in the [`lang`](../lang) dir, e.g. `lang/en.lua`.<br>
Ships with English (`en`) and Serbian (`sr`, Latin script).<br>
Pick one with the `language` option, in [Settings](config.md#settings) or your config.<br>
`auto`, the default, detects the system language on every start, any other value forces that language.

- Linux/BSD read the `LC_ALL`, `LC_MESSAGES` and `LANG` env vars, in that order.
- macOS reads the same env vars when launched from a terminal, otherwise `defaults read -g AppleLanguages`.
- Windows asks PowerShell for `(Get-UICulture).Name` in the background, the UI switches once it answers.
- A detected `sr_RS.UTF-8` or `sr-Latn-RS` tries the most specific language file first, e.g. `sr_RS`, `sr-RS`, then `sr`.
- When nothing matches an available language, English is used.
- The menu shows the detected language next to `auto`, e.g. `auto (sr)`.

A language file returns a flat table of keys and their text:

```lua
return {
    menu_mark_in     = "Mark In",
    submenu_settings = "Settings",
    value_set        = "{label}: {value}"
}
```

- Keys missing from a language fall back to [English](../lang/en.lua), so a translation can be partial.
- `{name}` placeholders get replaced with values, keep them as they are, their order can change.
- Submenus are labeled by `submenu_<id>`, e.g. `submenu_video`, or their capitalized id when there's no such key, e.g. `my_stuff` shows as `My stuff`.
- Menu item labels, `menu_<action>`, are reused as the titles of the screens they open and in their notifications, e.g. `Quality: 30`.
- Key tooltips are built from `key_hint`, e.g. `{keys} to {action}`, and one `key_<action>` per action, e.g. `key_select`.
- Each option in the Config Editor is one `opt_<option>` entry, its `name` and the lines of its description, e.g. `opt_font_size = { name = "Font Size", "Font size" }`, and their groups are `section_<group>`, e.g. `section_input_cursor`.
- Options with fixed values can translate them in `values`, e.g. `values = { trashed = "trashed", all = "all" }` in `opt_stats_scope`. Only what's shown changes, configs keep the English value.
- A missing name, description or value falls back to English, then to the option's key or value as written in the config.
- Presets and effects you share can carry their own translations in a [pack](packs.md), see [Preset Descriptions](preset-manager.md#preset-descriptions).
- Your own language files go in `mpv/script-opts/tachytome/lang/`, e.g. `lang/sr.lua`, their keys add to and override Tachytome's, and updates leave them alone.
- Chain words and names chains can refer to aren't translated, e.g. `mix`, `all` and the default mix names `Mix` and `Combined`, so a chain works the same in every language.
- To add a language, set `language` to its code and use [Translation Mode](#translation-mode), or copy `lang/en.lua` to `mpv/script-opts/tachytome/lang/<code>.lua` and translate the text.

## Translation Mode

Turn it on in [Settings](config.md#settings), then Ctrl+T on any screen lists its strings, English on the left, the current language's on the right.<br>
Edits go to the language set in `language`, in `mpv/script-opts/tachytome/lang/`, or the pack's own `lang/` for a pack's strings.<br>
A translation missing a `{placeholder}` of the English one is marked and warned about.

| Keybind | Action | Description                                                                                       |
|---------|--------|---------------------------------------------------------------------------------------------------|
| Enter   | Edit   | Edit the translation, empty removes it.                                                           |
| e       | Export | Write the whole language, shipped strings and yours, to `lang/export/<code>.lua` for contributing. |
