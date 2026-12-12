# Tachytome

Tachos (τάχος) – Speed<br>
Tome &nbsp;&nbsp;(τομή) &nbsp;– Cut

Keyboard Driven, AV1/H265/H264/Lossless, MPV Video Cutter.

<a href="https://youtu.be/PoyvYFPhrfI">
  <img src="assets/tachytome.webp" width="100%">
</a>

*Click the image to view a quick showcase of Tachytome capabilities.*

## Table of Contents

- [Why Tachytome?](#why-tachytome)
- [Installation](#installation)
- [Quickstart](#quickstart)
- [Wiki](#wiki)
- [Contributing](#contributing)
- [Donations](#donations)
- [AI](#ai)

## Why Tachytome?

Cutting clips was always an exhausting chore for me.<br>
I would clip something, navigate to it, open a video editor/cutting utility, drag and drop or paste the path, and so on.<br>
Now consider the fact I have ~1TB of clips.<br>
I built Tachytome to make cutting clips fun, easy and fast.<br>
You run into a good clip, and Tachytome is right there, ready to cut the important part with the settings of your choice.<br>
No more copying paths, no more external software with poor UX, it's all there, right in your video player.

## Installation

### Installer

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
- Offers installing the [effects and presets that come with Tachytome](wiki/packs.md), copied to `mpv/script-opts/tachytome/packs/tachytome/`.
- Asks for repo URLs of other [packs](wiki/packs.md#pack-manager) to install, one at a time, empty to move on.
- Offers the [`simple` menu](wiki/usage.md#menu) when `user.conf` doesn't pick one.
- Offers installing FFmpeg, yt-dlp, and gio or trash-cli on Linux, with your package manager, `brew` on Mac or `winget` on Windows.
- When Tachytome is already installed, it asks before reinstalling and moves the current install next to the scripts dir, your config is only touched to pick the menu.

To install manually instead, see [Installation](wiki/installation.md) in the wiki.

## Quickstart

- `t` to open the Tachytome menu.
- `g` and type in `10` to go to 10 seconds of your video.
- `i` to mark in.
- `g` and type in `90%` to go to 90% of your video.
- `o` to mark out.
- `g` and `i`/`o` to make sure mark in and out are good.
- `p` to set the name of your video.
- `Enter` to start the render.
- `r` then `q` to access the render queue.

Changes made in the menu, like the quality or the encoder, last the session, Load Current in the [Config Editor](wiki/config.md#config-editor) saves them.

## Wiki

Everything else is in the [wiki](wiki/index.md):
- [Installation](wiki/installation.md) and [Upgrading](wiki/upgrading.md)
- [Usage](wiki/usage.md), the menu and its keys, and [Interface](wiki/interface.md)
- [Go To](wiki/go-to.md), [Path](wiki/path.md), [Resolution](wiki/resolution.md), [Tracks](wiki/tracks.md), [Effects](wiki/effects.md) and the [Preset Manager](wiki/preset-manager.md)
- [Render Queue](wiki/render-queue.md) and [Screenshot](wiki/screenshot.md)
- [Config](wiki/config.md), [Options](wiki/options.md), [Menus](wiki/menus.md), [Packs](wiki/packs.md) and [Translations](wiki/translations.md)

## Contributing

If you are interested in contributing, feel free to just open a PR.<br>
The only thing I ask you to do is follow the [commit naming convention](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI is allowed as long as you fully review, understand and, most importantly, test the code.<br>
Releases and migrations are in [Contributing](wiki/contributing.md) in the wiki.

## Donations

Whilst Tachytome is entirely free, both as in speech and beer, I do highly appreciate donations as they are my only source of income.
- [Liberapay](https://liberapay.com/nnra6864/)
- [Ko-fi](https://ko-fi.com/nnra6864)

## AI

AI was heavily used in the making of Tachytome.<br>
As I am not yet familiar with Greek, I asked AI for Greek Eastern Orthodox words that would fit my app, and then combined the 2 suggestions.<br>
On top of that, AI wrote most of the code for me as I genuinely don't enjoy [Lua](https://www.lua.org/).<br>
To be precise:
1. I gave it my original [fish](https://fishshell.com/) script, [spc](https://github.com/nnra6864/Ricerland/src/branch/nous/.config/fish/functions/spc.fish).
2. Wrote instructions in pseudocode style that it translated to Lua.
3. Dictated the exact structure of the code.

In short, whilst AI did write the code itself, the logic/structure, README and the original idea came from me, not the AI.<br>
If that doesn't sit well with you, this repo is [CC0](https://creativecommons.org/publicdomain/zero/1.0/) licensed, so feel free to do whatever you want with the code and the idea, it's a gift.

# ☦

```
   Ὤ
 Ὁ   Ν
Ι̅Ϲ̅ │ Χ̅Ϲ̅
───┼───
ΝΙ │ ΚΑ
   ☦
```

Εἰς δόξαν τοῦ Θεοῦ<br>
*To the glory of God*

Τῇ Ὑπεραγίᾳ Θεοτόκῳ δόξα<br>
*Glory to the Most Holy Theotokos*

Δόξα τῷ Θεῷ πάντων ἕνεκεν<br>
*Glory to God for all things*

ΑΜΗΝ

☦
