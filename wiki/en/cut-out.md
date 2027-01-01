# Cut Out

Leaves parts out of the render, as many as you want.<br>
Mark the part with `i` and `o`, then press `x` in the menu. The marks go back to the whole video, so cut out first, then mark what to render.

`X` opens the list, with the cursor on the cut-out nearest to where you are, so `X`, `Enter` brings that one back.

| Key                   | Does                                                           |
|-----------------------|----------------------------------------------------------------|
| `Enter`/`Tab`/`0`-`9` | Toggles the cut-out, off means the part is back in the render. |
| `d`                   | Deletes it.                                                    |
| `Esc`                 | Goes back.                                                     |

- Playback skips them, seek into one to see what's in there.
- Each one is a chapter, so mpv's chapter keys jump to them.
- Cut-outs that touch or overlap become one.
- Every track is cut at the same times, chapters and subtitles move along.
- Effect times go by the video without the cut-outs.
- They reset with the marks when another file loads, queued renders keep theirs.
- Needs FFmpeg 5.0 or newer.

## Lossless Cut

- What's after a cut-out can only start on a keyframe, so it ends on the one before, the list shows where. Playback still skips all of it.
- Without a keyframe to end on it's too short, the render keeps that part. It works again with Lossless Cut off.
