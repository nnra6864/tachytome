# Tachytome

Tachos (τάχος) – Speed<br>
Tome &nbsp;&nbsp;(τομή) &nbsp;– Cut

Keyboard Driven, AV1/H265/H264/Lossless, MPV Video Cutter.

<a href="https://youtu.be/PoyvYFPhrfI">
  <img src="assets/tachytome.webp" width="100%">
</a>

*Click the image to view a quick showcase of Tachytome capabilities.*

## Why Tachytome?

Cutting clips was always an exhausting chore for me.<br>
I would clip something, navigate to it, open a video editor/cutting utility, drag and drop or paste the path, and so on.<br>
Now consider the fact I have ~1TB of clips.<br>
I built Tachytome to make cutting clips fun, easy and fast.<br>
You run into a good clip, and Tachytome is right there, ready to cut the important part with the settings of your choice.<br>
No more copying paths, no more external software with poor UX, it's all there, right in your video player.

## Features

- Mark in, mark out, Enter, the clip renders in the background while you keep watching.
- AV1, H265, H264 on the CPU or Nvidia, AMD and Intel GPUs, or lossless cuts that take a second.
- Frame accurate cuts, [Go To](wiki/en/go-to.md) like `1m`, `90%` or `[-5`.
- [Resolution](wiki/en/resolution.md) chains that scale, crop and remove black bars, e.g. `auto 720p`.
- [Tracks](wiki/en/tracks.md) you keep, drop, mix and rename, e.g. game and mic in one track.
- [Effects](wiki/en/effects.md) like fades and blurs, or any ffmpeg filter.
- A [render queue](wiki/en/render-queue.md) that survives crashes.
- Trashes the source once it's cut, if you want it to, I go through 1TB of clips that way.
- [Screenshots](wiki/en/screenshot.md) straight to the clipboard.
- URLs and YouTube work too.
- Your own [menus](wiki/en/menus.md), [presets](wiki/en/presets.md), [packs](wiki/en/packs.md) and [translations](wiki/en/translations.md), English and Serbian included.

## Installation

Linux, Mac:
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

Windows (PowerShell):
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

It offers FFmpeg and the rest when they're missing, manual installs are in [Installation](wiki/en/installation.md).

## Quickstart

`t` opens the menu, then:

| Key       | Does                     |
|-----------|--------------------------|
| `g` `10`  | Goes to 10 seconds in.   |
| `i`       | Marks in.                |
| `g` `90%` | Goes to 90%.             |
| `o`       | Marks out.               |
| `p`       | Names the output.        |
| `Enter`   | Renders it.              |

Everything else is in the [wiki](wiki/en/index.md).

## Contributing

If you are interested in contributing, feel free to just open a PR.<br>
The only thing I ask you to do is follow the [commit naming convention](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI is allowed as long as you fully review, understand and, most importantly, test the code.<br>
More in [Contributing](wiki/en/contributing.md).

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
