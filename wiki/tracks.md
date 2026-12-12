# Tracks

The `tracks` option sets the chain every loaded file starts with, layers applied in order, empty keeps every track.<br>
Each layer works on the tracks the ones before it left, an op word starts a new layer.<br>
Change it on the fly in the [Tracks List](#tracks-list) and with Combine Audio and Combined Only in Audio.

| Layer                         | Does                                                                       |
|-------------------------------|----------------------------------------------------------------------------|
| `keep <list>`                 | Keeps only these tracks.                                                   |
| `drop <list>`                 | Drops these tracks.                                                        |
| `mix [list] ["name"] [at N]`  | Adds a track mixed from the list, or from the kept tracks without one.     |
| `rename <track> "name" ...`   | Sets the title of tracks or mixes, e.g. `rename 1 "Game" 3 "Mic"`.        |
| `move <track> at N ...`       | Moves tracks or mixes to position N, shifting the rest.                    |
| `video <list>`                | The video tracks kept, dropping all of them renders audio only.            |
| `combined`                    | A [preset](#track-presets), runs its layers in place.                      |

- Lists are comma separated track numbers or names, `all` or `none`, e.g. `1,3` or `Voice,4`.
- `@mixes` and `@sources` are the mixes and the file's own tracks present at that layer, so `keep @mixes` keeps just the mixes.
- A `-` excludes, `-2,-5` and `all -2,-5` keep everything but 2 and 5, which keeps working when a file has more tracks.
- A `-` at the start of a list excludes the whole list, so `-2,5` means `-2,-5`, Tachytome writes it the second way.
- Track numbers are positions in the tracks the layers before left, from 1, so in `drop 1 keep 2` the 2 is the file's third track, and after `mix at 1` the file's first track is 2.
- Editing or moving a layer can change what the numbers after it point at, names don't change, the Tracks List renumbers later layers itself when it moves a track.
- A `move` layer reads all its numbers before moving anything, so `move 3 at 1 1 at 4` moves the 3rd and the 1st track as they were.
- Numbers the file doesn't have are skipped, a mix of no tracks is skipped too, so a chain works on any file.
- A mix of one track is that track under the mix's name, copied as is, so `mix keep @mixes` works on a file with one track.
- A renamed track gets the new title in the render, and later layers can use the new name, e.g. `rename 1 "Game" mix Game,3`, its number still works too.
- `at N` puts the mix at output position N, the end by default.
- Unnamed mixes are `Mix`, `Mix 2`, ..., names are unique, can't hold `"`, `,` or `#` and can't start with `@`.
- In lists a name needs quotes when it holds spaces or reads like something else, `all`, `none`, a number, an op word or a preset, e.g. `drop "Mix"` or `keep "Mix 2",1`.
- `all` in a later layer includes earlier mixes, so `mix mix all` mixes the source tracks again together with the first mix, making them louder in it.
- The first mix is the default track, mixes use the Audio Encoder, or the codec of their first track with `copy`, the rest is copied unless something needs re-encoding.
- Combine Audio and Combined Only add or remove a trailing `mix "Combined" at 1` and `keep @mixes`, so the mix comes first and is named Combined like before 3.0.0.<br>
  Any trailing mix without a track list counts as Combine Audio, whatever its name.<br>
  They see the tail inside a trailing preset too, so they show ON for `combined_only`, changing one there writes the preset's layers out in its place.

| Chain                         | Desktop, Discord and Mic                                                   |
|-------------------------------|----------------------------------------------------------------------------|
| `mix keep @mixes`             | One track with all 3 mixed.                                                |
| `rename 1 "Game" drop 2`      | Desktop titled Game, and Mic.                                              |
| `mix -2 "Voice" at 1`         | Voice, Desktop and Mic mixed, first, then the 3 tracks.                    |
| `keep 1,3 mix`                | Desktop, Mic and the 2 mixed.                                              |
| `mix 1,3 "Voice" mix Voice,2` | The 3 tracks, Voice, then Voice and Discord mixed.                         |
| `drop 2 video none`           | Desktop and Mic, no video.                                                 |

## Tracks List

| Keybind      | Action    | Description                                                              |
|--------------|-----------|--------------------------------------------------------------------------|
| Tab/0-9      | Toggle    | Keep or drop the track under the cursor, or with that number, Enter too. |
| Enter        | Edit      | Open the layer's picker, type the chain or open Presets.                 |
| a            | Add       | Add a layer after the selected one, or at the end.                       |
| p            | Presets   | Open the Presets list from any row.                                      |
| s            | Save      | [Save the chain](preset-manager.md#saving-presets) as a new preset, from any row.         |
| e            | Type      | Type the selected layer, replacing it.                                   |
| r            | Rename    | Rename the track or mix, empty restores its own name.                    |
| o            | Position  | Move the track to a position, or set the mix's output position.          |
| d            | Delete    | Delete the layer.                                                        |
| x            | Expand    | Replaces the preset with its own layers.                                 |
| Shift+Up/K   | Move Up   | Move the layer or track up, before the one above.                        |
| Shift+Down/J | Move Down | Move the layer or track down, after the one below.                       |
| v            | Video     | Show the video tracks.                                                   |
| Esc          | Close     | Close the list.                                                          |

The list shows your [`tracks`](#tracks) chain in two parts, updating live as you change it:
- **Tracks**, the ones the chain leaves before its trailing Combine Audio `mix` and `keep @mixes`, toggling one drops or restores it through a trailing `drop` layer, so Combine Audio mixes the ones that are on.
- **Layers**, a `!` marks the layer that fails.

Hovering a layer previews it in place of Tracks, titled e.g. `After mix -2`, listing the tracks left after that layer in order, with where each one comes from, e.g. `source 1` or `mix Desktop+Mic`.<br>
Hovering the last layer shows what gets rendered, moving back up to Tracks brings the toggles back.<br>
With `layer_preview=no` Tracks always stays, and each layer shows its result next to it instead, a mix the tracks it mixes, e.g. `mix -2 -> Mix = Desktop+Mic`, the rest the tracks left after it.<br>
A layer added with `a` gets the cursor once it's kept.<br>

The Chain row, the whole chain as one line, sits under the layers.<br>
The Presets row under it shows the [preset](#track-presets) in use, its list shows each preset's chain and the `in > out` it gives, numbered and searchable like the other lists.<br>
In it 0-9/Enter adds the preset after the selected layer or at the end, where it gets the cursor, `m` opens the [Preset Manager](preset-manager.md) and `s` [saves the chain](preset-manager.md#saving-presets) as a new preset.<br>
With no presets left the list says so, `m` and `s` still work there.<br>
A preset is one layer in the list, hovering it shows the tracks after all of its layers, Enter or `e` types it, a mix from it is renamed through a `rename` layer.<br>

The title shows how many tracks go in and out, e.g. `3 in > 1 out`.<br>
Each track shows its title, codec, channels or size and language, mixes show the tracks they're mixed from.<br>
Tracks and mixes are numbered by their position, the number the chain uses there, so with `drop 2` before them the file's third track is 2.<br>
`0` is the 10th track, tracks past it have no number key, reach them with Up/Down and toggle them with Tab.<br>
`o` on a track, mixes included, adds it to a `move` layer right before the Combine Audio tail, e.g. `move 3 at 1` puts track 3 first, empty takes it out again, the layers after it are renumbered so they keep the same tracks.<br>
Shift+Up/Down on a track moves it one place the same way, the `move` layer is rewritten with as few moves as give that order.<br>
`a` offers `mix`, `keep`, `drop` and `move`, or Type... to write layers yourself, a picked layer opens its picker right away.<br>
`r` on a track adds it to a `rename` layer right before the Combine Audio tail, on a mix it renames the mix, and later layers using the old name follow it.<br>
Rename and the mix's name share a history of names you've used, Up/Down in the prompt goes through it.<br>
The tracks picker lists the tracks present at that layer, Tab/0-9 toggles one, ON is what stays for `keep` and `drop` and what's mixed for `mix`:
- `keep` writes the ones that are on, e.g. `keep 1,3`, and `keep all` when they all are.
- `drop` writes the ones that are off, e.g. `drop 2`, which keeps working on files with more tracks.
- `mix` starts on Include, writing the ones that are on, `m` switches to All except, writing the ones that are off, e.g. `mix -2`, `r` renames the mix and `o` sets its output position.
- All mixes and All sources under the tracks pick the whole group, writing `@mixes` or `@sources`, toggling one of its tracks after that picks the rest of the group one by one, they're hidden in All except.
  They show ON whenever every track of the group is, toggling one then turns the whole group off.
- `a` types tracks to pick, e.g. `1,2,5`, `Voice`, `@mixes` or `-2` to turn one off, so a layer can pick tracks the file doesn't have, or with no file loaded.
  Those show below the tracks as `not in file`, toggling one off keeps it listed until the picker closes, with no file All mixes and All sources always show.

Its `in > out` count updates as you pick, Enter keeps the picks, Esc cancels them, and cancels the layer too when `a` just added it.<br>
A `move` layer opens the move picker instead, listing the tracks in the order the layer leaves them, a moved one showing where it was, e.g. `was 3`.<br>
`o` there moves the track under the cursor to a position, empty puts it back, Shift+Up/Down moves it one place, the layers after it are renumbered so they keep the same tracks, Enter keeps the moves and Esc cancels them.<br>
The chain and layer inputs show the result while typing and share a history kept across restarts.<br>
`v` shows the video tracks as a plain toggle list, `a` goes back to audio, set `tracks_type=video` to open on video.<br>
Only the file's own tracks are listed, external audio files loaded into mpv aren't part of the render, dropping every video track renders audio only.

## Track Presets

Presets are named chains in `.trk` files in `mpv/script-opts/tachytome/` and in [packs](packs.md).<br>
Every `.trk` file is read in alphabetical order, one preset per line as `name = chain`, `#` starts a comment:
```
combined      = mix "Combined" at 1
combined_only = mix "Combined" keep @mixes
voice_mix     = mix 2,3 "Voices" at 1
disabled audio_only = video none
```
- A preset name works anywhere a layer can start, e.g. `combined_only`, `drop 2 combined` or `voice_mix audio_only`, and can use other presets.
- A preset can hold audio layers and `video` together, its `video` applies unless a `video` after it replaces it.
- Track numbers in a preset are positions in what the layers before it left, like anywhere else in the chain.
- Names ignore case and can't hold spaces, `=`, `/`, `"`, `,` or `#`, be an op word, `all`, `none`, `at` or a number, or start with `-` or `@`.
- A track or mix named like a preset needs quotes in lists, e.g. `keep "combined"`.
- In one file the last of a name wins with a warning, the same name in two files is fine, `file/name` picks a specific one, e.g. `mine/combined`, a bare name picks the last file, so yours win over [packs](packs.md).
- The Tracks List opens them with `p` or the Presets row, 0-9/Enter adds one to the chain, `s` there or in the Tracks List saves the chain as one.
- `disabled` before a preset turns it off, e.g. `disabled audio_only = video none`, removing it turns the preset back on.<br>
  A disabled preset isn't listed, a bare name skips it for the previous file that defines it, using it says it's disabled, and tracks named like it don't need quotes.
- The `#` lines right above a preset are its [description](preset-manager.md#preset-descriptions).

The [`tachytome`](packs.md) pack comes with `first_only`, `audio_only`, `combined` and `combined_only`, the last two like Combine Audio and Combine Audio with Combined Only with the mix named `Combined`, and a disabled example to turn on in the [Preset Manager](preset-manager.md): `voice_mix`.
