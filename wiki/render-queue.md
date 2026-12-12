# Render Queue

`r-q` in the menu lists the queued, running and failed renders, and downloads of [pages](path.md#urls).

| Keybind       | Action       | Description                                                                                |
|---------------|--------------|--------------------------------------------------------------------------------------------|
| Enter         | Pause/Resume | Pauses or resumes the current render and render queue.<br>Only the queue on Windows.       |
| Shift+Up/Down | Move         | Moves a queued render up or down, also K/J.<br>The running render stays first.             |
| e             | Edit         | Opens the menu with the render's settings, Save Changes puts it back in the queue.<br>Its source opens at Mark In, Esc goes back to your file and settings. |
| p             | Change Path  | Change output path, a failed render keeps it for its retry.<br>Another container [asks first](path.md#containers) if it loses anything, the active render keeps its own. |
| d             | Delete       | Deletes the item, asks first if it cancels a render or download, or trashes the source.<br>Dismisses a failed render, keeping its source. |
| r             | Retry        | Retry the failed render with the same settings.                                            |
| l             | Log          | Shows the failed render's ffmpeg command and its whole error.                              |
| /             | Search       | Search the queue by name, see [Lists](interface.md#search).                                |

The running render shows its progress and time left, also in the top right while rendering, downloads too.<br>
Editing the running render keeps it going, a change other than the path, Trash Source or stats restarts it.<br>
A render that finishes or comes up while being edited waits for the edit.<br>
A failed render stays in the queue marked Failed, with ffmpeg's error shown below the list when it's selected.<br>
Its source is only trashed once it's retried and finished, dismissing it keeps the source even if another render of it wanted it trashed.<br>
The log is also saved in the `logs` folder of the [state dir](#recovery), the last 20 are kept.

## Log

| Keybind   | Action | Description                                         |
|-----------|--------|-----------------------------------------------------|
| Up/Down   | Scroll | Scroll by a line, also j/k.                         |
| PgUp/PgDn | Page   | Scroll by a page, Home and End jump to either end.  |
| c         | Copy   | Copy the whole log, e.g. to paste it in an issue.   |
| Esc       | Close  | Back to the render queue.                           |

## Recovery

Tachytome survives crashes and accidental closes.<br>
Render queues are kept as files tied to the mpv PID, in the state dir: `$XDG_STATE_HOME/tachytome` or `~/.local/state/tachytome` on Linux, `~/Library/Application Support/tachytome` on Mac and `%LOCALAPPDATA%/tachytome` on Windows.<br>
The path history and the installed version live there too.<br>
On start, Tachytome looks for queues of an mpv that's no longer running and asks to recover, discard or ignore them, Discard asks again first.<br>
Failed renders aren't recovered, their logs stay in the `logs` folder.<br>
Unsaved changes in the Effect Editor, Menu Editor and Resolution or Tracks preset editing are kept the same way, Recover reopens the editor with them.
