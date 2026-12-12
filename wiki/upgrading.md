# Upgrading

## Update

`u` in [Settings](config.md#settings) updates Tachytome to the `version` option with git, or from the GitHub archive, restart mpv after.<br>
Updates that cross a major version, e.g. `2.4.1 -> 3.0.0`, are pointed out before installing.<br>
[Packs](packs.md#pack-manager) with updates are listed in the same confirm and updated after Tachytome, or on their own when it's up to date.<br>
The `version` option takes:
- `latest`, the default, the release marked Latest, or the highest version tag when there's no release.
- A branch name, e.g. `master`, following that branch.
- A full or partial version, pinning the highest version tag it matches, e.g. `3` for the newest 3.x.x, `2.1` for the newest 2.1.x, or `1.2.5` for exactly 1.2.5.

Version tags look like `v1.2.5` or `1.2.5`, others like `v2.0-rc1` are skipped.<br>
Its list, in the Config Editor or the `version` menu action, shows `latest`, the branches and every release with its partial versions, each partial one noting the release it installs now, e.g. `2  newest 2.x.x, now 2.0.0`.<br>
A git clone reads them from the remote of the current branch, or `origin` when it's detached at a release, and asks that remote's host which release is Latest.<br>
GitHub and Forgejo/Gitea hosts are supported, other hosts fall back to the highest version tag.<br>
Without git, everything comes from the GitHub repo.<br>
Updating through git switches the checkout to the branch, or detaches it at the release.<br>
If that throws away uncommitted changes or commits that are only on your computer, the update lists them and asks first.<br>
Only Tachytome's own git repo is updated through git, a script dir inside another repo, like your dotfiles, is updated from GitHub instead.

## Migrations

Tachytome remembers the version it last ran in the state dir, see [Recovery](render-queue.md#recovery).<br>
When a new version changes the config format, the first start after updating shows what will change and asks:

- **Migrate** converts your config, keeping the old files next to it with a `.bak` extension.
- **Skip, start fresh** uses the new defaults, keeping the old files as `.bak` too.
- **Later** asks again on the next start, using the defaults until then.

### 1.0.0 -> 2.0.0

- `mpv/script-opts/tachytome.conf` becomes `mpv/script-opts/tachytome/user.conf`.<br>
  Only options you changed from the 1.0.0 defaults are kept, `combine_audio`, `first_audio_only` and `combined_audio_name` become a [`tracks`](tracks.md) chain, and options that no longer exist are dropped.
- Everyone moves to the new `default` menu, `selected_keymap` is dropped.<br>
  Your own keymaps become menus, e.g. `keymap mine ... end` turns into `menu mine { ... }`, with `ignore` becoming `none` and `base builtin` or `base default` becoming `base simple`, `base nested` becoming `base default`.<br>
  Keymaps named like a builtin menu get an `old_` prefix, and flat rebinds like `keymap r render` become `menu r render`.
- `mpv/script-opts/tachytome-effects.conf` is replaced by `.eff` files in `mpv/script-opts/tachytome/`, effects you added or changed go to `custom.eff`.
- Path history, stats and render queues move from `~/.local/share/tachytome` to `~/.local/state/tachytome` on Linux.
- A git install that 1.0.0's updater left on `master` switches to the latest release when that's the same commit.

### 2.0.0 -> 3.0.0

- `combine_audio`, `combined_audio_only`, `combined_audio_name`, `audio_tracks` and `video_tracks` become one [`tracks`](tracks.md) chain in the same config file, e.g. `audio_tracks=1,3` with `combine_audio=yes` becomes `tracks=keep 1,3 mix "Combined" at 1`, first like the old combined track.
- `combined_audio_name` moves into the mix, `Combined` when it wasn't set, so the track keeps its old title, e.g. `mix "Voice"`, and Combined Only becomes `keep @mixes`.
- Interrupted render queues are converted too, Skip leaves the old options in place, where they're ignored with a warning.
- The `configs` menu action is renamed to `config_manager` in your menus.
- `simple` is `default` showing only what cutting needs, the other keys still work.
- Settings is no longer a submenu, `s-s` opens it directly.<br>
  A menu built on either that changes their Settings submenu, e.g. `s-s settings { m none }`, gets the 2.0.0 Settings items back at the top of that block, so it stays as it was.
- `default.eff`, `default.res` and `default.trk` are deleted, the effects and presets that come with Tachytome are installed as the `tachytome` [pack](packs.md) instead.<br>
  Ones you added or changed move to `user.eff`, `user.res` or `user.trk`, ones you turned on or off stay that way in the pack.<br>
  `effects_presets=blur_fade`, the old default, goes to `user.conf` when you never set it.<br>
  Skip keeps them as `.bak` and doesn't install the pack.
- `user.conf` replaces `tachytome.conf` and `default.conf` for options, the defaults come from Tachytome itself, see [Config](config.md).
- The other lines of `tachytome.conf` and every line you uncommented in `default.conf` move to `user.conf`, then `default.conf` is deleted.
- `default` is dropped from `configs=`, the lines from `default.conf` load before the configs when `default` was the first enabled config, after them otherwise.<br>
  When `default` wasn't enabled, they're moved commented out.
- `tachytome.conf` keeps only the `configs=` line, with `user` where the line was, e.g. `configs=work,user` when your options were below it.<br>
  When there were options both above and below it, the migration lists them and asks whether `user.conf` loads first or last.
- Skip also keeps `tachytome.conf` and `default.conf` as `.bak` and starts with an empty `user.conf`.
- Menus move out of the configs into their own [`.menu`](menus.md) files, e.g. `menu mine { ... }` becomes `mine.menu`, one named like a menu that comes with Tachytome gets an `old_` prefix.<br>
  Rebinds like `menu R render` go to a new `user.menu` built on the selected menu, which is selected instead.
