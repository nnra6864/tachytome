# Your Own UI

The [tachytome daemon](devices.md) can do everything a render needs by itself, so Tachytome can work in any player, or from a script.<br>
Your UI sends a file, the marks and the options, the daemon does the rest with the same configs, presets and effects as in mpv.

mpv doesn't need any of this, Tachytome in it has all it needs.

## From a terminal

```sh
tachytome render clip.mkv --from 1:05 --to 1:20.5 --output "my cut.mkv"
tachytome render clip.mkv --preset sharing quality=30
```

| Argument           | Does                                                                  |
|--------------------|-----------------------------------------------------------------------|
| `--from`, `--to`   | Marks, in seconds or `1:02:03.5`. Missing is the start or the end.    |
| `--output`         | Name or [path](path.md) of the render.                                |
| `--preset`         | Turns on a [preset](presets.md), can be there more than once.         |
| `<option>=<value>` | Any [option](options.md).                                             |
| `--overwrite`      | Replaces a file that is there.                                        |
| `--accept-losses`  | Renders even if the [container](containers.md) has to drop something. |

- It queues the render and exits. `tachytome` shows how far it is.
- URLs work too, pages like YouTube need yt-dlp.

## From a program

Write a JSON file to `daemon/in/` in the [state dir](recovery.md), under another name first, then rename it to `<anything>.json`:

```json
{
    "type":     "make",
    "version":  1,
    "client":   4242,
    "id":       "0f8c1f3e-41aa-4c0e-9d0b-0123456789ab",
    "file":     "/videos/clip.mkv",
    "mark_in":  65,
    "mark_out": 80.5,
    "options":  { "quality": 30 }
}
```

The answer is in `daemon/answers/<id>.json`, with the output or why it can't be rendered, in your language.

| `type`     | Does                                                                                  |
|------------|---------------------------------------------------------------------------------------|
| `make`     | Queues a render, with `check` it only says what it would be.                          |
| `describe` | Lists the options with their names, descriptions, values and ranges, and the presets. |
| `join`     | [Joins](join.md) files into one, to play and mark.                                    |
| `cancel`   | Cancels a render, also one still being made.                                          |

- `daemon/queue.json` has the queue, `daemon/jobs/<id>.json` how far a render is.
- Start the daemon with `tachytome --exit-when-idle`, it does nothing if one runs already.
- All fields, answers and requests are in [DESIGN.md](https://github.com/nnra6864/tachytome-cli/blob/master/doc/DESIGN.md).
