# Render Queue

`r-q` in the menu.<br>
Every render you start waits here, downloads of [pages](path.md#urls) too, running ones show their progress and time left, also in the top right.
With the tachytome daemon the queue is shared by every mpv, each shows the progress, and it keeps rendering after mpv closes.<br>
Finished ones are saved, counted in the [stats](stats.md) and their source trashed even if no mpv is open. A source that's playing in any mpv waits until you leave it.

| Key                              | Does                                                                                                                              |
|----------------------------------|-----------------------------------------------------------------------------------------------------------------------------------|
| `P`                              | Pauses or resumes, with the daemon also the renders of other mpvs.<br>On Windows without it only the queue.                       |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Moves a queued render, the running one stays first.                                                                               |
| `Enter`, `e`                     | [Edits](#editing) it.                                                                                                             |
| `p`                              | Changes its path, another container [asks first](containers.md) if it loses anything.                                             |
| `d`                              | Deletes it, asks first if that cancels a render or download or trashes the source.<br>Dismisses a failed one, keeping its source. |
| `r`                              | Retries a failed one with the same settings.                                                                                      |
| `l`                              | Shows a failed one's [log](#log).                                                                                                 |
| `/`                              | Searches.                                                                                                                         |

## Editing

`e` opens the menu with the render's settings, its source at Mark In, Save Changes puts it back.<br>
Esc goes back to your file and settings.

With other [devices](devices.md) there's a Device row, `D`, it pins the render to one of them, or `local` for this machine.

- The running render keeps going, unless you change something other than the path, Trash Source or stats, then it restarts.
- A render that finishes or comes up while you edit it waits for you.

## Same file

A render waits for the ones before it in the queue that use the same file, also on other [devices](devices.md):

| It                                | E.g.                                                                                                      |
|-----------------------------------|-----------------------------------------------------------------------------------------------------------|
| Overwrites a file they still read | You cut `a.mkv` and then `b` from `clip.mkv`, `b` saved over `clip.mkv`. `b` starts once `a.mkv` is done. |
| Writes the same file              | The last one queued stays.                                                                                |

- It also waits while you [edit](#editing) or pause the one before it, the renders after it go on.
- A failed one isn't waited for.
- Renders that only read the same file don't wait.
- While a queued render is going to overwrite a file, no new ones can be added from it, their marks would be for the old one.

## Failed renders

- They stay in the queue marked Failed, ffmpeg's error shows below the list.
- Their source is only trashed once they're retried and finish.
- Dismissing one keeps the source, even if another render of it wanted it trashed.
- One that couldn't be moved to its folder keeps its file with the daemon, `r` or a new path only moves it.
- Logs are saved in `logs` in the [state dir](recovery.md#state-dir), the last 20.

### Log

`l` shows the ffmpeg command and its whole error.

| Key                  | Does                                           |
|----------------------|------------------------------------------------|
| `Up`/`Down`, `j`/`k` | Scrolls a line.                                |
| `PgUp`/`PgDn`        | Scrolls a page, `Home`/`End` jump to the ends. |
| `c`                  | Copies the whole log, e.g. for an issue.       |
| `Esc`                | Back to the queue.                             |

## Closed mpv mid render?

No worries, see [Recovery](recovery.md).
