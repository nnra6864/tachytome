# Path

`p` in the menu names the output.<br>
A plain name goes to `output_dir`, `~/Videos/tachytome` by default, the full path shows below the input as you type.

| Input         | Goes to                                                                                       |
|---------------|-----------------------------------------------------------------------------------------------|
| `CutClip`     | `~/Videos/tachytome/CutClip.mkv`                                                              |
| `~/CutClip`   | `~/CutClip.mkv`                                                                               |
| `/CutClip`    | `/CutClip.mkv`                                                                                |
| `./CutClip`   | Next to the source.                                                                           |
| `../CutClip`  | `~/Videos/CutClip.mkv`, the parent of `output_dir`.                                           |
| `CutClip.mp4` | An mp4, the extension wins over `container` for that render, see [Containers](containers.md). |

| Prefix | Relative to                                    |
|--------|------------------------------------------------|
|        | `output_dir`.                                  |
| `~`    | Home, your user dir on Windows.                |
| `/`    | Root.                                          |
| `./`   | The source's dir, mpv's working dir for a URL. |
| `../`  | The parent of `output_dir`.                    |

`Up`/`Ctrl+k` and `Down`/`Ctrl+j` go through the paths you used before, kept across restarts.

## Default name

- The source's name, or the title an app sets with mpv's `force-media-title`.
- `suffix`, ` Remuxed` by default, is added only next to the source, so it never overwrites it.
- Spaces become `space_replacement`, `_` by default, empty removes them.
- Overwriting a file, the source included, trashes the old one once the render finishes.

## Display

Paths are shown short to keep the menu narrow, the full path is always what gets used.

| `file_path_display` | Shows                                                                 |
|---------------------|-----------------------------------------------------------------------|
| `absolute`          | `/home/me/Videos/clips/test.mkv`                                      |
| `full`              | `~/Videos/clips/test.mkv`                                             |
| `short`             | `~/Vid/cli/test.mkv`, folders cut to `file_path_dir_length`. Default. |
| `last`              | `test.mkv`                                                            |

Under the source's dir it's `./`, under home `~/`, whichever's shorter.

## URLs

| Source                                          | Renders                                                        |
|-------------------------------------------------|----------------------------------------------------------------|
| Media URLs, e.g. `https://example.com/clip.mp4` | Like a file, named after mpv's title.                          |
| Pages mpv plays through yt-dlp, e.g. YouTube    | Downloads the cut in the best quality first, then like a file. |
| `appending://`, still downloading               | From the file, or the renamed one once `.part` is gone.        |

- The headers, user agent and referrer mpv sends go to ffmpeg too.
- Headers are never saved, so a [recovered](recovery.md) render that needs them is skipped.
- yt-dlp is the one mpv uses, with its `ytdl-raw-options`, or the one on your PATH.<br>
  Missing, rendering a page offers to install it and carries on, no restart.
- Downloads show in the [render queue](render-queue.md), `d` cancels one, and they're deleted once their renders are done.
- URLs are never trashed.
