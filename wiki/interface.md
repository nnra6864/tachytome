# Interface

## Text Inputs

| Keybind                 | Action      | Description                                                                |
|-------------------------|-------------|----------------------------------------------------------------------------|
| Left/Right              | Move        | Move the cursor by one character.                                          |
| ctrl+Left/ctrl+Right    | Move Word   | Move the cursor by one word.                                               |
| Home/End, ctrl+a/ctrl+e | Start/End   | Jump to the start or end of the text.                                      |
| Backspace               | Delete      | Delete the character before the cursor.                                    |
| Delete                  | Delete      | Delete the character after the cursor.                                     |
| ctrl+Backspace, ctrl+w  | Delete Word | Delete the word before the cursor.                                         |
| ctrl+Delete             | Delete Word | Delete the word after the cursor.                                          |
| ctrl+u                  | Delete All  | Delete the whole input.                                                    |
| ctrl+v, ctrl+shift+v    | Paste       | Paste the clipboard at the cursor.                                         |
| shift+Insert            | Paste       | Paste the clipboard at the cursor.                                         |
| Shift+Enter             | New Line    | Start a new line, where it's allowed.                                      |

Any character your keyboard types works, letters with diacritics and Cyrillic included, and so does the numpad, its Enter too.<br>
Go To only takes what a time can contain, a paste keeps just those characters.<br>
Pasting needs mpv 0.40 or newer.<br>
While Tachytome is open, held keys repeat `key_repeat_rate` times a second after `key_repeat_delay` ms, mpv's own settings come back when it closes.

Inputs show the current value and a hint on the accepted format below the prompt.<br>
Submitting an empty input resets to the default where there is one, e.g. the source FPS for FPS or the default path for Path, otherwise it keeps the current value.<br>
Shift+Enter only works in inputs that take several lines, the description when [editing a preset](preset-manager.md#editing-presets) for now, the rest stay on one line.

Words end at whitespace and separators like `-`, `_`, `/`, `\`, `.`, `,`, `:`, `;` and brackets, e.g. ctrl+Backspace on `~/Videos/my_clip` leaves `~/Videos/my_`.<br>
The cursor is a bar by default, set `cursor_style` to `bar`, `underline` or `block` to change it.<br>
It's drawn above the text, the block also redraws the character under it on top, in the inverse of the cursor color by default.<br>
See the Input Cursor options in the [Config Editor](config.md#config-editor) for its colors and glow.

## Lists

| Keybind     | Action        | Description                                     |
|-------------|---------------|-------------------------------------------------|
| Up/k        | Navigate Up   | Navigates to item above, the top wraps around.  |
| Down/j      | Navigate Down | Navigates to item below, the bottom wraps around. |
| 0-9         | Select        | Selects the item number, `0` is the 10th.       |
| /           | Search        | Search the list by name.                        |

Inputs like the Path prompt use ctrl+k/ctrl+j instead, since plain letters are typed into the input.

Every menu lists its keys under Keys, a line each for moving around, Tab, Enter and Esc, the menu's own actions, export and import, and other screens, each always in the same spot.<br>
Up/Down, and Esc when it only goes back or closes, aren't listed.<br>
Number keys are shown next to the first 10 items of lists that have them, the rest are reached with Up/Down.<br>
Lists put what's rarely needed last, so with wrapping it's only a few Up presses away from the top.<br>
Enter acts on the row under the cursor, toggling it where Tab does and editing it elsewhere, `s` saves.<br>
Tab toggles too, and number keys toggle by number where the list has them.<br>
The Effects, Resolution and Tracks Lists close with Esc, keeping what you changed.<br>
The tracks and move pickers edit one layer, Enter keeps the picks and Esc cancels them.<br>
Loading another file while they're open redraws them for it, a tracks picker or prompt from the old file goes back to the Tracks List of the new one, a Resolution prompt stays and shows sizes for the new file.

### Search

Search opens a `/` line under the list title, the list stays and hides what doesn't match as you type, ignoring case, then:
- Enter with one match, or one exact name, selects it, e.g. `/av1` picks `av1` even though `nv_av1` also matches.
- Enter with several matches stops typing and keeps them shown, numbered from 1, to pick with the usual keys.
- Enter with no matches clears the search.
- Up/Down stop typing and move through the matches.
- Esc while typing, or on the kept matches, clears the search and shows the whole list again.

Selecting a match picks it, edits the option in the Config Editor, toggles the effect, config or a preset in the Preset Manager, uses the resolution or track preset, or moves to the render or row.<br>
Rows can't be moved until the search is cleared.<br>
Effects are searched as `file/name`, so `/mine/` lists the effects in `mine.eff` and `/fade` picks `fade`.<br>

## Dialogs

Esc closes any prompt or dialog without changing anything, Enter picks a dialog's first choice.<br>
A dialog whose choice changes things you can't see from it lists them dim under its choices, one per line, Up/Down or j/k scroll a long list.

## Hints

Once you know your way around, `tips=no` hides the hints under inputs, the descriptions under lists and the configs dir in Settings, and `key_hints=no` hides the Keys at the bottom of lists, inputs and dialogs.
