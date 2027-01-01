# Join

Makes one video out of clips that overlap, like replays saved shortly after each other, without the repeated part.<br>
`J` in the menu opens the list, with the playlist's files by the time they were saved and the current one picked.

| Key                              | Does                                              |
|----------------------------------|---------------------------------------------------|
| `a`                              | Finds and picks clips that overlap with this one. |
| `Tab`/`0`-`9`                    | Picks a clip or leaves it out.                    |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves it.                                         |
| `Enter`                          | Joins the picked clips and opens the result.      |
| `/`                              | Searches.                                         |
| `Esc`                            | Stops what's running, or closes.                  |

Then cut it like any other video.

- Nothing is encoded, a join takes a few seconds and as much space as its clips without the repeated parts.
- Picked clips say how they connect to the one above, e.g. `1:38 overlap` or `0:14 apart`.
- Clips that don't overlap are put end to start.
- A clip that's all inside another one is left out.
- Each clip is a chapter, so mpv's chapter keys jump to where they meet.
- Renders are named like the first clip and go where its renders would.
- `J` on a joined video opens the list with its clips, to change it.

## After joining

- Next goes to the file after its clips, `join_next=clip` goes to its next clip instead.
- The joined video is temporary, it's deleted once you leave it and no render needs it, `J` makes it again.
- Trash Source trashes all its clips, once the last render using them finishes and you leave it.
- `d` in the menu trashes them right away.
- A clip that changed in the meantime stays.

## What can be joined

- Clips need the same container, video format and size, and the same audio tracks.
- Overlaps are found when the clips have the same data, like replays from one recorder, not ones encoded again.
- Overlapping clips need FFmpeg 5.0 or newer.
- Only local files, no URLs.
