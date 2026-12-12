# Installation

## Installer

The installer puts Tachytome in your mpv scripts dir and offers installing what's missing.

- Linux, Mac
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

- Windows (PowerShell)
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

- Installs into the dir mpv reads its config from, `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv` or `~/.config/mpv`, the Flatpak dir when that's your only mpv, and `portable_config` next to `mpv.exe`, `$MPV_HOME` or `%APPDATA%/mpv` on Windows.
- Clones the release marked Latest on GitHub with git, offering to install git when it's missing, and downloads the release archive from GitHub otherwise.
- Offers installing the [effects and presets that come with Tachytome](packs.md), copied to `mpv/script-opts/tachytome/packs/tachytome/`.
- Asks for repo URLs of other [packs](packs.md#pack-manager) to install, one at a time, empty to move on.
- Offers the [`simple` menu](usage.md#menu) when `user.conf` doesn't pick one.
- Offers installing FFmpeg, yt-dlp, and gio or trash-cli on Linux, with your package manager, `brew` on Mac or `winget` on Windows.
- When Tachytome is already installed, it asks before reinstalling and moves the current install next to the scripts dir, your config is only touched to pick the menu.

To install manually instead, get the dependencies and clone the repo or add it as a submodule.

## Dependencies

- [mpv](https://mpv.io/) 0.33 or newer, 0.40 or newer for pasting into text inputs.
- [ffmpeg](https://ffmpeg.org/) - needed for all the video operations.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) - optional, needed for rendering [pages](path.md#urls) like YouTube.
- [gio](https://www.gtk.org/docs/architecture/glib)/[trash](https://github.com/andreafrancia/trash-cli) - needed on Linux for trashing files.
- [wl-clipboard](https://github.com/bugaevc/wl-clipboard) on Wayland or [xclip](https://github.com/astrand/xclip) on X11 - needed on Linux for copying [screenshots](screenshot.md).

*gio is preinstalled on most distributions*

- Arch
```sh
sudo pacman -S ffmpeg yt-dlp
```

- Mac
```sh
brew install ffmpeg yt-dlp
```

- Windows
```sh
winget install -e --id Gyan.FFmpeg
winget install -e --id yt-dlp.yt-dlp
```

## Clone

You may clone the repo directly to your config:

- Unix
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

- Windows (PowerShell)
```powershell
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

## Submodule

If you are source controlling your dotfiles, consider adding Tachytome as a submodule:

- Unix
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

- Windows (PowerShell)
```powershell
git submodule add ../../nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

> [!NOTE]
> `../../` in the link makes git use the same server as your root repo.<br>
> For example, if your dotfiles are hosted on `https://github.com/name/dotfiles`, double `../` will make it go up twice in the URL, ending up with `https://github.com/`, and then appending `nnra6864/tachytome` to that, resulting in `https://github.com/nnra6864/tachytome`
