# Interface

Keys that work the same on every screen.<br>
Each screen lists its own at the bottom, under Keys.<br>
`Backspace` works like `Esc` everywhere but in inputs.

## Lists

| Key              | Does                                       |
|------------------|--------------------------------------------|
| `Up`/`k`         | Up, the top wraps around.                  |
| `Down`/`j`       | Down, the bottom wraps around.             |
| `0`-`9`          | Picks the item by number, `0` is the 10th. |
| `Enter`          | Acts on the row, toggles it or edits it.   |
| `Tab`            | Toggles the row, where rows toggle.        |
| `Shift+Up`/`K`   | Moves the row up, where rows move.         |
| `Shift+Down`/`J` | Moves the row down.                        |
| `s`              | Saves, where there's something to save.    |
| `/`              | [Search](#search).                         |
| `Esc`            | Back.                                      |

- Only the first 10 items get numbers, the rest are a few Up/Down away.
- Rarely needed rows sit last, so they're a few Up presses from the top.
- The Effects, Resolution and Tracks lists keep what you changed when you close them.
- Loading another file while one is open redraws it for that file.

### Search

`/` filters the list as you type, ignoring case.

| Key         | Does                                                                                                                                                            |
|-------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Enter`     | One match, or one exact name, picks it, e.g. `/av1` picks `av1`, not `nv_av1`.<br>Several matches keeps them, numbered from 1.<br>No matches clears the search. |
| `Up`/`Down` | Stops typing, moves through the matches.                                                                                                                        |
| `Esc`       | Clears the search.                                                                                                                                              |

- Picking a match does what Enter on it would.
- Rows can't be moved while searching.
- Presets and effects are searched as `file/name`, so `/mine/` lists everything in `mine.eff`.

## Inputs

| Key                                      | Does                                                     |
|------------------------------------------|----------------------------------------------------------|
| `Left`/`Right`                           | Moves by a character.                                    |
| `Ctrl+Left`/`Ctrl+Right`                 | Moves by a word.                                         |
| `Home`/`End`, `Ctrl+a`/`Ctrl+e`          | Jumps to the start or end.                               |
| `Backspace`/`Delete`                     | Deletes a character before or after.                     |
| `Ctrl+Backspace`, `Ctrl+w`               | Deletes the word before.                                 |
| `Ctrl+Delete`                            | Deletes the word after.                                  |
| `Ctrl+u`                                 | Clears the input.                                        |
| `Ctrl+v`, `Ctrl+Shift+v`, `Shift+Insert` | Pastes, needs mpv 0.40+.                                 |
| `Up`/`Ctrl+k`, `Down`/`Ctrl+j`           | Goes through the history, where there is one, e.g. Path. |
| `Shift+Enter`                            | New line, only in descriptions.                          |
| `Enter`                                  | Submits, empty resets to the default where there is one. |
| `Esc`                                    | Cancels.                                                 |

- Anything your keyboard types works, diacritics, Cyrillic and the numpad included.
- Below the input sits the current value and a hint on what it takes.
- Words end at whitespace, brackets and `-_/\.,:;`, so `Ctrl+w` on `~/Videos/my_clip` leaves `~/Videos/my_`.
- The cursor is `cursor_style`, `bar`, `underline` or `block`, see [Input Cursor](options.md#input-cursor).

## Dialogs

| Key          | Does                                      |
|--------------|-------------------------------------------|
| `1`-`9`      | Picks that choice, each shows its number. |
| `Enter`, `y` | Picks the first choice.                   |
| `Esc`, `n`   | Cancels, nothing changes.                 |

A dialog that changes things you can't see lists them under its choices, `Up`/`Down` scroll a long list.<br>
Anything destructive asks first, there's no undo.

## Help

| Key   | Does                                             |
|-------|--------------------------------------------------|
| `?`   | In the menu, waits for a key and shows its docs. |
| `?`   | Anywhere else, shows that screen's docs.         |
| `Esc` | Cancels, before you pick a key.                  |

- A submenu's key shows that submenu, `?` inside it shows its items, keys like `r-q` wait for the rest.
- Opens the wiki site in your browser, at the release or `master` you have installed, forks open their forge at your commit, GitHub, GitLab, Forgejo/Gitea or cgit.<br>
  A page that isn't there falls back to the next link, the site's `master` last.<br>
  `help_viewer=mpv` shows it right in mpv instead, offline, `Up`/`Down` scroll, `c` copies.
- The first `?` asks which one and saves it as `help_viewer`.
- The menu and screens with docs show `? help` as the last hint, until you first use it, see `help_hint`.
- Inputs don't take `?`, you might be typing one.

## Held keys

While Tachytome is open, held keys repeat `key_repeat_rate` times a second after `key_repeat_delay` ms.<br>
mpv's own repeat comes back once it closes.

## Hints

Know your way around? `tips=no` hides the hints and descriptions, `key_hints=no` hides the Keys.
