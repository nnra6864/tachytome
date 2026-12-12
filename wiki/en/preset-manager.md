# Preset Manager

Manages [resolution presets](resolution.md#presets), [track presets](tracks.md#presets) and [effects](effects.md).<br>
`m` in their Presets lists or the Effects list opens it.

| Key           | Does                                        |
|---------------|---------------------------------------------|
| `Tab`/`0`-`9` | Turns the preset on or off, Enter too.      |
| `e`           | [Edits](#editing) one of yours.             |
| `n`           | Makes a new one.                            |
| `d`           | Deletes it, asks first.                     |
| `R`           | Resets your files of that kind, asks first. |
| `Esc`         | Back.                                       |

- Lists every preset of that kind under its file, the disabled ones too, [pack](packs.md) ones under `pack/file`.
- Every change is written to the file right away.
- Toggling adds or removes `disabled` in front, the rest of the file stays as it is.
- Deleting removes the preset, an effect's whole block, and its comment when it's not shared with others.
- A file left with no presets is deleted.
- Reset empties `user.res`, `user.trk` or `user.eff`, or deletes every file of that kind, packs aren't touched.
- A file changed outside Tachytome while it's open is read again, your change is skipped with a warning.
- Disabled or deleted effects are deselected, chains using a preset that's gone say so when they're used.

## Preset files

| Kind               | Files  | Look like                      |
|--------------------|--------|--------------------------------|
| Resolution presets | `.res` | `vertical = 1080x1920 cover`   |
| Track presets      | `.trk` | `voice_mix = mix 2,3 "Voices"` |
| Effects            | `.eff` | `effect fade` ... `end`        |

- They live in `mpv/script-opts/tachytome/` and in [packs](packs.md), every file is read, in alphabetical order, `#` starts a comment.
- Names ignore case, the last of a name in a file wins with a warning, two files can each have their own.
- `file/name` picks one from a file, e.g. `mine/vertical`, a bare name picks the last file, so yours win over packs.
- `disabled` in front turns one off, it isn't listed and a bare name skips to the previous file that has it.

### Descriptions

The `#` lines right above a preset are its description, shown under the list while it's hovered:
```
# Vertical 9:16 for Shorts, Reels and TikTok
#
#   cuts the sides off
vertical = 1080x1920 cover
```

- Every comment line up to the first blank one, a bare `#` is an empty line, indentation after `# ` is kept.
- Presets with no blank line between them share the comment above the group, unless one has its own.
- A comment with a blank line under it, like a file's header, belongs to nothing.
- `# @key <text>` reads it from a [language file](translations.md), `<text>` and the lines under it are the fallback.

## Saving

`s` in the Resolution or Tracks list, or their Presets lists, saves the chain you have as a preset.

- Only asks for a name, checked as you type.
- Goes at the end of the file you saved to last, `user.res` or `user.trk` at first.
- A preset there with that name is replaced after asking.
- Presets in the chain are saved by name, so the new one follows them when they change.

## Editing

`e` opens a resolution or track preset in the Resolution or Tracks list, `n` an empty one, your own chain stays as it was.

- Name and Description sit on top, File too for a new one, they only change when you pick them.
- Descriptions take several lines with `Shift+Enter`.
- `s` saves, `Esc` asks to save, discard or keep editing when something changed.
- It's rewritten in place, keeping `disabled`, its comments and its spot in the file.
- Renaming asks to update what uses it.

### Effect Editor

Effects open here instead, the same rows on top and a row per line of the [effect](effects.md#writing-effects), a red `!` marks a line that isn't valid.

| Key                              | Does                                                           |
|----------------------------------|----------------------------------------------------------------|
| `a`                              | Adds a line after the cursor, with its defaults.               |
| `Enter`                          | Picks a value of the line to change, or Name/File/Description. |
| `e`                              | Types the whole line, or a `#` comment.                        |
| `d`                              | Deletes the line.                                              |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves the line.                                                |
| `s`                              | Saves, it needs at least one effect line.                      |
| `Esc`                            | Closes, asks when something changed.                           |

- Adding only asks for values with no default, like `video`'s filter, fades and ramps come with keyframes.
- Comments and blank lines are kept.

Enter on keyframes lists them, with the curve between each two:

| Key     | Does                                                          |
|---------|---------------------------------------------------------------|
| `Enter` | Changes the value or time, or picks the curve, `e` types one. |
| `a`     | Adds one after the cursor, as `value@time`.                   |
| `d`     | Deletes it, or resets the curve to linear.                    |
| `Esc`   | Back to the Effect Editor.                                    |
