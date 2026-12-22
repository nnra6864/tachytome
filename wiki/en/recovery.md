# Recovery

mpv crashed, or you closed it mid render? Nothing's lost.

Render queues are kept as files tied to mpv's PID.<br>
On start Tachytome looks for queues of an mpv that's no longer running and asks:

| Choice      | Does                                |
|-------------|-------------------------------------|
| **Recover** | Queues them again.                  |
| **Discard** | Throws them away, asks again first. |
| **Ignore**  | Leaves them for next time.          |

- Recovered renders wait paused, `P` in the [render queue](render-queue.md) starts them. With the [daemon](devices.md) running they go to its queue and render.
- Failed renders aren't recovered, their logs stay.
- Renders whose source isn't there, e.g. on a drive that isn't mounted, are asked about again next time.
- Renders of URLs that needed mpv's headers are skipped, headers are never saved.
- Sources still waiting to be trashed are offered too once no render needs them, **Trash**, **Keep** or **Ignore**.
- Unsaved changes in the Effect Editor, Menu Editor and preset editing are kept the same way, Recover reopens the editor with them.
- Broken queue and unsaved change files are kept as `.bad`.

## State dir

| System  | Dir                                                                 |
|---------|---------------------------------------------------------------------|
| Linux   | `$XDG_STATE_HOME/tachytome`, `~/.local/state/tachytome` without it. |
| Mac     | `~/Library/Application Support/tachytome`                           |
| Windows | `%LOCALAPPDATA%/tachytome`                                          |

| File                                                                          | Holds                                                                     |
|-------------------------------------------------------------------------------|---------------------------------------------------------------------------|
| `history.json`                                                                | Path history.                                                             |
| `resolution_history.json`, `tracks_history.json`, `tracks_names_history.json` | Chains and names you typed.                                               |
| `device_list.json`                                                            | The [Devices](devices.md) list.                                           |
| `firewall`                                                                    | The firewall rule Tachytome added, or not to ask.                         |
| `config_warnings`                                                             | The config mistakes not to ask about again.                               |
| `stats.json`                                                                  | [Stats](stats.md).                                                        |
| `stats.v1.json`                                                               | A copy of the stats from before 3.0.0.                                    |
| `version`                                                                     | The version that last ran, for [migrations](upgrading.md#migrations).     |
| `migration.json`                                                              | The changes of a migration that didn't finish, to undo them.              |
| `daemon/`                                                                     | The [daemon](devices.md)'s queue, pairings and `daemon.log`.              |
| `downloads/`                                                                  | Cuts downloaded from [pages](path.md#urls), until their renders are done. |
| `welcomed`, `help_used`, `update_seen`                                        | What Tachytome already showed you.                                        |
| `logs/`                                                                       | The last 20 failed render logs.                                           |
| Queue files                                                                   | Render queues, per mpv.                                                   |
| Draft files                                                                   | Unsaved changes in the editors, per mpv.                                  |
| Trash files                                                                   | Sources waiting to be trashed, per mpv.                                   |
| Process files                                                                 | Which running app an mpv is in, if it isn't mpv itself.                   |
