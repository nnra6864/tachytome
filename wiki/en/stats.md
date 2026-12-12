# Stats

How much space and time cutting saved you, because why not.<br>
`S` in the menu toggles the overlay, they also show after every render.

| Stat        | Is                                    |
|-------------|---------------------------------------|
| Input Size  | Size of the sources.                  |
| Output Size | Size of the renders.                  |
| Saved Size  | The difference.                       |
| Input Time  | Length of the sources.                |
| Output Time | Length of the renders.                |
| Saved Time  | The difference.                       |
| Render Time | Time spent rendering.                 |

## What counts

| `stats_scope` | Counts                                                                        |
|---------------|-------------------------------------------------------------------------------|
| `trashed`     | Sources Tachytome trashed, each once with all its renders. Default.           |
| `all`         | Every render, a source cut 3 times counts 3 times, URLs included.             |

Render Time always counts every render.<br>
The idea behind `trashed`: a source you cut and trashed is space you actually got back.

## Options

| Option                 | Does                                            |
|------------------------|-------------------------------------------------|
| `show_stats_screen`    | Shows them after a render, `stats_osd_time` seconds. |
| `show_stats_terminal`  | Prints them to the terminal after a render.     |
| `show_stats_with_menu` | Shows the overlay with the menu, `S` hides it for the session. |

They're kept in `stats.json` in the [state dir](recovery.md#state-dir), local files and URLs in their own totals.
