# Go To

`g` in the menu, type a time, Enter.<br>
Set In and Set Out, `s-i` and `s-o`, take the same input.

| Key     | Does                               |
|---------|------------------------------------|
| `i`     | Goes to Mark In, no Enter needed.  |
| `o`     | Goes to Mark Out, no Enter needed. |
| `Enter` | Goes to the typed time.            |

Mark In and Out are listed below the input.<br>
It only takes what a time can hold, pasting keeps just those characters.<br>
A mark typed between two frames can shift the video by up to half a frame against copied audio, marks set while playing are on a frame.

## Examples

| Input   | Goes to              |
|---------|----------------------|
| `30`    | 30 seconds           |
| `1:13`  | 1 minute 13 seconds  |
| `1:2.5` | 1 minute 2.5 seconds |
| `3m`    | 3 minutes            |
| `50ms`  | 50 milliseconds      |
| `5%`    | 5% of the video      |
| `+30`   | 30 seconds ahead     |
| `-60f`  | 60 frames back       |
| `[`     | Mark In              |
| `[+2s`  | 2 seconds after In   |
| `]-1m`  | 1 minute before Out  |

## Format

`[prefix][HH:MM:SS.MS or number][suffix]`

| Prefix | Relative to                                             |
|--------|---------------------------------------------------------|
|        | The start.                                              |
| `+`    | Now, ahead.                                             |
| `-`    | Now, back.                                              |
| `[`    | Mark In, a `+` or `-` after it goes after or before it. |
| `]`    | Mark Out, same.                                         |

| Suffix | Unit        |
|--------|-------------|
| `ms`   | millisecond |
| `s`    | second      |
| `m`    | minute      |
| `h`    | hour        |
| `d`    | day         |
| `f`    | frame       |
| `%`    | percent     |
