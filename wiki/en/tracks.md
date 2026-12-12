# Tracks

Picks, mixes, renames and reorders the tracks of the output.<br>
`T` in the menu opens the Tracks list, the chain every file starts with is the `tracks` option, empty keeps every track.

Only the file's own tracks count, external audio loaded into mpv isn't rendered.

## Tracks List

| Key                              | Does                                                                                 |
|----------------------------------|--------------------------------------------------------------------------------------|
| `Tab`/`0`-`9`                    | Keeps or drops the track.                                                            |
| `Enter`                          | Opens the layer's [picker](#pickers), types the chain or opens Presets.              |
| `a`                              | Adds a layer, `mix`, `keep`, `drop`, `move` or Type..., its picker opens right away. |
| `e`                              | Types the layer, replacing it.                                                       |
| `r`                              | Renames the track or mix, empty restores its name.                                   |
| `o`                              | Moves the track to a position, or sets a mix's position.                             |
| `p`                              | Opens [Presets](#presets).                                                           |
| `s`                              | [Saves](preset-manager.md#saving) the chain as a preset.                             |
| `d`                              | Deletes the layer.                                                                   |
| `x`                              | Expands a preset into its layers.                                                    |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves the layer or track.                                                            |
| `v`                              | Shows the video tracks, `a` goes back to audio.                                      |

It has two parts:
- **Tracks**, what's left before the Combine Audio tail, toggling one writes a trailing `drop`, so Combine Audio mixes the ones that are on.
- **Layers**, your chain, a `!` marks the one that fails.

- The title counts tracks in and out, e.g. `3 in > 1 out`.
- Tracks show their title, codec, channels and language, mixes what they're mixed from.
- Numbers are positions, the ones the chain uses, so after `drop 2` the file's third track is 2.
- Hovering a layer shows the tracks after it and where each comes from, e.g. `source 1` or `mix Desktop+Mic`.<br>
  `layer_preview=no` keeps Tracks and shows each layer's result next to it instead.
- `o` and `Shift+Up/Down` on a track write a `move` layer before the tail, renumbering the layers after it so they keep the same tracks.
- `r` on a track writes a `rename` layer before the tail, on a mix it renames the mix and everything using its name.
- Names and chains you typed are kept in a history, `Up`/`Down` in the input.
- `tracks_type=video` opens on video.

### Pickers

Enter on a layer opens its picker, listing the tracks present at that layer, `Tab`/`0`-`9` toggles one.

| Layer  | ON means | Writes                                                                                                            |
|--------|----------|-------------------------------------------------------------------------------------------------------------------|
| `keep` | Kept     | The ones on, e.g. `keep 1,3`, `keep all` when all are.                                                            |
| `drop` | Kept     | The ones off, e.g. `drop 2`, so it works on files with more tracks.                                               |
| `mix`  | Mixed    | The ones on, `m` switches to All except, writing the ones off, e.g. `mix -2`. `r` renames, `o` sets the position. |

- All mixes and All sources pick the whole group, `@mixes` or `@sources`.
- `a` types tracks to pick, e.g. `1,2,5`, `Voice`, `@mixes` or `-2`, even ones the file doesn't have, shown as `not in file`.
- `Enter` keeps the picks, `Esc` cancels them, and the layer too when `a` just added it.
- A `move` layer opens the move picker, `o` moves the track to a position, empty puts it back, `Shift+Up/Down` moves it a place.

## Chain

Each layer works on what the ones before it left.

| Layer                        | Does                                                                               |
|------------------------------|------------------------------------------------------------------------------------|
| `keep <list>`                | Keeps only these.                                                                  |
| `drop <list>`                | Drops these.                                                                       |
| `mix [list] ["name"] [at N]` | Adds a mix of the list, or of every kept track, at position N, the end by default. |
| `rename <track> "name" ...`  | Sets titles, e.g. `rename 1 "Game" 3 "Mic"`.                                       |
| `move <track> at N ...`      | Moves tracks to position N.                                                        |
| `video <list>`               | Video tracks kept, `video none` renders audio only.                                |
| `combined`                   | A [preset](#presets), its layers run in place.                                     |

### Lists

| List                 | Means                                                            |
|----------------------|------------------------------------------------------------------|
| `1,3`                | Tracks 1 and 3.                                                  |
| `Voice,4`            | The track named Voice and track 4.                               |
| `all`, `none`        | Everything, nothing.                                             |
| `@mixes`             | Every mix so far.                                                |
| `@sources`           | Every track of the file still there.                             |
| `-2,-5`, `all -2,-5` | Everything but 2 and 5, keeps working on files with more tracks. |
| `-2,5`               | Same as `-2,-5`, a leading `-` excludes the whole list.          |

- Numbers are positions in what's left, from 1, so in `drop 1 keep 2` the 2 is the file's third track.
- Names don't shift like numbers do, renamed tracks can be used by their new name, e.g. `rename 1 "Game" mix Game,3`.
- Names need quotes with spaces or when they read like something else, e.g. `drop "Mix"`, `keep "Mix 2",1`.
- `move` reads all its numbers before moving, `move 3 at 1 1 at 4` moves the 3rd and 1st as they were.

### Mixes

- Unnamed mixes are `Mix`, `Mix 2`..., names are unique, can't hold `"`, `,` or `#` or start with `@`.
- A mix of one track is that track renamed, copied as is.
- A mix of nothing is skipped, numbers the file doesn't have too, so a chain works on any file.
- `all` later on includes earlier mixes, `mix mix all` mixes the sources again with the first mix, louder.
- The first mix is the default track.
- Mixes use the Audio Encoder, or their first track's codec with `copy`.

### Combine Audio

Combine Audio and Combined Only in the [Audio](menu.md#audio) submenu add or remove a trailing `mix "Combined" at 1` and `keep @mixes`.

- Any trailing mix without a list counts, whatever its name.
- They see inside a trailing preset too, so they're ON for `combined_only`, changing one writes its layers out.

## Examples

| Chain                         | Desktop, Discord and Mic become                         |
|-------------------------------|---------------------------------------------------------|
| `mix keep @mixes`             | One track, all 3 mixed.                                 |
| `rename 1 "Game" drop 2`      | Desktop titled Game, and Mic.                           |
| `mix -2 "Voice" at 1`         | Voice, Desktop and Mic mixed, first, then the 3 tracks. |
| `keep 1,3 mix`                | Desktop, Mic and the 2 mixed.                           |
| `mix 1,3 "Voice" mix Voice,2` | The 3 tracks, Voice, then Voice and Discord mixed.      |
| `drop 2 video none`           | Desktop and Mic, no video.                              |

## Presets

Named chains in `.trk` files, one per line:
```
combined      = mix "Combined" at 1
combined_only = mix "Combined" keep @mixes
voice_mix     = mix 2,3 "Voices" at 1
disabled audio_only = video none
```

- Use them wherever a layer can start, e.g. `drop 2 combined`, they can use other presets.
- A preset can hold `video` too, it applies unless a later `video` replaces it.
- Numbers in a preset are positions in what came before it, like anywhere else.
- Names can't hold spaces, `=`, `/`, `"`, `,` or `#`, be an op word, `all`, `none`, `at` or a number, or start with `-` or `@`.
- Tracks named like a preset need quotes, e.g. `keep "combined"`, unless the preset is disabled.
- In the list a preset is one layer, Enter or `e` types it.
- Files, `disabled`, `file/name` and descriptions work like every other preset, see [Preset Manager](preset-manager.md#preset-files).

The [`tachytome` pack](packs.md) comes with `first_only`, `audio_only`, `combined` and `combined_only`, plus a disabled `voice_mix` to turn on.
