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

It finds your mpv config dir, installs the latest release and asks about the rest:

| Step         | What it does                                                                                                                                                                  |
|--------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Where        | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, Flatpak's dir when that's your only mpv.<br>Windows: `portable_config` next to `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`. |
| Tachytome    | Clones the release marked Latest with git, offers to install git, downloads the release archive without it.                                                                   |
| Packs        | Offers the [`tachytome` pack](packs.md), the effects and presets that come with Tachytome.<br>Then asks for repo URLs of other packs, empty moves on.                         |
| Menu         | Offers the [`simple` menu](menu.md) when your `user.conf` doesn't pick one.                                                                                                   |
| Dependencies | Offers FFmpeg, yt-dlp and gio or trash-cli on Linux, with your package manager, `brew` or `winget`.                                                                           |
| Reinstall    | Asks first, moves the old install next to the scripts dir, only touches your config to pick the menu.                                                                         |

## Dependencies

Only needed for [manual](#manual) installs, the [installer](#installer) offers them.<br>
Except mpv and the clipboard tools, those are always on you.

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

Keeping your dotfiles in git? Add it as a submodule instead:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` makes git use the same server as your dotfiles.<br>
> `https://github.com/name/dotfiles` goes up twice to `https://github.com/`, then adds `nnra6864/tachytome`.
