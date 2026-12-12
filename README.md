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
  - [Installer](#installer)
  - [Dependencies](#dependencies)
  - [Clone](#clone)
  - [Submodule](#submodule)
  - [Upgrading](#upgrading)
- [Usage](#usage)
  - [Quickstart](#quickstart)
  - [Keymap](#keymap)
  - [Config](#config)
  - [Recovery](#recovery)
  - [Go To](#go-to)
  - [Resolution](#resolution)
  - [Tracks](#tracks)
  - [Effects](#effects)
  - [Path](#path)
  - [Screenshot](#screenshot)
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

- Windows (Powershell)
```sh
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

- Installs into the dir mpv reads its config from, `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv` or `~/.config/mpv`, the Flatpak dir when that's your only mpv, and `portable_config` next to `mpv.exe`, `$MPV_HOME` or `%APPDATA%/mpv` on Windows.
- Clones the release marked Latest on GitHub with git, offering to install git when it's missing, and downloads the release archive from GitHub otherwise.
- Offers installing the [effects and presets that come with Tachytome](#packs), copied to `mpv/script-opts/tachytome/packs/tachytome/`.
- Asks for repo URLs of other [packs](#pack-manager) to install, one at a time, empty to move on.
- Offers the [`simple` menu](#menu) when `user.conf` doesn't pick one.
- Offers installing FFmpeg, yt-dlp, and gio or trash-cli on Linux, with your package manager, `brew` on Mac or `winget` on Windows.
- When Tachytome is already installed, it asks before reinstalling and moves the current install next to the scripts dir, your config is only touched to pick the menu.

To install manually instead, get the dependencies and clone the repo or add it as a submodule.

### Dependencies

- [mpv](https://mpv.io/) 0.33 or newer, 0.40 or newer for pasting into text inputs.
- [ffmpeg](https://ffmpeg.org/) - needed for all the video operations.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) - optional, needed for rendering [pages](#urls) like YouTube.
- [gio](https://www.gtk.org/docs/architecture/glib)/[trash](https://github.com/andreafrancia/trash-cli) - needed on Linux for trashing files.
- [wl-clipboard](https://github.com/bugaevc/wl-clipboard) on Wayland or [xclip](https://github.com/astrand/xclip) on X11 - needed on Linux for copying [screenshots](#screenshot).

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

### Clone

You may clone the repo directly to your config:

- Unix
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

- Windows (Powershell)
```sh
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

### Submodule

If you are source controlling your dotfiles, consider adding Tachytome as a submodule:

- Unix
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

- Windows (Powershell)
```sh
git submodule add ../../nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

> [!NOTE]
> `../../` in the link makes git use the same server as your root repo.<br>
> For example, if your dotfiles are hosted on `https://github.com/name/dotfiles`, double `../` will make it go up twice in the URL, ending up with `https://github.com/`, and then appending `nnra6864/tachytome` to that, resulting in `https://github.com/nnra6864/tachytome`

### Upgrading

Tachytome remembers the version it last ran in the state dir, see [Recovery](#recovery).<br>
When a new version changes the config format, the first start after updating shows what will change and asks:

- **Migrate** converts your config, keeping the old files next to it with a `.bak` extension.
- **Skip, start fresh** uses the new defaults, keeping the old files as `.bak` too.
- **Later** asks again on the next start, using the defaults until then.

Updates that cross a major version, e.g. `2.4.1 -> 3.0.0`, are pointed out before installing.

#### 1.0.0 -> 2.0.0

- `mpv/script-opts/tachytome.conf` becomes `mpv/script-opts/tachytome/user.conf`.<br>
  Only options you changed from the 1.0.0 defaults are kept, `combine_audio`, `first_audio_only` and `combined_audio_name` become a [`tracks`](#tracks) chain, and options that no longer exist are dropped.
- Everyone moves to the new `default` menu, `selected_keymap` is dropped.<br>
  Your own keymaps become menus, e.g. `keymap mine ... end` turns into `menu mine { ... }`, with `ignore` becoming `none` and `base builtin` or `base default` becoming `base simple`, `base nested` becoming `base default`.<br>
  Keymaps named like a builtin menu get an `old_` prefix, and flat rebinds like `keymap r render` become `menu r render`.
- `mpv/script-opts/tachytome-effects.conf` is replaced by `.eff` files in `mpv/script-opts/tachytome/`, effects you added or changed go to `custom.eff`.
- Path history, stats and render queues move from `~/.local/share/tachytome` to `~/.local/state/tachytome` on Linux.
- A git install that 1.0.0's updater left on `master` switches to the latest release when that's the same commit.

#### 2.0.0 -> 3.0.0

- `combine_audio`, `combined_audio_only`, `combined_audio_name`, `audio_tracks` and `video_tracks` become one [`tracks`](#tracks) chain in the same config file, e.g. `audio_tracks=1,3` with `combine_audio=yes` becomes `tracks=keep 1,3 mix "Combined" at 1`, first like the old combined track.
- `combined_audio_name` moves into the mix, `Combined` when it wasn't set, so the track keeps its old title, e.g. `mix "Voice"`, and Combined Only becomes `keep @mixes`.
- Interrupted render queues are converted too, Skip leaves the old options in place, where they're ignored with a warning.
- The `configs` menu action is renamed to `config_manager` in your menus.
- `simple` is `default` showing only what cutting needs, the other keys still work.
- Settings is no longer a submenu, `s-s` opens it directly.<br>
  A menu built on either that changes their Settings submenu, e.g. `s-s settings { m none }`, gets the 2.0.0 Settings items back at the top of that block, so it stays as it was.
- `default.eff`, `default.res` and `default.trk` are deleted, the effects and presets that come with Tachytome are installed as the `tachytome` [pack](#packs) instead.<br>
  Ones you added or changed move to `user.eff`, `user.res` or `user.trk`, ones you turned on or off stay that way in the pack.<br>
  `effects_presets=blur_fade`, the old default, goes to `user.conf` when you never set it.<br>
  Skip keeps them as `.bak` and doesn't install the pack.
- `user.conf` replaces `tachytome.conf` and `default.conf` for options, the defaults come from Tachytome itself, see [Config](#config).
- The other lines of `tachytome.conf` and every line you uncommented in `default.conf` move to `user.conf`, then `default.conf` is deleted.
- `default` is dropped from `configs=`, the lines from `default.conf` load before the configs when `default` was the first enabled config, after them otherwise.<br>
  When `default` wasn't enabled, they're moved commented out.
- `tachytome.conf` keeps only the `configs=` line, with `user` where the line was, e.g. `configs=work,user` when your options were below it.<br>
  When there were options both above and below it, the migration lists them and asks whether `user.conf` loads first or last.
- Skip also keeps `tachytome.conf` and `default.conf` as `.bak` and starts with an empty `user.conf`.
- Menus move out of the configs into their own [`.menu`](#custom-menus) files, e.g. `menu mine { ... }` becomes `mine.menu`, one named like a menu that comes with Tachytome gets an `old_` prefix.<br>
  Rebinds like `menu R render` go to a new `user.menu` built on the selected menu, which is selected instead.

## Usage

Tachytome is entirely keyboard driven.<br>
All the binds are isolated into a submap (Tachytome menu), which you can access by pressing `t` by default.<br>
This is done to avoid global bind conflicts.

### Quickstart

- `t` to open the Tachytome menu.
- `g` and type in `10` to go to 10 seconds of your video.
- `i` to mark in.
- `g` and type in `90%` to go to 90% of your video.
- `o` to mark out.
- `g` and `i`/`o` to make sure mark in and out are good.
- `p` to set the name of your video.
- `Enter` to start the render.
- `r` then `q` to access the render queue.

Changes made in the menu, like the quality or the encoder, last the session, Load Current in the [Config Editor](#config-editor) saves them.

### Keymap

| Keybind | Action     | Description                                                                             |
|---------|------------|-----------------------------------------------------------------------------------------|
| t       | Menu       | Open the Tachytome menu.                                                                |
| nil     | Go To      | Open the Go To menu.                                                                    |
| nil     | Trash      | Trash current file.                                                                     |
| nil     | Screenshot | Copy the current frame to the clipboard.<br>Learn more about [Screenshot](#screenshot). |

Go To and Trash hide the Tachytome menu while they're open and bring it back where you left it once they close.<br>
They do nothing while another list, prompt or dialog is open, close it first.<br>
Screenshot works any time, the menu or a list being open doesn't end up in it.

#### Menu

The `default` menu groups related items into the Video and Audio submenus.<br>
Keys like `s-i` are pressed one after another, `s` then `i`.<br>
Esc steps back out of a partially typed key or a submenu, the title shows where you are, e.g. `< Tac/Video >`, lists and inputs continuing it, e.g. `Tac/Vid/Resolution`.<br>
The `simple` menu shows only what cutting needs, its other keys still work, switch to it with `selected_menu=simple`, in [Settings](#settings) or your config.

| Keybind | Action            | Description                                                                                  |
|---------|-------------------|----------------------------------------------------------------------------------------------|
| g       | Go To             | Go to a precise location in the video.<br>Learn more about [Go To](#go-to).                  |
| i       | Mark In           | Mark the start of the video.                                                                 |
| o       | Mark Out          | Mark the end of the video.                                                                   |
| s-i     | Set In            | Type in the Mark In, same input as [Go To](#go-to).                                          |
| s-o     | Set Out           | Type in the Mark Out, same input as [Go To](#go-to).                                         |
| <hr>    | <hr>              | <hr>                                                                                         |
| v       | Video             | Open the [Video](#video) submenu.                                                            |
| a       | Audio             | Open the [Audio](#audio) submenu.                                                            |
| T       | Tracks            | Pick the tracks kept in the output.<br>Learn more about [Tracks](#tracks-list).              |
| e       | Effects           | Select the effects applied to the output.<br>Learn more about [Effects](#effects).           |
| P       | Presets           | Layer presets' output options on top of yours.<br>Learn more about [Presets](#presets).      |
| <hr>    | <hr>              | <hr>                                                                                         |
| p       | Path              | Set Output path.<br>Learn more about [Path](#path).                                          |
| _       | Space Replacement | Set the character to replace spaces with.                                                    |
| t       | Trash Source      | Trash the source once its last queued render finishes, playback moves on.                   |
| y       | Screenshot        | Copy the current frame to the clipboard, the menu stays open.<br>Learn more about [Screenshot](#screenshot). |
| <hr>    | <hr>              | <hr>                                                                                         |
| Enter   | Render            | Start the render of the output file.                                                         |
| r-q     | Render Queue      | Open the render queue menu.                                                                  |
| r-p     | Pause Render      | Pause the current render and render queue.<br>Can only pause the render queue on Windows.    |
| d       | Trash Source Now  | Trash the source and move on, or once its queued renders finish.                            |
| <hr>    | <hr>              | <hr>                                                                                         |
| s-s     | Settings          | Create, rename, delete, share, enable, reorder and edit configs.<br>Learn more about [Settings](#settings) and [Configs](#configs). |
| S       | Stats             | Toggle the Tachytome stats overlay, it counts the sources Tachytome trashed and their renders.<br>Set `stats_scope=all` to count every render.<br>`show_stats_with_menu=yes` shows it with the menu. |
| Esc     | Close             | Close the currently active menu.                                                             |

##### Video

| Keybind | Action       | Description                                                                                                   |
|---------|--------------|---------------------------------------------------------------------------------------------------------------|
| e       | Encoder      | Set the video encoder, each one says what it's good at.<br>Picking a different one sets its recommended Quality and Preset. |
| q       | Quality      | Set the video encoder quality parameter, the hint shows the range and the recommended value.                  |
| f       | FPS          | Set the FPS of renders, empty uses the source's, it stays when the next file loads.                           |
| k       | Keyframes    | Set the keyframe interval, e.g. `120` frames or `2s`.<br>Empty matches the source, shown like `2s`.           |
| p       | Preset       | Set the video encoder preset, listed from most to least effort, the recommended one is marked.                |
| r       | Resolution   | Set the output resolution.<br>Learn more about the [Resolution List](#resolution-list) and [Resolution](#resolution). |
| l       | Lossless Cut | Toggle the lossless cut option.                                                                               |
| a       | Accurate Cut | Toggle accurate cut.<br>Makes cuts millisecond precise, however far into the video they are.                 |

##### Audio

| Keybind | Action           | Description                                                                         |
|---------|------------------|-------------------------------------------------------------------------------------|
| e       | Audio Encoder    | Set the audio encoder, `copy` keeps the source audio.                               |
| b       | Audio Bitrate    | Set the bitrate, e.g. `128k`, shows the source or `Best`.<br>Empty resets it.       |
| c       | Combine Audio    | Mix the kept tracks into a first track, `mix "Combined" at 1` in [Tracks](#tracks). |
| o       | Combined Only    | Keep only the mix, a trailing `keep @mixes`, turns Combine Audio on too.            |

##### Audio Export

End the [Path](#path) with an audio extension to export audio only, e.g. `clip.opus` or `clip.mp3`.<br>
Supported formats are `mka`, `opus`, `ogg`, `oga`, `m4a`, `mp3`, `aac`, `flac` and `wav`, video and subtitles are dropped.<br>
With the `copy` encoder the audio is copied when the format can hold it, otherwise it's re-encoded with the format's own codec, e.g. Opus for `.opus`, AAC for `.m4a`.<br>
The typed format also wins over a picked Audio Encoder it can't hold, e.g. the `mp3` encoder with `clip.opus` gives Opus.<br>
Audio is only re-encoded when needed: a codec the format can't hold, audio effects, a mixed track, a picked encoder or a set bitrate.<br>
Re-encoded audio keeps the source bitrate when the codec stays the same, otherwise it uses the highest quality, 256k per channel for Opus and AAC, 320k for MP3 and quality 10 for Vorbis.<br>
`opus`, `mp3`, `aac`, `flac` and `wav` hold a single track, the first mix, or the first kept track without one.<br>
Dropping every video track in the [Tracks](#tracks-list) list switches the default name to an audio format, so it's never re-encoded just to fit.<br>
A single kept track uses its own format, e.g. `.opus` for Opus, `.m4a` for AAC or `.flac` for FLAC, several tracks use `.mka`, Matroska for audio.<br>
Pick which audio tracks are exported in the [Tracks](#tracks-list) list.

##### Update

`u` in [Settings](#settings) updates Tachytome to the `version` option with git, or from the GitHub archive, restart mpv after.<br>
[Packs](#pack-manager) with updates are listed in the same confirm and updated after Tachytome, or on their own when it's up to date.<br>
The `version` option takes:
- `latest`, the default, the release marked Latest, or the highest version tag when there's no release.
- A branch name, e.g. `master`, following that branch.
- A full or partial version, pinning the highest version tag it matches, e.g. `3` for the newest 3.x.x, `2.1` for the newest 2.1.x, or `1.2.5` for exactly 1.2.5.

Version tags look like `v1.2.5` or `1.2.5`, others like `v2.0-rc1` are skipped.<br>
Version lists `latest`, the branches and every release with its partial versions, each partial one noting the release it installs now, e.g. `2  newest 2.x.x, now 2.0.0`.<br>
A git clone reads them from the remote of the current branch, or `origin` when it's detached at a release, and asks that remote's host which release is Latest.<br>
GitHub and Forgejo/Gitea hosts are supported, other hosts fall back to the highest version tag.<br>
Without git, everything comes from the GitHub repo.<br>
Updating through git switches the checkout to the branch, or detaches it at the release.<br>
If that throws away uncommitted changes or commits that are only on your computer, the update lists them and asks first.<br>
Only Tachytome's own git repo is updated through git, a script dir inside another repo, like your dotfiles, is updated from GitHub instead.

#### Render Queue

| Keybind       | Action       | Description                                                                                |
|---------------|--------------|--------------------------------------------------------------------------------------------|
| Enter         | Pause/Resume | Pauses or resumes the current render and render queue.<br>Only the queue on Windows.       |
| Shift+Up/Down | Move         | Moves a queued render up or down, also K/J.<br>The running render stays first.             |
| e             | Edit         | Opens the menu with the render's settings, Save Changes puts it back in the queue.<br>Its source opens at Mark In, Esc goes back to your file and settings. |
| p             | Change Path  | Change output path, a failed render keeps it for its retry.<br>Another container [asks first](#containers) if it loses anything, the active render keeps its own. |
| d             | Delete       | Deletes the item, asks first if it cancels a render or download, or trashes the source.    |
| r             | Retry        | Retry the failed render with the same settings.                                            |
| l             | Log          | Shows the failed render's ffmpeg command and its whole error.                              |
| d             | Dismiss      | Dismisses the failed render and keeps its source.                                          |

The running render shows its progress and time left, also in the top right while rendering, downloads too.<br>
Editing the running render keeps it going, a change other than the path, Trash Source or stats restarts it.<br>
A render that finishes or comes up while being edited waits for the edit.<br>
A failed render stays in the queue marked Failed, with ffmpeg's error shown below the list when it's selected.<br>
Its source is only trashed once it's retried and finished, dismissing it keeps the source even if another render of it wanted it trashed.<br>
The log is also saved in the `logs` folder of the [state dir](#recovery), the last 20 are kept.

#### Log

| Keybind   | Action | Description                                         |
|-----------|--------|-----------------------------------------------------|
| Up/Down   | Scroll | Scroll by a line, also j/k.                         |
| PgUp/PgDn | Page   | Scroll by a page, Home and End jump to either end.  |
| c         | Copy   | Copy the whole log, e.g. to paste it in an issue.   |
| Esc       | Close  | Back to the render queue.                           |

#### Go To Prompt

| Keybind | Action    | Description                        |
|---------|-----------|------------------------------------|
| i       | Go To In  | Go to Mark In, no Enter required.  |
| o       | Go To Out | Go to Mark Out, no Enter required. |
| Enter   | Go To     | Go to the typed in location.       |

#### Text Inputs (Path, Quality, Go To etc.)

| Keybind                 | Action      | Description                                                                |
|-------------------------|-------------|----------------------------------------------------------------------------|
| Left/Right              | Move        | Move the cursor by one character.                                          |
| ctrl+Left/ctrl+Right    | Move Word   | Move the cursor by one word.                                               |
| Home/End, ctrl+a/ctrl+e | Start/End   | Jump to the start or end of the text.                                      |
| Backspace               | Delete      | Delete the character before the cursor.                                    |
| Delete                  | Delete      | Delete the character after the cursor.                                     |
| ctrl+Backspace, ctrl+w  | Delete Word | Delete the word before the cursor.                                         |
| ctrl+Delete             | Delete Word | Delete the word after the cursor.                                          |
| ctrl+u                  | Delete All  | Delete the whole input.                                                    |
| ctrl+v, ctrl+shift+v    | Paste       | Paste the clipboard at the cursor.                                         |
| shift+Insert            | Paste       | Paste the clipboard at the cursor.                                         |
| Shift+Enter             | New Line    | Start a new line, where it's allowed.                                      |

Any character your keyboard types works, letters with diacritics and Cyrillic included, and so does the numpad, its Enter too.<br>
Go To only takes what a time can contain, a paste keeps just those characters.<br>
Pasting needs mpv 0.40 or newer.<br>
While Tachytome is open, held keys repeat `key_repeat_rate` times a second after `key_repeat_delay` ms, mpv's own settings come back when it closes.

Shift+Enter only works in inputs that take several lines, the description when [editing a preset](#editing-presets) for now, the rest stay on one line.<br>
Inputs show the current value and a hint on the accepted format below the prompt.<br>
Once you know your way around, `tips=no` hides the hints under inputs, the descriptions under lists and the configs dir in Settings, and `key_hints=no` hides the Keys at the bottom of lists, inputs and dialogs.<br>
Submitting an empty input resets to the default where there is one, e.g. the source FPS for FPS or the default path for Path, otherwise it keeps the current value.<br>
Esc closes any prompt or dialog without changing anything, Enter picks a dialog's first choice.<br>
A dialog whose choice changes things you can't see from it lists them dim under its choices, one per line, Up/Down or j/k scroll a long list.

Words end at whitespace and separators like `-`, `_`, `/`, `\`, `.`, `,`, `:`, `;` and brackets, e.g. ctrl+Backspace on `~/Videos/my_clip` leaves `~/Videos/my_`.<br>
The cursor is a bar by default, set `cursor_style` to `bar`, `underline` or `block` to change it.<br>
It's drawn above the text, the block also redraws the character under it on top, in the inverse of the cursor color by default.<br>
See the Input Cursor options in the [Config Editor](#config-editor) for its colors and glow.

#### Path

| Keybind     | Action   | Description                                              |
|-------------|----------|----------------------------------------------------------|
| Up/ctrl+k   | Previous | Select previous item in history, cursor goes to its end. |
| Down/ctrl+j | Next     | Select next item in history, cursor goes to its end.     |

#### Lists (Render Queue, Preset etc.)

| Keybind     | Action        | Description                                     |
|-------------|---------------|-------------------------------------------------|
| Up/k        | Navigate Up   | Navigates to item above, the top wraps around.  |
| Down/j      | Navigate Down | Navigates to item below, the bottom wraps around. |
| 0-9         | Select        | Selects the item number, `0` is the 10th.       |
| /           | Search        | Search the list by name.                        |

Every menu lists its keys under Keys, a line each for moving around, Tab, Enter and Esc, the menu's own actions, export and import, and other screens, each always in the same spot.<br>
Up/Down, and Esc when it only goes back or closes, aren't listed.<br>
Number keys are shown next to the first 10 items of lists that have them, the rest are reached with Up/Down.<br>
Lists put what's rarely needed last, so with wrapping it's only a few Up presses away from the top.<br>
Enter acts on the row under the cursor, toggling it where Tab does and editing it elsewhere, `s` saves.<br>
Tab toggles too, and number keys toggle by number where the list has them.<br>
The Effects, Resolution and Tracks Lists close with Esc, keeping what you changed.<br>
The tracks and move pickers edit one layer, Enter keeps the picks and Esc cancels them.<br>
Loading another file while they're open redraws them for it, a tracks picker or prompt from the old file goes back to the Tracks List of the new one, a Resolution prompt stays and shows sizes for the new file.<br>

Search opens a `/` line under the list title, the list stays and hides what doesn't match as you type, ignoring case, then:
- Enter with one match, or one exact name, selects it, e.g. `/av1` picks `av1` even though `nv_av1` also matches.
- Enter with several matches stops typing and keeps them shown, numbered from 1, to pick with the usual keys.
- Enter with no matches clears the search.
- Up/Down stop typing and move through the matches.
- Esc while typing, or on the kept matches, clears the search and shows the whole list again.

Selecting a match picks it, edits the option in the Config Editor, toggles the effect, config or a preset in the Preset Manager, uses the resolution or track preset, or moves to the render or row.<br>
Rows can't be moved until the search is cleared.<br>
Effects are searched as `file/name`, so `/default` lists one file's effects and `/fade` picks `fade`.<br>
Inputs like the Path prompt use ctrl+k/ctrl+j instead, since plain letters are typed into the input.

#### Effects List

| Keybind   | Action | Description                                       |
|-----------|--------|---------------------------------------------------|
| Tab/Enter | Toggle | Select or deselect the preset, or toggle Effects. |
| e         | Edit   | Edit the effect for this session.                 |
| m         | Manage | Open the [Preset Manager](#preset-manager).       |
| Esc       | Close  | Close the list, keeping the changes.              |

`e` opens the [Effect Editor](#editing-presets) on a copy of the effect, its file stays as it is.<br>
Esc brings the copy back to the list, `s` saves it as a new effect, deselecting drops it.<br>
An effect with audio shows a `tracks` row in the copy, all tracks until set.

#### Resolution List

| Keybind      | Action    | Description                                                              |
|--------------|-----------|--------------------------------------------------------------------------|
| Tab          | Toggle    | Turn Resolution on or off on the toggle row, Enter too.                  |
| Enter        | Edit      | Type the chain, open Presets or replace the selected layer.              |
| a            | Add       | Add layers after the selected one, or at the end.                        |
| p            | Presets   | Open the Presets list from any row.                                      |
| s            | Save      | [Save the chain](#saving-presets) as a new preset, from any row.         |
| m            | Mode      | Pick the layer's mode from a list, Default follows `resolution_mode`.    |
| S            | Scaler    | Pick the layer's scaler from a list, Default follows the scaler options. |
| d            | Delete    | Delete the layer.                                                        |
| x            | Expand    | Replaces the preset with its own layers.                                 |
| Shift+Up/K   | Move Up   | Move the layer up, before the one above.                                 |
| Shift+Down/J | Move Down | Move the layer down, after the one below.                                |
| Esc          | Close     | Close the list.                                                          |

The title shows the source and output size, the chain's layers are listed under Layers, each with its mode and the scaler it uses.<br>
Hovering a layer previews it, the title shows the size after that layer, e.g. `After 0.5x: 1920x1080 -> 960x540`.<br>
With `layer_preview=no` the title keeps the output size and each layer shows the size it goes from and to instead.<br>
The Chain row, the whole chain as one line, sits under the layers.<br>
Modes and scalers set on the layer are highlighted, the rest come from the defaults, `-` means it doesn't apply.<br>
The Presets row shows the [preset](#resolution-presets) in use, its list shows each preset's chain and the size it gives, numbered and searchable like the other lists.<br>
In it 0-9/Enter adds the preset after the selected layer or at the end, `m` opens the [Preset Manager](#preset-manager) and `s` [saves the chain](#saving-presets) as a new preset.<br>
With no presets left the list says so, `m` and `s` still work there.<br>
The inputs show the resulting size while typing and share a history kept across restarts, an input can hold several layers, e.g. `5:4 crop 0.5x`.<br>
Setting a chain or using a preset turns Resolution on, an empty Chain keeps the source.<br>
Layers added with `a`, or from the Presets list, get the cursor.

#### Tracks List

| Keybind      | Action    | Description                                                              |
|--------------|-----------|--------------------------------------------------------------------------|
| Tab/0-9      | Toggle    | Keep or drop the track under the cursor, or with that number, Enter too. |
| Enter        | Edit      | Open the layer's picker, type the chain or open Presets.                 |
| a            | Add       | Add a layer after the selected one, or at the end.                       |
| p            | Presets   | Open the Presets list from any row.                                      |
| s            | Save      | [Save the chain](#saving-presets) as a new preset, from any row.         |
| e            | Type      | Type the selected layer, replacing it.                                   |
| r            | Rename    | Rename the track or mix, empty restores its own name.                    |
| o            | Position  | Move the track to a position, or set the mix's output position.          |
| d            | Delete    | Delete the layer.                                                        |
| x            | Expand    | Replaces the preset with its own layers.                                 |
| Shift+Up/K   | Move Up   | Move the layer or track up, before the one above.                        |
| Shift+Down/J | Move Down | Move the layer or track down, after the one below.                       |
| v            | Video     | Show the video tracks.                                                   |
| Esc          | Close     | Close the list.                                                          |

The list shows your [`tracks`](#tracks) chain in two parts, updating live as you change it:
- **Tracks**, the ones the chain leaves before its trailing Combine Audio `mix` and `keep @mixes`, toggling one drops or restores it through a trailing `drop` layer, so Combine Audio mixes the ones that are on.
- **Layers**, a `!` marks the layer that fails.

Hovering a layer previews it in place of Tracks, titled e.g. `After mix -2`, listing the tracks left after that layer in order, with where each one comes from, e.g. `source 1` or `mix Desktop+Mic`.<br>
Hovering the last layer shows what gets rendered, moving back up to Tracks brings the toggles back.<br>
With `layer_preview=no` Tracks always stays, and each layer shows its result next to it instead, a mix the tracks it mixes, e.g. `mix -2 -> Mix = Desktop+Mic`, the rest the tracks left after it.<br>
A layer added with `a` gets the cursor once it's kept.<br>

The Chain row, the whole chain as one line, sits under the layers.<br>
The Presets row under it shows the [preset](#track-presets) in use, its list shows each preset's chain and the `in > out` it gives, numbered and searchable like the other lists.<br>
In it 0-9/Enter adds the preset after the selected layer or at the end, where it gets the cursor, `m` opens the [Preset Manager](#preset-manager) and `s` [saves the chain](#saving-presets) as a new preset.<br>
With no presets left the list says so, `m` and `s` still work there.<br>
A preset is one layer in the list, hovering it shows the tracks after all of its layers, Enter or `e` types it, a mix from it is renamed through a `rename` layer.<br>

The title shows how many tracks go in and out, e.g. `3 in > 1 out`.<br>
Each track shows its title, codec, channels or size and language, mixes show the tracks they're mixed from.<br>
Tracks and mixes are numbered by their position, the number the chain uses there, so with `drop 2` before them the file's third track is 2.<br>
`0` is the 10th track, tracks past it have no number key, reach them with Up/Down and toggle them with Tab.<br>
`o` on a track, mixes included, adds it to a `move` layer right before the Combine Audio tail, e.g. `move 3 at 1` puts track 3 first, empty takes it out again, the layers after it are renumbered so they keep the same tracks.<br>
Shift+Up/Down on a track moves it one place the same way, the `move` layer is rewritten with as few moves as give that order.<br>
`a` offers `mix`, `keep`, `drop` and `move`, or Type... to write layers yourself, a picked layer opens its picker right away.<br>
`r` on a track adds it to a `rename` layer right before the Combine Audio tail, on a mix it renames the mix, and later layers using the old name follow it.<br>
Rename and the mix's name share a history of names you've used, Up/Down in the prompt goes through it.<br>
The tracks picker lists the tracks present at that layer, Tab/0-9 toggles one, ON is what stays for `keep` and `drop` and what's mixed for `mix`:
- `keep` writes the ones that are on, e.g. `keep 1,3`, and `keep all` when they all are.
- `drop` writes the ones that are off, e.g. `drop 2`, which keeps working on files with more tracks.
- `mix` starts on Include, writing the ones that are on, `m` switches to All except, writing the ones that are off, e.g. `mix -2`, `r` renames the mix and `o` sets its output position.
- All mixes and All sources under the tracks pick the whole group, writing `@mixes` or `@sources`, toggling one of its tracks after that picks the rest of the group one by one, they're hidden in All except.
  They show ON whenever every track of the group is, toggling one then turns the whole group off.
- `a` types tracks to pick, e.g. `1,2,5`, `Voice`, `@mixes` or `-2` to turn one off, so a layer can pick tracks the file doesn't have, or with no file loaded.
  Those show below the tracks as `not in file`, toggling one off keeps it listed until the picker closes, with no file All mixes and All sources always show.

Its `in > out` count updates as you pick, Enter keeps the picks, Esc cancels them, and cancels the layer too when `a` just added it.<br>
A `move` layer opens the move picker instead, listing the tracks in the order the layer leaves them, a moved one showing where it was, e.g. `was 3`.<br>
`o` there moves the track under the cursor to a position, empty puts it back, Shift+Up/Down moves it one place, the layers after it are renumbered so they keep the same tracks, Enter keeps the moves and Esc cancels them.<br>
The chain and layer inputs show the result while typing and share a history kept across restarts.<br>
`v` shows the video tracks as a plain toggle list, `a` goes back to audio, set `tracks_type=video` to open on video.<br>
Only the file's own tracks are listed, external audio files loaded into mpv aren't part of the render, dropping every video track renders audio only.

#### Preset Manager

| Keybind | Action | Description                                                              |
|---------|--------|--------------------------------------------------------------------------|
| Tab/0-9 | Toggle | Enable or disable the preset under the cursor, or by number, Enter too.  |
| e       | Edit   | [Edit](#editing-presets) one of your presets or effects.                 |
| n       | New    | Make a new preset or effect in the [editor](#editing-presets).           |
| d       | Delete | Delete the preset, asks first.                                           |
| R       | Reset  | Delete your own files of that kind, asks first.                          |
| Esc     | Back   | Go back to the list it was opened from.                                  |

`m` in the Resolution and Tracks Presets lists and in the Effects List opens it, listing every preset of that kind, the disabled ones too, under the file it's in, each with ON or OFF, and the chain for resolution and track presets.<br>
It's numbered and searchable like the other lists, searched as `file/name`.<br>
Every change is written to the file right away, Esc just goes back.<br>
- Toggling adds or removes [`disabled`](#resolution-presets) in front of the preset's line, the rest of the file stays as it is.
- Deleting removes the preset's lines, an effect's whole block, and its comment above when the comment and the preset stand alone between blank lines, so a comment over a group of presets stays.
- A file left with no presets, enabled or disabled, is deleted.
- Reset offers to empty `user.res`, `user.trk` or `user.eff`, or to delete every file of that kind, [packs](#packs) aren't touched.<br>
  It lists the presets in each of your files, Enter picks the first choice.<br>
  Selected effects from a deleted file are deselected, a chain using a preset that's gone says so when it's used.

Presets from [packs](#packs) are listed and changed like your own, under `pack/file`.<br>
- A file changed outside Tachytome while the manager is open is read again instead of written, the change is skipped with a warning.
- An effect that gets disabled or deleted is deselected, a chain using a disabled or deleted preset says so when it's used.

#### Saving Presets

`s` in the Resolution or Tracks List, or in their Presets lists, saves the chain you have now as a [resolution](#resolution-presets) or [track](#track-presets) preset, asking only for its name, checked as you type, and it can't be used in the chain itself.<br>
It goes at the end of the file you saved to last, `user.res` or `user.trk` at first, a preset there by that name is replaced after asking.<br>
Presets used in the chain are saved by name, so the new one follows them when they change.<br>
The file and the [description](#preset-descriptions) are set when [editing](#editing-presets) it.

#### Editing Presets

`e` in the [Preset Manager](#preset-manager) opens one of your resolution or track presets in the Resolution or Tracks List, `n` opens an empty one, built layer by layer like your own chain, which stays as it was.<br>
Name and Description rows sit on top, a new one also has File, they only change when you pick them, the description takes several lines with Shift+Enter.<br>
`s` saves right away, a new one asks for a name if it has none, Esc asks to save, discard or keep editing when anything changed.<br>
The preset is rewritten in place, keeping `disabled`, its comments and its place in the file.<br>
Renaming a preset asks to update what uses it.

For effects `e` and `n` open the Effect Editor, the same rows on top and a row per line of the [block](#effects-list) below, a red `!` marks a line that isn't valid:

| Keybind      | Action    | Description                                                            |
|--------------|-----------|------------------------------------------------------------------------|
| a            | Add       | Add an atom or setting after the cursor, with its default values.      |
| Enter        | Edit      | Pick one of the line's values to change, or the Name/File/Description. |
| e            | Type      | Type the whole line, or a `#` comment.                                 |
| d            | Delete    | Delete the line.                                                       |
| Shift+Up/K   | Move Up   | Move the line up.                                                      |
| Shift+Down/J | Move Down | Move the line down.                                                    |
| s            | Save      | Save it right away, it needs at least one atom.                        |
| Esc          | Close     | Close, asking to save, discard or keep editing when it changed.        |

Only values with no default are asked for when adding, like the filter of `video`, fades, ramps and animations come with keyframes, older lines written with `duration` show its row.<br>
Values can use `{param}` and the `{d}`, `{st}` and `{duration}` vars, comments and blank lines in the block are kept.

Enter on keyframes opens them, a row per keyframe and the curve between each two:

| Keybind | Action | Description                                                                |
|---------|--------|----------------------------------------------------------------------------|
| Enter   | Edit   | Change the keyframe's value or time, or pick the curve, `e` types one.     |
| a       | Add    | Add a keyframe after the cursor, typed as `value@time`.                    |
| d       | Delete | Delete the keyframe, or reset the curve to linear.                         |
| Esc     | Back   | Back to the Effect Editor, with the line changed.                          |

#### Preset Descriptions

The `#` lines right above a preset or effect are its description, shown dim under the list, above the keys, while it's hovered in the Presets lists, the [Preset Manager](#preset-manager) and the [Effects List](#effects-list):
```
# Vertical 9:16 for Shorts, Reels and TikTok
#
#   cuts the sides off
vertical = 1080x1920 cover
```
- It's every comment line up to the first blank line above, a bare `#` is an empty line in it, indentation after `# ` is kept.
- Presets written one after another with no blank line between share the comment above the group, unless one has its own comment right above it.
- A comment with a blank line under it, like a file's header, belongs to no preset.
- A first line of `@key <text>` reads the description from a language file key, `<text>` and the lines under it are used when the key is missing, e.g. `# @my_vertical Vertical 9:16`, see [Translations](#translations).
- An effect's name works the same way, `label @key <text>`, and so do the names of its params, `param_label <key> @key <text>`.

#### Settings

Lists every config in load order, `user` included, then the `.conf` files that aren't listed, disabled.<br>
Creating, renaming and deleting change the file right away, the list itself is saved to `script-opts/tachytome.conf` when it closes.<br>
`user` moves like any config, toggling, renaming or deleting it says it's always loaded instead.<br>
The selected config's options show below the list, the first 10 of them.<br>
Menus, Packs and Update sit below the configs, Enter opens them, or their key from anywhere in the list.<br>
Translation Mode sits last, Tab or Enter turns it on for the session, see [Translation Mode](#translation-mode).

| Keybind      | Action    | Description                                                                     |
|--------------|-----------|---------------------------------------------------------------------------------|
| Tab          | Toggle    | Enable or disable the config, `user` is always loaded.                          |
| Enter        | Edit      | Save the list, then open the config in the [Config Editor](#config-editor).     |
| Shift+Up/K   | Move Up   | Move the config up, before the one above.                                       |
| Shift+Down/J | Move Down | Move the config down, after the one below.                                      |
| n            | New       | Create an empty config, enabled right after the selected one.                   |
| r            | Rename    | Rename the config's file and its entry.                                         |
| d            | Delete    | Delete the config's file, asks first.                                           |
| e            | Export    | Copy the config as a code to paste to someone.                                  |
| i            | Import    | Paste a code to add its config, asks first.                                     |
| R            | Reset     | Go back to the defaults, asks first.                                            |
| u            | Update    | Update Tachytome, see [Update](#update).                                        |
| m            | Menus     | Open the [Menu Manager](#menu-manager).                                         |
| p            | Packs     | Open the [Pack Manager](#pack-manager).                                         |
| Esc          | Close     | Save the list to `tachytome.conf` and reload when it changed.                   |

Reset offers to empty `user.conf`, keeping your other configs, or to delete every config and empty `user.conf` too.<br>
It lists the options set in `user.conf` and the configs there are, Enter empties `user.conf`, deleting one lists the options it sets.<br>
The defaults apply right away.

A code carries every option the config sets, with your own presets it uses, and packs it uses by their repo URL.<br>
Importing lists what it sets, adds and gets, the presets go in files named after the config and missing packs are installed.<br>
A name that's taken offers to overwrite, rename or cancel, a reserved one like `user` asks for another.

#### Config Editor

Lists every option of one config file in the builtin config's order, under headings for its groups like Video and Colors, the hovered one's description shows under the list and its group in the title.<br>
The cursor skips the headings.<br>
Option names, descriptions and fixed values like the resolution mode follow the UI language, yes/no options show the menu's on and off texts, the config file keeps the English key and value, and the description starts with the key, e.g. `font_size`.<br>
Quality and Preset show the range, values and recommended one of the current encoder.<br>
An option set in the file shows its name bright, marked `*` until saved, one it doesn't set shows its name dim, highlighted like the rest when hovered, with the value it gets from the defaults and the other configs.<br>
A set option that a later config or `user.conf` overrides says what it's overridden to.<br>
Color options show their value outlined in that color, with its alpha, in white on a dark color and black on a light one, `pad_color` too for any ffmpeg color, e.g. `black` or `red@0.5`.

- Every change applies to the session right away, so you see a color, font or encoder change as you make it.<br>
  A config that isn't enabled is previewed as if it were.
- Yes/no options toggle, options with a picker in the menu, like the encoder, quality, preset, resolution, tracks and effects, open it, the rest take text.<br>
  A picker that changes other options too, like the encoder resetting the preset, sets those as well.<br>
  The option's description shows while you edit it too.
- Options with a fixed set of values, like the container, modes, scalers, cursor style and easings, open a list.<br>
  `e` in the list types a value instead where other values work too, like another container, an empty one or a `bezier(...)` easing.
- Typed numbers are checked against their range, e.g. 0 to 1 for the glow blur, the hint shows it.
- Saving writes only the options you changed and keeps the file's other lines and comments, a new option goes at the end.<br>
  An option set back to the value it inherits, or reset, loses its line.
- Saving a config that isn't enabled asks to enable it in `user.conf`, No saves the file and puts the session back.
- Closing with unsaved changes asks to Save, Discard or Cancel, Discard also puts the session back.<br>
  It lists each change, e.g. `Quality 35 -> 40`, and so do saving, Reset All and Load Current, which ask first too.
- Reset, Reset All, Load Current and Save say so when there's nothing for them to do, e.g. an option that isn't set or no changes to save.

| Keybind | Action       | Description                                                                                 |
|---------|--------------|---------------------------------------------------------------------------------------------|
| Enter   | Edit         | Toggle, pick or type the option's value.                                                    |
| r       | Reset        | Remove the option from the file, it inherits again.                                         |
| R       | Reset All    | Remove every option from the file, asks first.                                              |
| l       | Load Current | Set every option whose current value differs from what the file inherits, e.g. menu changes, asks first. |
| s       | Save         | Write the changes to the file, asks first.                                                  |
| /       | Search       | Filter the options by name, group or current value, see below.                              |
| Esc     | Close        | Back to Settings, asks first with unsaved changes.                                          |

Search lists the best matches first, the cursor starting on the top one:
1. options whose name matches, translated or the key, e.g. `/quality` or `/screenshot_format`,
2. every option of a group whose name matches, e.g. `/video` keeps the Video heading and the options under it,
3. options whose current value matches, e.g. `/jxl` finds Screenshot Format when it's set to `jxl`.

Each match keeps its group's heading above it, so you can tell where it is, and Enter on one match or one exact name edits it.

#### Menu Manager

`m` in [Settings](#settings) or the `menu_preset` action opens it, listing every [menu](#custom-menus), the selected one marked, with the menus in each file.<br>
The ones that come with Tachytome can't be changed, `n` copies them.

| Keybind   | Action | Description                                                                          |
|-----------|--------|--------------------------------------------------------------------------------------|
| 0-9/Enter | Select | Use the menu, saved to `user.conf`.                                                  |
| e         | Edit   | Open one of your menus in the [Menu Editor](#menu-editor).                           |
| n         | New    | Copy the menu under the cursor to a new one of yours and edit it.                    |
| r         | Rename | Rename one of your menus, asks to update the menus built on it and configs using it. |
| d         | Delete | Delete one of your menus, asks first, `default` is selected if it was.               |
| /         | Search | Filter the menus by name.                                                            |
| Esc       | Back   | Go back to where it was opened from.                                                 |

#### Menu Editor

Lists the file's Base and its menus, `tachytome` first as the main menu, Enter opens one with a row per line.<br>
Menus of the base the file doesn't change show dim, Enter on one starts changing it in the file.<br>
A menu has its Name on top, `x extras {` submenus also Keys, Label and Hidden, a red `!` marks a line that isn't valid, e.g. an unknown action.

| Keybind      | Action    | Description                                                                                  |
|--------------|-----------|----------------------------------------------------------------------------------------------|
| a            | Add       | Add an item, a menu to open, a separator or a show line after the cursor, on a free key.     |
| Enter        | Edit      | Pick the line's keys, action, label or hidden, open a menu, or change the base or a name.    |
| e            | Type      | Type the whole line, or a `#` comment.                                                       |
| d            | Delete    | Delete the line or menu.                                                                     |
| Shift+Up/K   | Move Up   | Move the line or menu up.                                                                    |
| Shift+Down/J | Move Down | Move the line or menu down.                                                                  |
| s            | Save      | Save the file and close.                                                                     |
| Esc          | Back      | Back out of a menu, or close, asking to save, discard or keep editing when it changed.       |

`a` on the top level adds a menu, renaming a menu renames the lines that open it, comments and lines you don't change stay as they are.

### Config

You can configure Tachytome with the `mpv/script-opts/tachytome/user.conf` file, generated empty on the first launch.<br>
Put only what you want to change in it, everything else comes from the defaults in the [builtin config](./tachytome.conf), loaded first.<br>
Mistakes in it or in any other config, menu or preset file, like an unknown option, an invalid value or a line Tachytome can't read, are listed under the menu every time it opens until they're fixed, with the file and line.<br>
An invalid value, like a color that isn't one or a quality the encoder can't take, keeps the previous value, and the Config Editor refuses it with the reason.

The easiest way to change settings is the [Config Editor](#config-editor): open [Settings](#settings) with `s-s` in the menu, then Enter on a config.<br>
It describes every option in your language and shows the change right away, the builtin config only lists the options and their defaults, grouped under `## ` headers like Video, Audio and Colors.<br>
The chains for `resolution` and `tracks` are only summed up in their description, their full syntax is in [Resolution](#resolution) and [Tracks](#tracks).

> [!NOTE]
> Coming from 1.0.0, which used `mpv/script-opts/tachytome.conf`? See [Upgrading](#upgrading).

To access exposed Tachytome functions, add the following to your `mpv/input.conf`:
```
t script-binding tachytome/menu
g script-binding tachytome/goto
d script-binding tachytome/trash
s script-binding tachytome/screenshot
```
Replace `t`, `g`, `d` and `s` with keys of your choice, `s` here replaces mpv's own screenshot.

#### Options

Every option, as listed in the [builtin config](./tachytome.conf), the Config Editor sums each one up.

##### General

| Option | Default | Description |
|---|---|---|
| `language` | `auto` | UI language, auto detects the system language on every start.<br>Missing languages and translations fall back to English.<br>`e` in its list types a new code, e.g. `de`, to start a language. |
| `version` | `latest` | Version Update installs.<br>`latest` the release marked Latest, or the highest version tag<br>`master` a branch name follows that branch<br>`2.1` the newest matching version, e.g. 3 for 3.x.x, 1.2.5 for exactly that<br>A git clone uses its remote, otherwise the GitHub repo. |

##### Menu

| Option | Default | Description |
|---|---|---|
| `selected_menu` | `default` | Menu to use, default, simple or one of your .menu files. |
| `tips` | `yes` | Shows descriptions under lists, hints under inputs and the configs dir in Settings. |
| `key_hints` | `yes` | Shows the keys at the bottom of lists, inputs and dialogs. |
| `key_repeat_delay` | `250` | Milliseconds a held key waits before repeating in Tachytome. |
| `key_repeat_rate` | `25` | Repeats per second of a held key in Tachytome, 0 turns it off. |
| `layer_preview` | `yes` | Previews the hovered layer in the Resolution and Tracks lists.<br>`on` the title shows the result after the hovered layer<br>`off` every layer shows its own result, e.g. 1920x1080 -> 960x540 |
| `menu_path_separator` | `/` | Separator between submenus in the menu title, e.g. < Tac/Video >. |
| `menu_path_display` | `short` | How headers show where you are.<br>`full` < Tachytome/Video ><br>`short` every part but the last cut short, < Tac/Video ><br>`last` < Video > |
| `menu_path_dir_length` | `3` | Letters short headers keep of each part but the last. |
| `file_path_display` | `short` | How file paths are shown.<br>`absolute` /home/me/Videos/clips/test.mkv<br>`full` ~/Videos/clips/test.mkv<br>`short` every folder cut short, ~/Vid/cli/test.mkv<br>`last` test.mkv |
| `file_path_dir_length` | `3` | Letters short file paths keep of each folder. |

##### Output

| Option | Default | Description |
|---|---|---|
| `output_dir` | `~/Videos/tachytome` | Dir renders go to, a typed path is relative to it.<br>Empty uses the source's dir, a path starting with ./ does too, mpv's working dir for a URL. |
| `container` | `mkv` | Output container, mkv supports the most, empty uses the source's.<br>Tracks another container can't hold are converted or left out after asking, video it can't hold stops the render.<br>An extension typed in the path wins for that render, e.g. clip.mp4.<br>mka, opus, ogg, oga, m4a, mp3, aac, flac and wav are audio only.<br>opus, mp3, aac, flac and wav hold one track, the first mix or kept track.<br>With no video kept, the default name uses the track's own format, or mka for several. |
| `suffix` | ` Remuxed` | Added to the default output name next to the source, so it doesn't overwrite it. |
| `trash_source` | `yes` | Moves the source to the trash after a render, never a URL.<br>It waits for the source's other queued renders, then playback moves on to the next file. |
| `space_replacement` | `_` | Replaces spaces in output names, a space keeps them, empty removes them. |

##### Video

| Option | Default | Description |
|---|---|---|
| `video_encoder` | `av1` | Video encoder, the nv_, amd_ and intel_ ones run on the GPU.<br>GPU encoders are much faster, the others give smaller files at better quality. |
| `quality` | `35` | Encoder quality, lower is better quality and a larger file. |
| `fps` |  | FPS of renders, empty uses the source's. |
| `preset` | `4` | Compression effort, more effort gives a smaller file at the same quality. |
| `lossless_cut` | `no` | Cuts without re-encoding, instant and untouched, but the files are larger.<br>Turns off Accurate Cut, Resolution and Effects, mixes still get encoded. |
| `accurate_cut` | `yes` | Cuts at the exact frame instead of the nearest keyframe, keep it on.<br>Turns off Lossless Cut. |
| `keyframe_interval` |  | Max distance between keyframes, shorter seeks faster but makes larger files.<br>Frames, e.g. 120, or seconds, e.g. 2s.<br>Empty matches the source, or the encoder's default when the source's is under a second.<br>Lossless Cut ignores it. |

##### Audio

| Option | Default | Description |
|---|---|---|
| `audio_encoder` | `copy` | Audio encoder, all but copy re-encode every kept track.<br>copy keeps the source audio, re-encoding with its codec only when needed, e.g. for effects, mixes or a set bitrate.<br>An audio only format that can't hold the codec uses its own, e.g. aac into .opus. |
| `audio_bitrate` |  | Audio bitrate, e.g. 128k, setting it re-encodes every kept track.<br>Empty keeps the source's with the same codec, or uses the best quality:.<br>256k per channel for opus and aac, 320k for mp3, quality 10 for vorbis.<br>flac and pcm ignore it, lossless sources aren't re-encoded just for it. |

##### Resolution

| Option | Default | Description |
|---|---|---|
| `resolution_enabled` | `no` | Applies the resolution chain to renders, stays on across files.<br>Turns off Lossless Cut, and Lossless Cut turns it off. |
| `resolution` |  | Resolution chain, layers applied in order before the effects, empty keeps the source.<br>A mode or scaler right after a size or preset applies to it, e.g. 4:3 crop 0.5x.<br>Syntax in [Resolution](#resolution). |
| `resolution_mode` | `fit` | Mode for layers that don't set one, only boxes and aspects use it.<br>`fit` scales to fit inside, pads with the pad color<br>`cover` scales to cover, crops the overflow from the center<br>`stretch` scales to the exact size, ignoring the aspect<br>`crop` cuts the center out without scaling |
| `scaler_down` | `lanczos` | Scaler for layers that shrink the frame and don't set one.<br>lanczos is the sharpest, area is softer. |
| `scaler_up` | `lanczos` | Scaler for layers that grow the frame and don't set one.<br>neighbor keeps hard pixel edges, e.g. for pixel art. |
| `pad_color` | `black` | Color of the bars fit adds, any ffmpeg color, e.g. black or 0x202020. |

##### Tracks

| Option | Default | Description |
|---|---|---|
| `tracks` |  | Tracks chain every file starts with, layers applied in order, empty keeps every track.<br>Lists are track numbers or names, all, none, @mixes or @sources.<br>A - excludes, e.g. all -2, numbers count what the layers before left.<br>e.g. mix keep @mixes mixes every track into one.<br>Syntax in [Tracks](#tracks). |
| `tracks_type` | `audio` | Track type the Tracks list opens on. |

##### Effects

| Option | Default | Description |
|---|---|---|
| `effects_enabled` | `no` | Applies the selected effects to renders, turns off Lossless Cut. |
| `effects_presets` |  | Effects selected on start from the .eff files, comma separated, e.g. fade,blur_fade.<br>file/name picks one from a specific file, e.g. mine/fade. |

##### Screenshot

See [Screenshot](#screenshot).

##### Stats

| Option | Default | Description |
|---|---|---|
| `show_stats_screen` | `yes` | Shows the stats screen after a render. |
| `show_stats_terminal` | `yes` | Prints the stats to the terminal after a render. |
| `show_stats_with_menu` | `no` | Shows the stats overlay while the menu is open, Stats in the menu hides it for the session. |
| `stats_osd_time` | `8` | Seconds the stats screen stays up. |
| `stats_scope` | `trashed` | Which renders the stats overlay counts, Render Time always counts every render.<br>`trashed` only sources Tachytome trashed, each counted once with its renders<br>`all` every render, a source cut 3 times counts 3 times, URLs included, they keep their own totals in `stats.json` |

##### Text

| Option | Default | Description |
|---|---|---|
| `font` |  | Font for all text, keep it monospace for the menu columns and the input cursor.<br>Empty picks Consolas on Windows, Menlo on macOS, monospace elsewhere. |
| `font_size` | `18` | Font size. |
| `small_font_size` | `16` | Font size of smaller text, e.g. hints and descriptions. |
| `glow_size` | `2.5` | Size of the glow around text, 0 turns it off. |
| `glow_blur` | `0.5` | Blur of the text glow, 0 for hard edges to 1 for fully blurred. |
| `glow_color` | `000000FF` | Color of the text glow, RRGGBB or RRGGBBAA. |

##### Colors

| Option | Default | Description |
|---|---|---|
| `text_color` | `B8DEE6` | Color of the text. |
| `dim_text_color` | `8FADB3` | Color of dim text, e.g. hints, descriptions and current values. |
| `value_color` | `369DB2` | Color of values, e.g. 30. |
| `on_text` | `🞜` | Text for on, next to toggles and selected list items. |
| `on_color` | `47B270` | Color of on. |
| `off_text` | `🞖` | Text for off. |
| `off_color` | `B24754` | Color of off. |
| `warning_color` | `8EB247` | Color of warnings, like the config mistakes listed under the menu. |
| `error_color` | `B24754` | Color of errors. |
| `flash_color` | `45CAE5` | Color a triggered item flashes. |

##### Input Cursor

| Option | Default | Description |
|---|---|---|
| `cursor_style` | `bar` | Shape of the input cursor.<br>`bar` thin line before the character<br>`underline` line under the character<br>`block` fills the character, redrawn on top in the cursor text color |
| `cursor_color` | `B8DEE6` | Color of the input cursor, empty uses the value color. |
| `cursor_glow_size` | `1.5` | Size of the cursor glow, 0 turns it off. |
| `cursor_glow_blur` | `0.5` | Blur of the cursor glow, 0 for hard edges to 1 for fully blurred. |
| `cursor_glow_color` | `000000FF` | Color of the cursor glow. |
| `cursor_text_color` |  | Color of the character under the block cursor, empty inverts the cursor color. |

##### Animations

| Option | Default | Description |
|---|---|---|
| `flash_in_duration` | `0.1` | Seconds a triggered item takes to flash. |
| `flash_in_easing` | `ease_out_expo` | Easing of the flash, a name from easings.net.<br>or a cubic bezier, e.g. bezier(0.22, 1, 0.36, 1). |
| `flash_out_duration` | `0.5` | Seconds a triggered item takes to fade back. |
| `flash_out_easing` | `ease_out_cubic` | Easing of the fade back, like the flash's. |
| `start_stagger` | `0.03` | Seconds between items starting to flash when the menu opens. |
| `start_in_duration` | `0.25` | Seconds of the flash when the menu opens, -1 uses the flash's. |
| `start_in_easing` | `ease_out_sine` | Easing of the flash when the menu opens, empty uses the flash's. |
| `start_out_duration` | `0.75` | Seconds of the fade back when the menu opens, -1 uses the fade back's. |
| `start_out_easing` | `ease_out_cubic` | Easing of the fade back when the menu opens, empty uses the fade back's. |

#### Configs

`mpv/script-opts/tachytome/` can hold more `.conf` files next to `user.conf`, e.g. `work.conf` and `stream.conf`, loaded in the order of the `configs` line in `mpv/script-opts/tachytome/tachytome.conf`:
```
configs=work,user,!old,stream
```

- Configs are named without `.conf`, later ones override earlier ones.
- `!name` disables a config while keeping its place in the list.
- `user` is always loaded, last when it isn't listed, `default` and `tachytome` are reserved names.
- Names can't hold spaces, `/`, `\`, `,`, `!`, `#` or `=`, or start with `.`.
- `tachytome.conf` only holds the order, options go in the configs, a `configs` line in a config is ignored with a warning.
- `.conf` files in the dir that aren't listed show up as disabled.
- Manage them from the menu with [Settings](#settings), `s-s` in the menu, which writes `tachytome.conf` and reloads options and menus.<br>
  Options changed from the menu during the session are reset to the config values on reload, save them first with Load Current in the [Config Editor](#config-editor).
- The `menu_preset`, `language` and `version` actions, for your own menus, save what they switch to `user.conf`.
- `P` in the menu applies one on top of the current options, see [Presets](#presets).

#### Presets

`P` in the menu lists the presets in [`presets`](./presets), e.g. `sharing` with quality 50 and mp4, then your [configs](#configs) but `user`, enabled or not, hovering one shows what it sets.<br>
A config of yours named like a built-in preset replaces it.

| Keybind       | Action | Description                                                         |
|---------------|--------|---------------------------------------------------------------------|
| Tab/Enter/0-9 | Toggle | Turn the preset under the cursor, or by number, on or off.          |
| Shift+Up/Down | Move   | Move the preset, lower ones win, J/K too.                           |

Turning one on sets its options right away, you can still change them from the menu after.<br>
Turning one off or moving it sets the options it touches back to your configs and the presets still on.<br>
Only Output, Video, Audio, Resolution, Tracks, Effects and Screenshot options apply, the rest are skipped.<br>
It lasts the session, Load Current in the [Config Editor](#config-editor) saves the result.<br>
e.g. `share.conf`:
```
fps=60
quality=40
container=mp4
```

#### Custom Menus

Menus are `.menu` files, the ones that come with Tachytome, `default` and `simple`, are in [`menus`](./menus), yours go in `mpv/script-opts/tachytome/`, e.g. `mine.menu`.<br>
Pick one with `selected_menu` or in the [Menu Manager](#menu-manager), which also makes and edits them.<br>
A file of yours named like one that comes with Tachytome isn't read, updates replace those.<br>
Names can't hold spaces, `/`, `\`, `=`, `#`, `"` or braces, or start with `.`.

```
tachytome {
    i   mark_in
    o   mark_out
    s-i set_mark_in Set In

    v   video
}

video {
    show quality fps
    e encoder
    q quality
}
```

`tachytome` is the main menu, every other block is a menu that a line opens by its name, e.g. `v video`, so one menu can be in several places.

| Line                      | Meaning                                                                         |
|---------------------------|---------------------------------------------------------------------------------|
| `<name> {`                | Starts a menu, closed with `}`.                                                 |
| `<keys> <action>`         | Bind a key to an action. Chain keys with `-`, e.g. `v-e`, to make nested binds. |
| `<keys> <action> <label>` | Same, with a custom label.                                                      |
| `<keys> <menu>`           | Open another menu of the file as a [submenu](#submenus).                        |
| `hide <keys> <action>`    | Bind a key to an action without showing it in the menu list.                    |
| `show <items>`            | Shows those items' or options' values on the rows that open this menu.          |
| empty line                | Separator.                                                                      |

Hidden items keep working from their keys.<br>
A hidden submenu, e.g. `hide s-s settings`, still opens and shows its items, only its row is gone from the parent list.

Labels starting with `@` are [translation](#translations) keys, e.g. `@menu_set_mark_in Set In`, with the rest used as the fallback.<br>
Use `@@` for a label that starts with `@`.

##### Submenus

- The key opens the submenu, Esc goes back to the parent.
- A submenu is labeled by `submenu_<name>` from the language file, e.g. `submenu_video`, a label after the name, e.g. `v video Clips`, replaces it, use `@key Fallback` to keep it translatable.
- A menu can't open itself, directly or through the menus it opens, and a menu can't be named like an action.
- A line ending in `{` makes a submenu right there, its items inside, closed with `}`, e.g. `x extras {`, it can't be opened from elsewhere.
- Submenus nest, the menu title shows the path, e.g. `< Tac/Opt/Extras >`, joined with `menu_path_separator`, styled by `menu_path_display`: `full`, `short` with all but the last cut to `menu_path_dir_length` letters, or `last` for only the last.
- Submenus without any bound items are dropped from the list.
- `show quality fps resolution` shows those values on the submenu's row, e.g. `Video > 35 · 60 fps · 1920x1080`, menu items or any option work, a lone `show` clears it.

##### Base

`base <file>` at the top of a menu file builds on another one, each menu in it then patches the one of the same name, new names add menus:

```
base default

tachytome {
    s-i set_mark_in
    add x mark_in
    t none
    s-s hide
}

video {
    Q quality
}
```

| Line                  | Meaning                                                             |
|-----------------------|---------------------------------------------------------------------|
| `base <file>`         | Start from another menu file instead of an empty one.               |
| `<keys> <action>`     | Rebind an item, it keeps its place.<br>New items go at the end.     |
| `add <keys> <action>` | Add another key to an item, shown as `i,x -> Mark In`.              |
| `<keys> none`         | Unbind a key, `ignore` works too.                                   |
| `<keys> hide`         | Hide the item bound to a key from the list, its keys keep working.  |

- `hide` also works on patch lines and together with `add`, e.g. `add hide x mark_in` adds a key and hides the item.
- Patching an action finds it anywhere in that menu, `x extras {` submenus included.
- When an action appears more than once in a menu, the first one is patched with a warning.
- If a key is bound on its own, any nested binds starting with it are unreachable and will be ignored with a warning.

Actions are named after menu items in snake_case, e.g. `mark_in`, `goto`, `render_queue`, `trash_source_now`.<br>
See the [`default`](./menus/default.menu) menu for the full list, plus `menu_preset`, `language` and `version`, which switch the menu, language and version and save it to `user.conf`.

#### Packs

A pack is a dir in `~~/script-opts/tachytome/packs/`, e.g. a cloned repo or a submodule, holding `.eff`, `.res`, `.trk` and `.menu` files and its own `lang/<code>.lua`:
```
packs/nnra/
  fades.eff
  vertical.res
  lang/sr.lua
```
- Its presets are named `pack/file/name`, e.g. `nnra/fades/blur_in`, and listed under `pack/file`, a bare name picks your own files first, then packs.
- Its menus are named `pack/name`, e.g. `nnra/mine`.
- Its `lang/` keys add to Tachytome's, your own `lang/` wins over them, see [Translations](#translations).
- Pack files are yours to change like any other, nothing restores them.
- The effects and presets that come with Tachytome are the [`tachytome`](./packs/tachytome) pack, the [installer](#installer) offers it.

##### Pack Manager

`p` in [Settings](#settings) lists your packs with where they come from.

| Keybind   | Action | Description                                                  |
|-----------|--------|--------------------------------------------------------------|
| Enter/0-9 | Update | Update the pack under the cursor, or by number.              |
| a         | Add    | Install a pack from a repo URL.                              |
| d         | Delete | Delete the pack's dir, asks first.                           |
| Esc       | Back   | Back to Settings.                                            |

- Adding clones the repo with git, or downloads its latest release, or its default branch without one, from GitHub or Forgejo/Gitea hosts.
- Updating a git pack pulls its branch, a downloaded one gets the latest release again, `tachytome` is updated from Tachytome's own copy.
- Files you changed that an update would replace are listed first, No skips the update.
- A pack you put there yourself without git has nothing to update from.
- A `pack.conf` with `min_version=3.0.0` skips the pack on older Tachytome versions, with a warning.

#### Translations

Every UI string comes from a language file in the [`lang`](./lang) dir, e.g. `lang/en.lua`.<br>
Ships with English (`en`) and Serbian (`sr`, Latin script).<br>
Pick one with the `language` option, in [Settings](#settings) or your config.<br>
`auto`, the default, detects the system language on every start, any other value forces that language.

- Linux/BSD read the `LC_ALL`, `LC_MESSAGES` and `LANG` env vars, in that order.
- macOS reads the same env vars when launched from a terminal, otherwise `defaults read -g AppleLanguages`.
- Windows asks PowerShell for `(Get-UICulture).Name` in the background, the UI switches once it answers.
- A detected `sr_RS.UTF-8` or `sr-Latn-RS` tries the most specific language file first, e.g. `sr_RS`, `sr-RS`, then `sr`.
- When nothing matches an available language, English is used.
- The menu shows the detected language next to `auto`, e.g. `auto (sr)`.

A language file returns a flat table of keys and their text:

```lua
return {
    menu_mark_in     = "Mark In",
    submenu_settings = "Settings",
    value_set        = "{label}: {value}"
}
```

- Keys missing from a language fall back to [English](./lang/en.lua), so a translation can be partial.
- `{name}` placeholders get replaced with values, keep them as they are, their order can change.
- Submenus are labeled by `submenu_<id>`, e.g. `submenu_video`, or their capitalized id when there's no such key, e.g. `my_stuff` shows as `My stuff`.
- Menu item labels, `menu_<action>`, are reused as the titles of the screens they open and in their notifications, e.g. `Quality: 30`.
- Key tooltips are built from `key_hint`, e.g. `{keys} to {action}`, and one `key_<action>` per action, e.g. `key_select`.
- Each option in the Config Editor is one `opt_<option>` entry, its `name` and the lines of its description, e.g. `opt_font_size = { name = "Font Size", "Font size" }`, and their groups are `section_<group>`, e.g. `section_input_cursor`.
- Options with fixed values can translate them in `values`, e.g. `values = { trashed = "trashed", all = "all" }` in `opt_stats_scope`. Only what's shown changes, configs keep the English value.
- A missing name, description or value falls back to English, then to the option's key or value as written in the config.
- Presets and effects you share can carry their own translations in a [pack](#packs), see [Preset Descriptions](#preset-descriptions).
- Your own language files go in `~~/script-opts/tachytome/lang/`, e.g. `lang/sr.lua`, their keys add to and override Tachytome's, and updates leave them alone.
- Chain words and names chains can refer to aren't translated, e.g. `mix`, `all` and the default mix names `Mix` and `Combined`, so a chain works the same in every language.
- To add a language, set `language` to its code and use [Translation Mode](#translation-mode), or copy `lang/en.lua` to `~~/script-opts/tachytome/lang/<code>.lua` and translate the text.

##### Translation Mode

Turn it on in [Settings](#settings), then Ctrl+T on any screen lists its strings, English on the left, the current language's on the right.<br>
Edits go to the language set in `language`, in `~~/script-opts/tachytome/lang/`, or the pack's own `lang/` for a pack's strings.<br>
A translation missing a `{placeholder}` of the English one is marked and warned about.

| Keybind | Action | Description                                                                                       |
|---------|--------|---------------------------------------------------------------------------------------------------|
| Enter   | Edit   | Edit the translation, empty removes it.                                                           |
| e       | Export | Write the whole language, shipped strings and yours, to `lang/export/<code>.lua` for contributing. |

### Recovery

Tachytome gracefully handles crashes and accidental closes.<br>
Render queues are stored as files tied to the mpv PID, in the state dir: `$XDG_STATE_HOME/tachytome` or `~/.local/state/tachytome` on Linux, `~/Library/Application Support/tachytome` on Mac and `%LOCALAPPDATA%/tachytome` on Windows.<br>
The path history and the installed version live there too.<br>
Every time you start a new mpv instance, the script checks if any of these are present without an active mpv instance.<br>
It then asks you whether you want to recover, discard or ignore the queue, Discard asks again first.<br>
Failed renders aren't recovered, their logs stay in the `logs` folder.<br>
Unsaved changes in the Effect Editor, Menu Editor and Resolution or Tracks preset editing are kept the same way, Recover reopens the editor with them.

### Go To

Tachytome includes a really powerful Go To implementation.<br>
On top of many input types, it also supports relative jumps.

#### Prefix

You can prefix `+` or `-` to make go to relative to the current time.<br>
Prefix `[` or `]` to make it relative to Mark In or Mark Out instead, a sign after it goes before or after the mark, e.g. `[-5` is 5 seconds before Mark In.<br>
A lone `[` or `]` goes to the mark itself.

#### HH:MM:SS.MS

This is arguably the most versatile format as you can do `30` to go to 30 seconds, but also `1:2.50` to go to 1 minute 2 seconds 500 milliseconds.

#### Suffix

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

#### In/Out

Press `i` or `o` inside the Go To prompt to instantly jump to Mark In or Mark Out.<br>
Their current values are listed right below the input.

#### Examples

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

### Resolution

The `resolution` option sets the chain you start with, layers applied in order, empty keeps the source.<br>
It defaults to `auto` with `resolution_enabled` off, so turning Resolution on crops black bars right away.<br>
Change it on the fly in the [Resolution List](#resolution-list), Video > Resolution.<br>
It's applied while `resolution_enabled` is on, which stays on across files like Effects, and is incompatible with Lossless Cut, turning either on turns the other off.<br>
Each size token starts a new layer, a mode or scaler word right after it applies to that layer.

| Token          | Layer                                               |
|----------------|-----------------------------------------------------|
| `0.5x`, `50%`  | Multiplier, keeps the aspect.                       |
| `1920x1080`    | Box, how the frame gets into it is set by the mode. |
| `1280w`        | Width, keeps the aspect.                            |
| `720h`         | Height, keeps the aspect.                           |
| `720p`         | Short side, keeps the aspect, so vertical works.    |
| `4:3`          | Aspect, keeps the res, the box depends on the mode. |
| `halfres`      | A [preset](#resolution-presets), expands in place.  |
| `auto`         | Crops black bars, see [Auto Crop](#auto-crop).      |

An aspect is the largest box of it inside the frame for `cover` and `crop`, the smallest one around it for `fit`, and keeps the height for `stretch`.

| Mode      | Description                                                                 |
|-----------|-----------------------------------------------------------------------------|
| `fit`     | Scales the frame to fit inside, pads the rest with `pad_color`. Default.    |
| `cover`   | Scales the frame to cover it, crops what's left over from the center.       |
| `stretch` | Scales to the exact size, ignoring the aspect.                              |
| `crop`    | Cuts the center out without scaling, can't be bigger than the frame.        |

Scalers are `lanczos`, `spline`, `bicubic`, `area`, `bilinear`, `neighbor`, `fast_bilinear`, `bicublin`, `gauss` and `sinc`.<br>
Layers without one use `scaler_down` when they shrink the frame and `scaler_up` when they grow it, both `lanczos` by default.<br>
`resolution_mode` sets the mode for layers without one, modes only matter for boxes and aspects.<br>
Sizes are rounded to even numbers for encoders that need it, `av1` and `nv_h264` keep odd sizes, the chain runs before the effects.

| Chain               | 1920x1080 source                                                                  |
|---------------------|-----------------------------------------------------------------------------------|
| `0.5x`              | 960x540.                                                                          |
| `720p`              | 1280x720.                                                                         |
| `5:4 crop 0.5x`     | Cuts the side bars off a stretched 5:4 game, then halves it to 675x540 with av1.  |
| `1080x1920 cover`   | Vertical 1080x1920, cutting the sides off.                                        |
| `1080x1920`         | Vertical 1080x1920, the whole frame with bars above and below.                    |
| `4:3 stretch`       | 1440x1080, squeezed.                                                              |
| `200% neighbor`     | 3840x2160, keeping hard pixel edges.                                              |

Recorders that stretch a lower game res over the whole screen, e.g. 1280x1024 recorded as 2560x1440, are undone with `1280x1024 stretch`, which gives back the native frame.<br>
Use `1024p` instead to keep it looking the way it did on screen.<br>
`auto` doesn't help there, those recordings have no black bars, the game is stretched over the whole frame.

#### Auto Crop

`auto` finds black bars with ffmpeg's `cropdetect` and cuts them off, e.g. a 4:3 game recorded with side bars, or a letterboxed movie.<br>
- It samples 8 spots spread over the cut range, never just its start, and keeps the box that fits all of them, so a dark scene can't cut into the picture.
- Fully black moments, like fades, are ignored.
- Bars thinner than 0.5% of the frame are left alone.
- Detection starts as soon as Resolution is on with `auto` in the chain, the layer shows `detecting...`, then the size or `no bars`, while off it shows `detects when on`.
- Results are kept per file and cut range, moving a mark detects again, and so does turning Resolution off and on, to retry a bad result.
- A render waits for a running detection before it starts.
- Mode and scaler don't apply, put `auto` first, e.g. `auto 720p`, it measures the bars on the source.

#### Resolution Presets

Presets are named chains in `.res` files in `mpv/script-opts/tachytome/` and in [packs](#packs).<br>
Every `.res` file is read in alphabetical order, one preset per line as `name = chain`, `#` starts a comment:
```
fhd      = 1080p
vertical = 1080x1920 cover
cs       = 1280x1024 stretch
disabled 4k = 2160p
```
- A preset name works anywhere in a chain, e.g. `fhd`, `cs 0.5x` or `vertical`, and can use other presets.
- A mode or scaler right after a preset applies to all of its layers, e.g. `vertical fit` or `4k neighbor`.
- Names ignore case and can't hold spaces, `=` or `/`, or be a size, mode or scaler.
- In one file the last of a name wins with a warning, the same name in two files is fine, `file/name` picks a specific one, e.g. `mine/vertical`, a bare name picks the last file, so yours win over [packs](#packs).
- The Resolution List opens them with `p` or the Presets row, 0-9/Enter adds one to the chain, `s` there or in the Resolution List saves the chain as one.
- `disabled` before a preset turns it off, e.g. `disabled vertical = 1080x1920 cover`, removing it turns the preset back on.<br>
  A disabled preset isn't listed, a bare name skips it for the previous file that defines it, and using it says it's disabled.
- The `#` lines right above a preset are its [description](#preset-descriptions).

The [`tachytome`](#packs) pack comes with `autocrop`, `midres` and `halfres`, and disabled examples to turn on in the [Preset Manager](#preset-manager): `hd` to `8k` on the short side, `vertical` and `cs`.

### Tracks

The `tracks` option sets the chain every loaded file starts with, layers applied in order, empty keeps every track.<br>
Each layer works on the tracks the ones before it left, an op word starts a new layer.<br>
Change it on the fly in the [Tracks List](#tracks-list) and with Combine Audio and Combined Only in Audio.

| Layer                         | Does                                                                       |
|-------------------------------|----------------------------------------------------------------------------|
| `keep <list>`                 | Keeps only these tracks.                                                   |
| `drop <list>`                 | Drops these tracks.                                                        |
| `mix [list] ["name"] [at N]`  | Adds a track mixed from the list, or from the kept tracks without one.     |
| `rename <track> "name" ...`   | Sets the title of tracks or mixes, e.g. `rename 1 "Game" 3 "Mic"`.        |
| `move <track> at N ...`       | Moves tracks or mixes to position N, shifting the rest.                    |
| `video <list>`                | The video tracks kept, dropping all of them renders audio only.            |
| `combined`                    | A [preset](#track-presets), runs its layers in place.                      |

- Lists are comma separated track numbers or names, `all` or `none`, e.g. `1,3` or `Voice,4`.
- `@mixes` and `@sources` are the mixes and the file's own tracks present at that layer, so `keep @mixes` keeps just the mixes.
- A `-` excludes, `-2,-5` and `all -2,-5` keep everything but 2 and 5, which keeps working when a file has more tracks.
- A `-` at the start of a list excludes the whole list, so `-2,5` means `-2,-5`, Tachytome writes it the second way.
- Track numbers are positions in the tracks the layers before left, from 1, so in `drop 1 keep 2` the 2 is the file's third track, and after `mix at 1` the file's first track is 2.
- Editing or moving a layer can change what the numbers after it point at, names don't change, the Tracks List renumbers later layers itself when it moves a track.
- A `move` layer reads all its numbers before moving anything, so `move 3 at 1 1 at 4` moves the 3rd and the 1st track as they were.
- Numbers the file doesn't have are skipped, a mix of no tracks is skipped too, so a chain works on any file.
- A mix of one track is that track under the mix's name, copied as is, so `mix keep @mixes` works on a file with one track.
- A renamed track gets the new title in the render, and later layers can use the new name, e.g. `rename 1 "Game" mix Game,3`, its number still works too.
- `at N` puts the mix at output position N, the end by default.
- Unnamed mixes are `Mix`, `Mix 2`, ..., names are unique, can't hold `"`, `,` or `#` and can't start with `@`.
- In lists a name needs quotes when it holds spaces or reads like something else, `all`, `none`, a number, an op word or a preset, e.g. `drop "Mix"` or `keep "Mix 2",1`.
- `all` in a later layer includes earlier mixes, so `mix mix all` mixes the source tracks again together with the first mix, making them louder in it.
- The first mix is the default track, mixes use the Audio Encoder, or the codec of their first track with `copy`, the rest is copied unless something needs re-encoding.
- Combine Audio and Combined Only add or remove a trailing `mix "Combined" at 1` and `keep @mixes`, so the mix comes first and is named Combined like before 3.0.0.<br>
  Any trailing mix without a track list counts as Combine Audio, whatever its name.<br>
  They see the tail inside a trailing preset too, so they show ON for `combined_only`, changing one there writes the preset's layers out in its place.

| Chain                         | Desktop, Discord and Mic                                                   |
|-------------------------------|----------------------------------------------------------------------------|
| `mix keep @mixes`             | One track with all 3 mixed.                                                |
| `rename 1 "Game" drop 2`      | Desktop titled Game, and Mic.                                              |
| `mix -2 "Voice" at 1`         | Voice, Desktop and Mic mixed, first, then the 3 tracks.                    |
| `keep 1,3 mix`                | Desktop, Mic and the 2 mixed.                                              |
| `mix 1,3 "Voice" mix Voice,2` | The 3 tracks, Voice, then Voice and Discord mixed.                         |
| `drop 2 video none`           | Desktop and Mic, no video.                                                 |

#### Track Presets

Presets are named chains in `.trk` files in `mpv/script-opts/tachytome/` and in [packs](#packs).<br>
Every `.trk` file is read in alphabetical order, one preset per line as `name = chain`, `#` starts a comment:
```
combined      = mix "Combined" at 1
combined_only = mix "Combined" keep @mixes
voice_mix     = mix 2,3 "Voices" at 1
disabled audio_only = video none
```
- A preset name works anywhere a layer can start, e.g. `combined_only`, `drop 2 combined` or `voice_mix audio_only`, and can use other presets.
- A preset can hold audio layers and `video` together, its `video` applies unless a `video` after it replaces it.
- Track numbers in a preset are positions in what the layers before it left, like anywhere else in the chain.
- Names ignore case and can't hold spaces, `=`, `/`, `"`, `,` or `#`, be an op word, `all`, `none`, `at` or a number, or start with `-` or `@`.
- A track or mix named like a preset needs quotes in lists, e.g. `keep "combined"`.
- In one file the last of a name wins with a warning, the same name in two files is fine, `file/name` picks a specific one, e.g. `mine/combined`, a bare name picks the last file, so yours win over [packs](#packs).
- The Tracks List opens them with `p` or the Presets row, 0-9/Enter adds one to the chain, `s` there or in the Tracks List saves the chain as one.
- `disabled` before a preset turns it off, e.g. `disabled audio_only = video none`, removing it turns the preset back on.<br>
  A disabled preset isn't listed, a bare name skips it for the previous file that defines it, using it says it's disabled, and tracks named like it don't need quotes.
- The `#` lines right above a preset are its [description](#preset-descriptions).

The [`tachytome`](#packs) pack comes with `combined` and `combined_only`, like Combine Audio and Combine Audio with Combined Only with the mix named `Combined`, and disabled examples to turn on in the [Preset Manager](#preset-manager): `voice_mix` and `audio_only`.

### Effects

Tachytome offers a powerful effects and presets engine.<br>
These are extremely useful for adding transitions such as video/audio fade and blur.

Effects are defined in `.eff` files in `mpv/script-opts/tachytome/` and in [packs](#packs).<br>
The ones that come with Tachytome are [here](./packs/tachytome/effects.eff).

- Every `.eff` file in the dir is read in alphabetical order and shown as its own section in the Effects list:
  ```
  tachytome/effects
    fade
    blur_fade
  nnra6864
    dissolve
  ```
- Names only need to be unique within a file, the last one in a file wins with a warning, different files can each have their own `fade`.
- `effects_presets` picks a preset from a specific file with `file/name`, e.g. `nnra6864/dissolve`, a bare name picks the last file that defines it, so yours win over [packs](#packs).
- `disabled` before `effect` turns an effect off, e.g. `disabled effect grain`, removing it turns the effect back on.<br>
  A disabled effect isn't listed, a bare name skips it for the previous file that defines it, and `effects_presets` warns that it's disabled.<br>
  The [`tachytome`](#packs) pack comes with `fade` and `blur_fade`, and disabled examples to turn on in the [Preset Manager](#preset-manager): `drop_in`, `color_in`, `grain` and `duck_out`.
- The `#` lines right above `effect` are its [description](#preset-descriptions).

```
effect blur_fade
    label Blur Fade
    param in 0.5
    param_label in Fade In (s)
    param out 0.5
    param_label out Fade Out (s)
    param blur 200
    param_label blur Blur
    param curve ease_out_expo
    param_label curve @my_curve Curve

    ramp {blur}@start {curve} 0@{in}   0@-{out} {curve} {blur}@end
    fade 0@start {curve} 1@{in}   1@-{out} {curve} 0@end
end
```

- `param` values can be changed from the menu, and are used in the effect as `{name}`.
- `param_label` gives a `param` the name shown next to it in the Effect Editor, `{name}` stays the same inside the effect.
- `param` defaults that are numbers make numeric params, an easing default is checked as an easing in the menu.
- `label @key <text>` and `param_label <key> @key <text>` read the name from a language file key, `<text>` without it.
- Keyframes are `value@time`, times are seconds from the start, `-0.5` before the end, `start`, `end`, `50%` or a `{param}`.<br>
  An easing between two keyframes shapes the change, linear without one, the value holds before the first and after the last, two at the same time jump.
- Older lines still work, `anchor <start|end>` and `duration <seconds>` place `fade [easing]`, `ramp <from> <to> [angle] [easing]`, `vanimate <filter> <option> <from> <to> [easing]`, `blur` and the `{st}` and `{d}` vars at the start or end.
- `video` and `audio` accept raw ffmpeg filters for everything else, `[keyframes]` animates a `name=` option ffmpeg can change while playing, e.g. `hue=s=[0@start 1@2]`.
- Easings follow [easings.net](https://easings.net) in snake_case, custom curves can be made with `bezier(x1, y1, x2, y2)`.

| Line                                     | Does                                                                                                          |
|------------------------------------------|---------------------------------------------------------------------------------------------------------------|
| `label <text>`                           | Display name, the effect's name without it.                                                                   |
| `param <key> <default>`                  | Value set in the menu, used as `{key}`.                                                                       |
| `param_label <key> <text>`               | Name shown for the param.                                                                                     |
| `fade <keyframes>`                       | Video and audio fade, 0 is black and silent, 1 untouched.                                                     |
| `vfade <keyframes>`, `afade <keyframes>` | Video or audio fade only.                                                                                     |
| `ramp <keyframes> [angle]`               | Directional blur, the keyframes are its amount, angle 0 is the x axis, 90 the y axis, anything else diagonal. |
| `blur <amount> [angle]`                  | Static directional blur.                                                                                      |
| `tmix <frames>`                          | Motion blur, blends frames together.                                                                          |
| `vanimate <filter> <option> <keyframes>` | Animates an option of a video filter that accepts commands, name it to target it, e.g. `gblur@soft`.          |
| `aanimate <filter> <option> <keyframes>` | The same for an audio filter.                                                                                 |
| `video <filter>`, `audio <filter>`       | Raw ffmpeg filter, may be repeated, `{param}`, `{d}`, `{st}` and `{duration}` are filled in.                  |
| `tracks "Mic", 2`                        | Audio only on these output tracks, by name or position, all without it.                                       |

### Path

Tachytome offers powerful path resolution.<br>
Config includes the `output_dir` option which you can set to the path you most commonly use, by default `~/Videos/tachytome`.<br>
The default name is the source's name, or the title an app sets with mpv's `force-media-title`, with `suffix`, ` Remuxed` by default, added only when it goes in the source's own directory, so it never overwrites the source.<br>
Overwriting an existing file, the source included, moves the old one to the trash once the render finishes.

#### Prefixes

| Prefix | Resolves To                                                            |
|--------|------------------------------------------------------------------------|
|        | Relative to the configured output_dir.                                 |
| ~      | Home on Unix, user directory on Windows.                               |
| /      | Root directory.                                                        |
| ./     | Directory where the source file is, mpv's working directory for a URL. |
| ../    | Parent directory of the configured output_dir.                         |

#### Examples

| Input      | Resolves To                    |
|------------|--------------------------------|
| CutClip    | ~/Videos/tachytome/CutClip.mkv |
| ~/CutClip  | ~/CutClip.mkv                  |
| /CutClip   | /CutClip.mkv                   |
| ./CutClip  | /path-to-source/CutClip.mkv    |
| ../CutClip | ~/Videos/CutClip.mkv           |

#### Display

To keep the menu narrow, paths are shown in their shortest form:
- under the source file's directory as `./Repo/Funny/MyClip.mkv`
- under the home directory as `~/Videos/tachytome/MyClip.mkv` (`~\Videos\...` on Windows)
- whichever of the two is shorter when both apply, otherwise the full path
- `file_path_display` changes that, and the Render Queue's rows: `absolute`, `full`, `short` (default) with folders cut to `file_path_dir_length` letters, e.g. `~/Vid/tac/MyClip.mkv`, or `last` for the file name

While typing a path, the fully expanded path is shown below the input and updates as you type.<br>
This only affects what is displayed, ffmpeg and the render queue always use the full path.

#### Containers

`mkv` holds the most, other containers get what they can hold.<br>
Anything a render would lose is listed in one dialog before it's queued, `y` or Enter renders anyway, `n` or Esc cancels.<br>
Below it are the containers that would keep all of it, if any.<br>
Changing the path of a queued render to another container in the [Render Queue](#render-queue) asks the same way.
- Subtitles become `mov_text` in `mp4`, `mov` and `m4v` and WebVTT in `webm`.<br>
  Styled ASS/SSA subtitles lose their fonts, colors and positions there, picture subtitles like PGS are left out.<br>
  `avi`, `flv` and `wmv` hold no subtitles and `ts` only DVB ones.
- Attachments like fonts only go in `mkv`.
- The timecode phones and cameras write is kept in `mkv`, `mp4`, `mov` and `webm`.
- GoPro telemetry is kept in `mp4` and `mov`, other data tracks can't be copied by ffmpeg and are left out.
- Audio the container can't hold is re-encoded, to Opus in `webm` and AAC in `mov`, `m4v`, `avi`, `flv` and `wmv`.
- Containers that hold one audio track, like `mp3` and `wav`, keep only the first mix or track.
- Cover pictures the container can't hold are left out.
- Video the container can't hold stops the render before it's queued.<br>
  `webm` holds AV1 and VP9, `mov` H.264 and H.265, `m4v` H.264 and `wmv` anything but H.265.

#### URLs

Media URLs mpv plays directly, e.g. `https://example.com/clip.mp4`, render like files, named after the title mpv shows.<br>
The headers, user agent and referrer mpv sends go to ffmpeg too, the headers are never saved, so a recovered render that needs them is skipped.<br>
`appending://` files still being downloaded render from the file, or from it without `.part` once it's renamed.<br>
Pages mpv plays through yt-dlp, e.g. YouTube, download the cut in the best quality first, then queue like a file.<br>
yt-dlp is the one mpv uses, with its `ytdl-raw-options`, the download is deleted once its renders are done.

### Screenshot

Screenshot, `y` in the menu, copies the current frame to the clipboard at the video's own resolution, without black bars or the Tachytome menu.<br>
It includes the subtitles, set `screenshot_subtitles=no` for the bare frame.<br>
`screenshot_format` picks the format, `png` by default, or `jpg`, `webp`, `jxl` or `avif`, the clipboard gets that same format.<br>
On Windows and Mac `webp`, `jxl` and `avif` are copied as PNG, FFmpeg converts them.<br>
Nothing is saved by default, set `screenshot_save=yes` to also save it.<br>
Saved screenshots go to `output_dir`, the same dir as renders, or to `screenshot_dir` when it's set, which takes the same [prefixes](#prefixes) as Path, e.g. `~/Pictures` or `./` for the source's dir.<br>
They're named after the source and the time, with no spaces or characters a shell needs quoted, e.g. `My Video (2024).mkv` at 1:23.456 gives `My_Video_2024_00-01-23.456.png`.<br>
Spaces become the `space_replacement`, or `_` when that's a space, and a second screenshot of the same frame gets `_2` instead of overwriting the first.<br>
Copying uses PowerShell on Windows, `osascript` on Mac and wl-clipboard or xclip on Linux, see [Dependencies](#dependencies).

#### Quality

Quality, compression effort and the rest are Tachytome options, set in your config or the [Config Editor](#config-editor) under Screenshot.<br>
They're mpv's own [screenshot options](https://mpv.io/manual/stable/#screenshot), used only for Tachytome's screenshots, mpv's own keep what's in `mpv.conf`.<br>
A value mpv rejects, e.g. `screenshot_jpeg_quality=500`, warns and the screenshot uses mpv's own.

| Format | Option                          | Default                           | Description                                                                                 |
|--------|---------------------------------|-----------------------------------|---------------------------------------------------------------------------------------------|
| all    | `screenshot_tag_colorspace`     | `yes`                             | Tags the video's colorspace, off or unsupported converts to sRGB.                           |
| all    | `screenshot_high_bit_depth`     | `yes`                             | Keeps the source's bit depth, 10-bit sources can give huge 16-bit PNGs.                     |
| all    | `screenshot_sw`                 | `no`                              | Renders the screenshot in software instead of on the GPU.                                   |
| png    | `screenshot_png_compression`    | `7`                               | 0 to 9, higher is smaller and slower, always lossless.                                      |
| png    | `screenshot_png_filter`         | `5`                               | 0 none, 1 sub, 2 up, 3 average, 4 Paeth, 5 mixed, best for most images.                     |
| jpg    | `screenshot_jpeg_quality`       | `90`                              | 0 to 100, higher is better.                                                                 |
| jpg    | `screenshot_jpeg_source_chroma` | `yes`                             | Keeps the video's chroma subsampling, off uses libjpeg's default.                           |
| webp   | `screenshot_webp_quality`       | `75`                              | 0 to 100, higher is better.                                                                 |
| webp   | `screenshot_webp_compression`   | `4`                               | 0 to 6, higher is smaller and slower, also affects lossy quality.                           |
| webp   | `screenshot_webp_lossless`      | `no`                              | Lossless, ignores the quality.                                                              |
| jxl    | `screenshot_jxl_distance`       | `0`                               | 0 to 15, lower is better, 0 lossless, 0.1 visually lossless, 1 about JPEG 90.               |
| jxl    | `screenshot_jxl_effort`         | `5`                               | 1 to 9, higher is usually smaller and slower, mpv stops at 9 though libjxl goes to 10.      |
| avif   | `screenshot_avif_encoder`       | `libaom-av1`                      | AV1 encoder, e.g. `libsvtav1`.                                                              |
| avif   | `screenshot_avif_pixfmt`        |                                   | Pixel format, e.g. `yuv420p`, empty picks one close to the source.                          |
| avif   | `screenshot_avif_opts`          | `usage=allintra,crf=0,cpu-used=8` | Encoder options, `crf` is quality, lower is better, the default only works with libaom-av1. |

E.g. visually lossless JPEG XL at a higher effort:
```
screenshot_format=jxl
screenshot_jxl_distance=0.1
screenshot_jxl_effort=7
```

## Contributing

If you are interested in contributing, feel free to just open a PR.<br>
The only thing I ask you to do is follow the [commit naming convention](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI is allowed as long as you fully review, understand and, most importantly, test the code.

Releases bump the version in [`src/version.lua`](./src/version.lua).<br>
A release that breaks old configs or files adds a handler to [`src/migrations`](./src/migrations), named after the version, e.g. `3_0_0.lua`, and listed in [`src/migrate.lua`](./src/migrate.lua).<br>
A handler has `detect` for installs without a version file, `prepare` for silent moves on start, and `plan`, `apply` and `skip` for changes the user decides on.<br>
Keep a copy of the previous version's builtin files in `src/migrations/<version>/` when the handler needs to tell user changes from defaults.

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
