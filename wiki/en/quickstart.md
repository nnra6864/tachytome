# Quickstart

Open a video, the first one shows which key opens Tachytome. Then:

| Key       | Does                                          |
|-----------|-----------------------------------------------|
| `t`       | Opens the Tachytome menu.                     |
| `g` `10`  | Goes to 10 seconds in, Enter confirms.        |
| `i`       | Marks in.                                     |
| `g` `90%` | Goes to 90% of the video.                     |
| `o`       | Marks out.                                    |
| `g` `i`   | Goes to Mark In to check it, `g` `o` for Out. |
| `p`       | Names the output, e.g. `funny_clip`.          |
| `Enter`   | Renders it.                                   |
| `r-q`     | Shows the render queue.                       |

That's it, the clip is in `~/Videos/tachytome/funny_clip.mkv`.

> [!NOTE]
> `trash_source=yes` by default, the source goes to the trash once its renders finish and playback moves on to the next file.<br>
> That's how I go through 1TB of clips, turn it off in settings or the menu with `t` if that's not you.

## How the menu works

- Every key lives in the Tachytome menu, so nothing clashes with mpv's own binds.
- `s-i` means `s` then `i`, Esc steps back out of a half typed key or a submenu.
- The title shows where you are, e.g. `< Tac/Video >`.
- Every screen lists its keys at the bottom.
- Changes made in the menu, like the quality or the encoder, only last the session.<br>
  Load Current in the [Config Editor](settings.md#config-editor) saves them.

Next up: the full [Menu](menu.md), [Go To](go-to.md) and [Path](path.md).
