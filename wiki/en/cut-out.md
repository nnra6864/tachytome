# Cut Out

Leaves parts out of the render, as many as you want.<br>
Press `x` in the menu where the part starts and `x` again where it ends, the next `x` starts another one. Mark In and Mark Out stay as they are.

`X` opens the list, newest first, so `X`, `d` drops the last one. One you started but didn't end is on top.

| Key                   | Does                                                           |
|-----------------------|----------------------------------------------------------------|
| `Enter`/`Tab`/`0`-`9` | Toggles the cut-out, off means the part is back in the render. |
| `d`                   | Deletes it.                                                    |
| `Esc`                 | Goes back.                                                     |

- Playback skips them, seek into one to see what's in there.
- Each one is a chapter, so mpv's chapter keys jump to them.
- A render doesn't start while one has no end, end it or delete it.
- Cut-outs that touch or overlap are rendered as one.
- Every track is cut at the same times, chapters and subtitles move along.
- Effect times go by the video without the cut-outs.
- They reset with the marks when another file loads, queued renders keep theirs.
- Needs FFmpeg 5.0 or newer, also on the [device](devices.md) that renders it.

## Lossless Cut

- What's after a cut-out can only start on a keyframe, so it ends on the one before, the list shows where. Playback still skips all of it.
- Without a keyframe to end on it's too short, the render keeps that part. It works again with Lossless Cut off.
