# Go To

Go To, `g` in the menu, jumps to a typed time, or one relative to the current time or the marks.<br>
Set In and Set Out, `s-i` and `s-o`, take the same input.

## Keys

| Keybind | Action    | Description                        |
|---------|-----------|------------------------------------|
| i       | Go To In  | Go to Mark In, no Enter required.  |
| o       | Go To Out | Go to Mark Out, no Enter required. |
| Enter   | Go To     | Go to the typed in location.       |

## Prefix

You can prefix `+` or `-` to make go to relative to the current time.<br>
Prefix `[` or `]` to make it relative to Mark In or Mark Out instead, a sign after it goes before or after the mark, e.g. `[-5` is 5 seconds before Mark In.<br>
A lone `[` or `]` goes to the mark itself.

## HH:MM:SS.MS

This is arguably the most versatile format as you can do `30` to go to 30 seconds, but also `1:2.50` to go to 1 minute 2 seconds 500 milliseconds.

## Suffix

This is a convenient format to jump across minutes, hours etc.<br>
Instead of having to type `1:0`, you simply type `1m` to go to 1 minute.

| Suffix | Value       |
|--------|-------------|
| ms     | millisecond |
| s      | second      |
| m      | minute      |
| h      | hour        |
| d      | day         |
| f      | frame       |
| %      | percent     |

## In/Out

Press `i` or `o` inside the Go To prompt to instantly jump to Mark In or Mark Out.<br>
Their current values are listed right below the input.

## Examples

| Input  | Goes To             |
|--------|---------------------|
| `+30`  | 30 seconds ahead    |
| `2:0`  | 2 minutes           |
| `1:13` | 1 minute 13 seconds |
| `3m`   | 3 minutes           |
| `50ms` | 50 milliseconds     |
| `-60f` | 60 frames back      |
| `5%`   | 5%                  |
| `[+2s` | 2 seconds after In  |
| `]-1m` | 1 minute before Out |
