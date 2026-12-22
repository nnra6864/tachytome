# Installation

## Installer

Linux, Mac:
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

Windows (PowerShell):
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

It finds your mpv config dir and opens a screen with every choice set, `j`/`k` move, Enter changes a row, `i` installs, `u` uninstalls, `q` quits.<br>
Without a terminal it installs the defaults, the daemon for your user included, and no packages.

| Row                      | What it does                                                                                                                                                                                                                                                                                                                                         |
|--------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Version                  | `master`, `latest` (the default) or a release, saved as [`version`](upgrading.md#update).                                                                                                                                                                                                                                                            |
| mpv dir                  | Where it goes, the one found under Where by default, Path at the bottom takes one you type, e.g. a portable mpv.                                                                                                                                                                                                                                     |
| Method                   | `clone`, a `submodule` of the repo your mpv config is in, committing only that, or an `archive` without git. Reinstalling a submodule switches it in place, unpushed commits stop it.                                                                                                                                                                |
| Server                   | `github.com`, a host, `host/user` or a repo URL.<br>An existing submodule starts on the one it uses, another one changes its URL.                                                                                                                                                                                                                    |
| Relative                 | Submodules only, when the parent repo is on the same server, uses a relative URL.                                                                                                                                                                                                                                                                    |
| Daemon                   | The daemon [Devices](devices.md) needs, `tachytome-cli` from the same server, checked against its `SHA256SUMS`.<br>`user` is `~/.local/bin`, `%LOCALAPPDATA%/Programs/tachytome` on Windows, the default, no sudo.<br>`system` is `/usr/local/bin`, `%ProgramFiles%/tachytome`, needs sudo or admin.<br>`off` removes it, only this machine renders. |
| Autostart                | Off by default, starts the daemon at login, only needed on a machine that renders for others.<br>A systemd user service or desktop autostart entry, a LaunchAgent on Mac, a Startup shortcut on Windows.                                                                                                                                             |
| Updates                  | On by default, checks for updates when the menu first opens, saved as [`update_check`](upgrading.md#update).                                                                                                                                                                                                                                         |
| Language                 | `auto` or a language, saved as `language`.                                                                                                                                                                                                                                                                                                           |
| Menu                     | `default` or the [`simple` menu](menu.md), saved as `selected_menu`.                                                                                                                                                                                                                                                                                 |
| Presets                  | The [`tachytome` pack](packs.md), the effects and presets that come with Tachytome.                                                                                                                                                                                                                                                                  |
| Packs                    | Enter adds a pack by repo URL, `d` clears them.                                                                                                                                                                                                                                                                                                      |
| winget                   | Windows, installs winget when it's missing, repairs it when it doesn't run.                                                                                                                                                                                                                                                                          |
| mpv, FFmpeg, yt-dlp, git | Installs what's missing with your package manager, `brew` or `winget`.<br>mpv is `shinchiro.mpv` on Windows, with a Start menu shortcut, `stolendata-mpv` on Mac.<br>Without git it downloads the release archive.                                                                                                                                   |
| Trash, Clipboard         | Linux, trash-cli and wl-clipboard or xclip, whichever fits your session.                                                                                                                                                                                                                                                                             |
| Where                    | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, Flatpak's dir when that's your only mpv.<br>Windows: `portable_config` next to `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`.                                                                                                                                                                        |
| Reinstall                | Replaces it only once the download worked, a failed one leaves it as it was.<br>Backs it up next to the scripts dir when it has local changes.                                                                                                                                                                                                       |
| Uninstall                | Removes Tachytome, the daemon and the [firewall rule](devices.md#firewall) it added, asks whether to keep your config and state dir.<br>Backs it up like Reinstall when there are local changes, unpushed commits or stashes, and lists the changed files first.<br>Says when the daemon is still rendering, uninstalling stops that.                |

## Dependencies

Only needed for [manual](#manual) installs, the [installer](#installer) offers them all.<br>
Missing FFmpeg is offered on start, yt-dlp on the first page render, Linux installs through `pkexec` or shows the command to copy.

| Dependency                                                                                                   | Needed for                                               |
|--------------------------------------------------------------------------------------------------------------|----------------------------------------------------------|
| [mpv](https://mpv.io/) 0.33+                                                                                 | Everything, 0.40+ to paste into inputs.                  |
| [FFmpeg](https://ffmpeg.org/)                                                                                | Everything.                                              |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp)                                                                   | Optional, processing [pages](path.md#urls) like YouTube. |
| [gio](https://www.gtk.org/docs/architecture/glib) or [trash-cli](https://github.com/andreafrancia/trash-cli) | Trashing on Linux, gio is preinstalled on most distros.  |
| [wl-clipboard](https://github.com/bugaevc/wl-clipboard) or [xclip](https://github.com/astrand/xclip)         | [Screenshots](screenshot.md) on Linux, Wayland or X11.   |

Arch:
```sh
sudo pacman -S ffmpeg yt-dlp
```

Mac:
```sh
brew install ffmpeg yt-dlp
```

Windows:
```powershell
winget install -e --id Gyan.FFmpeg
winget install -e --id yt-dlp.yt-dlp
```

## Manual

Get the [dependencies](#dependencies), then clone it into your mpv scripts dir.

Linux, Mac:
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

Windows (PowerShell):
```powershell
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

### Submodule

Keeping your dotfiles in git? Add it as a submodule instead.<br>
The installer does this when you pick `submodule` as Method, or by hand:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` makes git use the same server as your dotfiles.<br>
> `https://github.com/name/dotfiles` goes up twice to `https://github.com/`, then adds `nnra6864/tachytome`.
