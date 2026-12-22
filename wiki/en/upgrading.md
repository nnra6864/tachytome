# Upgrading

## Update

`u` in [Settings](settings.md) updates Tachytome to the `version` option, restart mpv after.

| `version` | Installs                                                        |
|-----------|-----------------------------------------------------------------|
| `latest`  | The release marked Latest, or the highest version tag. Default. |
| `master`  | That branch, any branch name works.                             |
| `3`       | The newest 3.x.x.                                               |
| `2.1`     | The newest 2.1.x.                                               |
| `1.2.5`   | Exactly 1.2.5.                                                  |

- Tags look like `v1.2.5` or `1.2.5`, others like `v2.0-rc1` are skipped.
- `v` in Settings lists `master`, `latest`, the other branches and every release, e.g. `2  newest 2.x.x, now 2.0.0`, `/` searches.
- Picking another version there asks to update right away, the Config Editor only sets it.
- Updates that cross a major version, e.g. `2.4.1 -> 3.0.0`, say so before installing, older versions warn they're unsupported.
- [Packs](packs.md) with updates are listed in the same confirm and updated after Tachytome.
- The [daemon](devices.md) is updated in the same confirm if it was installed for you, one installed for everyone is updated by the installer or [`tachytome update`](#the-daemon). A running one is replaced once it restarts.
- `update_check=yes` checks in the background when the menu first opens, the daemon installed for you too, says so once per version and shows it next to Update.

### Where it updates from

| Install                            | Updates from                                                                         |
|------------------------------------|--------------------------------------------------------------------------------------|
| Git clone                          | Its remote, `origin` when detached at a release, switching to the branch or release. |
| Inside another repo, e.g. dotfiles | The server it was installed from, GitHub if it isn't known.                          |
| No git                             | The server it was installed from, GitHub if it isn't known.                          |

- The Latest release is asked from GitHub, GitLab and Forgejo/Gitea hosts, others fall back to the highest tag.
- Uncommitted changes or local commits the update would throw away are listed first.
- Without git, files you changed are listed first, ones you added stay and a failed update puts the old version back.<br>
  Installed before 3.0.0? The first update can't tell which you changed and says so.

### The daemon

`tachytome update` in a terminal updates only the [daemon](devices.md), for machines without mpv.

- Installs the newest release with the same major version, after asking and checking it against `SHA256SUMS`.
- It remembers where it was downloaded from, `u` uses that too. `tachytome update https://example.com/me/tachytome-cli` switches to another server.
- Installed for everyone, it asks for your `sudo` password. On Windows run it as admin.
- One that's running stays the old one until it restarts, Ctrl+C and `tachytome`, or `systemctl --user restart tachytome` if it starts at login.

## Migrations

When a new version changes the config format, the first start after updating shows what changes and asks:

| Choice                | Does                                                 |
|-----------------------|------------------------------------------------------|
| **Migrate**           | Converts your config, the old files stay as `.bak`.  |
| **Skip, start fresh** | Uses the new defaults, the old files stay as `.bak`. |
| **Later**             | Asks again next start, uses the defaults until then. |

If mpv dies or the disk fills up in the middle, everything goes back to how it was and it asks again next start.<br>
The version it last ran is kept in the [state dir](recovery.md#state-dir).

### 2.0.0 -> 3.0.0

Options:
- `user.conf` replaces `tachytome.conf` and `default.conf` for options, the defaults come from Tachytome itself, see [Config](config.md).
- The other lines of `tachytome.conf` and the ones you uncommented in `default.conf` move to `user.conf`, `default.conf` is deleted.
- `tachytome.conf` keeps only `configs=`, with `user` where your options were, e.g. `configs=work,user`.<br>
  Options both above and below it? It lists them and asks whether `user.conf` loads first or last.
- `default` leaves `configs=`, its lines load before the configs when it was first, after them otherwise, commented out when it was off.
- `combine_audio`, `combined_audio_only`, `combined_audio_name`, `audio_tracks` and `video_tracks` become one [`tracks`](tracks.md) chain.<br>
  E.g. `audio_tracks=1,3` with `combine_audio=yes` becomes `tracks=keep 1,3 mix "Combined" at 1`.<br>
  The mix keeps its old name, `Combined` when unset, Combined Only becomes `keep @mixes`.<br>
  Split over several configs, each gets the chain they made together up to it.
- `language=sr` becomes `sr-Latn`, `sr` is Cyrillic now.
- Interrupted render queues are converted too.
- Old [stats](stats.md) stay in the totals, new ones count a source once, when it's trashed.
- Skip keeps `tachytome.conf` and `default.conf` as `.bak`, starts with an empty `user.conf` and leaves the old track options, ignored with a warning.

Menus:
- Menus move out of the configs into [`.menu` files](menus.md), `menu mine { ... }` becomes `mine.menu`, names taken by Tachytome's get `old_`.
- Rebinds like `menu R render` go to a new `user.menu` built on your selected menu, which gets selected.
- The `configs` action is now `config_manager`.
- `simple` is `default` showing only what cutting needs, the other keys still work. Its own keys are gone, e.g. Encoder is `v-e`, not `e`.
- Settings opens straight from `s-s`, menus that changed its old submenu get the 2.0.0 items back so they stay the same.

Presets and effects:
- `default.eff`, `default.res` and `default.trk` are deleted, they come as the [`tachytome` pack](packs.md) now.
- Ones you added or changed move to `user.eff`, `user.res` or `user.trk`, ones you turned on or off stay that way in the pack.
- `effects_presets=blur_fade`, the old default, goes to `user.conf` if you never set it.
- Skip keeps them as `.bak`.
- The pack is installed either way, `d` in the [Pack Manager](packs.md#pack-manager) deletes it, Enter there gets it back.

Daemon:
- Asks once whether to install the [tachytome daemon](devices.md), after a No opening Devices asks again.

### 1.0.0 -> 2.0.0

- `mpv/script-opts/tachytome.conf` becomes `mpv/script-opts/tachytome/user.conf`, only options you changed are kept.<br>
  Lines already in `user.conf`, e.g. from the installer, stay and win over the old ones.
- `combine_audio`, `first_audio_only` and `combined_audio_name` become a [`tracks`](tracks.md) chain, options that no longer exist are dropped.
- Everyone moves to the new `default` menu, `selected_keymap` is dropped.
- Your keymaps become menus, `keymap mine ... end` turns into `menu mine { ... }`.<br>
  `ignore` becomes `none`, `base builtin`/`base default` become `base simple`, `base nested` becomes `base default`.<br>
  Keymaps named like a builtin menu get `old_`, flat rebinds like `keymap r render` become `menu r render`.
- `tachytome-effects.conf` becomes `.eff` files, effects you added or changed go to `custom.eff`.
- `effects_presets=blur_fade`, the old default, goes to `user.conf` if you never set it.
- Path history, stats and queues move from `~/.local/share/tachytome` to `~/.local/state/tachytome` on Linux.
- A git install that 1.0.0's updater left on `master` switches to the latest release when that's the same commit.
