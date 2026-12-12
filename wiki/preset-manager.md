# Preset Manager

| Keybind | Action | Description                                                              |
|---------|--------|--------------------------------------------------------------------------|
| Tab/0-9 | Toggle | Enable or disable the preset under the cursor, or by number, Enter too.  |
| e       | Edit   | [Edit](#editing-presets) one of your presets or effects.                 |
| n       | New    | Make a new preset or effect in the [editor](#editing-presets).           |
| d       | Delete | Delete the preset, asks first.                                           |
| R       | Reset  | Delete your own files of that kind, asks first.                          |
| Esc     | Back   | Go back to the list it was opened from.                                  |

`m` in the Resolution and Tracks Presets lists and in the Effects List opens it, listing every preset of that kind, the disabled ones too, under the file it's in, each with ON or OFF, and the chain for resolution and track presets.<br>
It's numbered and searchable like the other lists, searched as `file/name`.<br>
Every change is written to the file right away, Esc just goes back.<br>
- Toggling adds or removes [`disabled`](resolution.md#resolution-presets) in front of the preset's line, the rest of the file stays as it is.
- Deleting removes the preset's lines, an effect's whole block, and its comment above when the comment and the preset stand alone between blank lines, so a comment over a group of presets stays.
- A file left with no presets, enabled or disabled, is deleted.
- Reset offers to empty `user.res`, `user.trk` or `user.eff`, or to delete every file of that kind, [packs](packs.md) aren't touched.<br>
  It lists the presets in each of your files, Enter picks the first choice.<br>
  Selected effects from a deleted file are deselected, a chain using a preset that's gone says so when it's used.

Presets from [packs](packs.md) are listed and changed like your own, under `pack/file`.<br>
- A file changed outside Tachytome while the manager is open is read again instead of written, the change is skipped with a warning.
- An effect that gets disabled or deleted is deselected, a chain using a disabled or deleted preset says so when it's used.

## Saving Presets

`s` in the Resolution or Tracks List, or in their Presets lists, saves the chain you have now as a [resolution](resolution.md#resolution-presets) or [track](tracks.md#track-presets) preset, asking only for its name, checked as you type, and it can't be used in the chain itself.<br>
It goes at the end of the file you saved to last, `user.res` or `user.trk` at first, a preset there by that name is replaced after asking.<br>
Presets used in the chain are saved by name, so the new one follows them when they change.<br>
The file and the [description](#preset-descriptions) are set when [editing](#editing-presets) it.

## Editing Presets

`e` in the [Preset Manager](#preset-manager) opens one of your resolution or track presets in the Resolution or Tracks List, `n` opens an empty one, built layer by layer like your own chain, which stays as it was.<br>
Name and Description rows sit on top, a new one also has File, they only change when you pick them, the description takes several lines with Shift+Enter.<br>
`s` saves right away, a new one asks for a name if it has none, Esc asks to save, discard or keep editing when anything changed.<br>
The preset is rewritten in place, keeping `disabled`, its comments and its place in the file.<br>
Renaming a preset asks to update what uses it.

For effects `e` and `n` open the Effect Editor, the same rows on top and a row per line of the [block](effects.md#effects-list) below, a red `!` marks a line that isn't valid:

| Keybind      | Action    | Description                                                            |
|--------------|-----------|------------------------------------------------------------------------|
| a            | Add       | Add an atom or setting after the cursor, with its default values.      |
| Enter        | Edit      | Pick one of the line's values to change, or the Name/File/Description. |
| e            | Type      | Type the whole line, or a `#` comment.                                 |
| d            | Delete    | Delete the line.                                                       |
| Shift+Up/K   | Move Up   | Move the line up.                                                      |
| Shift+Down/J | Move Down | Move the line down.                                                    |
| s            | Save      | Save it right away, it needs at least one atom.                        |
| Esc          | Close     | Close, asking to save, discard or keep editing when it changed.        |

Only values with no default are asked for when adding, like the filter of `video`, fades, ramps and animations come with keyframes, older lines written with `duration` show its row.<br>
Values can use `{param}` and the `{d}`, `{st}` and `{duration}` vars, comments and blank lines in the block are kept.

Enter on keyframes opens them, a row per keyframe and the curve between each two:

| Keybind | Action | Description                                                                |
|---------|--------|----------------------------------------------------------------------------|
| Enter   | Edit   | Change the keyframe's value or time, or pick the curve, `e` types one.     |
| a       | Add    | Add a keyframe after the cursor, typed as `value@time`.                    |
| d       | Delete | Delete the keyframe, or reset the curve to linear.                         |
| Esc     | Back   | Back to the Effect Editor, with the line changed.                          |

## Preset Descriptions

The `#` lines right above a preset or effect are its description, shown dim under the list, above the keys, while it's hovered in the Presets lists, the [Preset Manager](#preset-manager) and the [Effects List](effects.md#effects-list):
```
# Vertical 9:16 for Shorts, Reels and TikTok
#
#   cuts the sides off
vertical = 1080x1920 cover
```
- It's every comment line up to the first blank line above, a bare `#` is an empty line in it, indentation after `# ` is kept.
- Presets written one after another with no blank line between share the comment above the group, unless one has its own comment right above it.
- A comment with a blank line under it, like a file's header, belongs to no preset.
- A first line of `@key <text>` reads the description from a language file key, `<text>` and the lines under it are used when the key is missing, e.g. `# @my_vertical Vertical 9:16`, see [Translations](translations.md).
- An effect's name works the same way, `label @key <text>`, and so do the names of its params, `param_label <key> @key <text>`.
