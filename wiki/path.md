# Path

Tachytome offers powerful path resolution.<br>
Config includes the `output_dir` option which you can set to the path you most commonly use, by default `~/Videos/tachytome`.<br>
The default name is the source's name, or the title an app sets with mpv's `force-media-title`, with `suffix`, ` Remuxed` by default, added only when it goes in the source's own directory, so it never overwrites the source.<br>
Overwriting an existing file, the source included, moves the old one to the trash once the render finishes.

## History

| Keybind     | Action   | Description                                              |
|-------------|----------|----------------------------------------------------------|
| Up/ctrl+k   | Previous | Select previous item in history, cursor goes to its end. |
| Down/ctrl+j | Next     | Select next item in history, cursor goes to its end.     |

## Prefixes

| Prefix | Resolves To                                                            |
|--------|------------------------------------------------------------------------|
|        | Relative to the configured output_dir.                                 |
| ~      | Home on Unix, user directory on Windows.                               |
| /      | Root directory.                                                        |
| ./     | Directory where the source file is, mpv's working directory for a URL. |
| ../    | Parent directory of the configured output_dir.                         |

## Examples

| Input      | Resolves To                    |
|------------|--------------------------------|
| CutClip    | ~/Videos/tachytome/CutClip.mkv |
| ~/CutClip  | ~/CutClip.mkv                  |
| /CutClip   | /CutClip.mkv                   |
| ./CutClip  | /path-to-source/CutClip.mkv    |
| ../CutClip | ~/Videos/CutClip.mkv           |

## Display

To keep the menu narrow, paths are shown in their shortest form:
- under the source file's directory as `./Repo/Funny/MyClip.mkv`
- under the home directory as `~/Videos/tachytome/MyClip.mkv` (`~\Videos\...` on Windows)
- whichever of the two is shorter when both apply, otherwise the full path
- `file_path_display` changes that, and the Render Queue's rows: `absolute`, `full`, `short` (default) with folders cut to `file_path_dir_length` letters, e.g. `~/Vid/tac/MyClip.mkv`, or `last` for the file name

While typing a path, the fully expanded path is shown below the input and updates as you type.<br>
This only affects what is displayed, ffmpeg and the render queue always use the full path.

## Containers

`mkv` holds the most, other containers get what they can hold.<br>
Anything a render would lose is listed in one dialog before it's queued, `y` or Enter renders anyway, `n` or Esc cancels.<br>
Below it are the containers that would keep all of it, if any.<br>
Changing the path of a queued render to another container in the [Render Queue](render-queue.md) asks the same way.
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

## Audio Export

End the [Path](#path) with an audio extension to export audio only, e.g. `clip.opus` or `clip.mp3`.<br>
Supported formats are `mka`, `opus`, `ogg`, `oga`, `m4a`, `mp3`, `aac`, `flac` and `wav`, video and subtitles are dropped.<br>
With the `copy` encoder the audio is copied when the format can hold it, otherwise it's re-encoded with the format's own codec, e.g. Opus for `.opus`, AAC for `.m4a`.<br>
The typed format also wins over a picked Audio Encoder it can't hold, e.g. the `mp3` encoder with `clip.opus` gives Opus.<br>
Audio is only re-encoded when needed: a codec the format can't hold, audio effects, a mixed track, a picked encoder or a set bitrate.<br>
Re-encoded audio keeps the source bitrate when the codec stays the same, otherwise it uses the highest quality, 256k per channel for Opus and AAC, 320k for MP3 and quality 10 for Vorbis.<br>
`opus`, `mp3`, `aac`, `flac` and `wav` hold a single track, the first mix, or the first kept track without one.<br>
Dropping every video track in the [Tracks](tracks.md#tracks-list) list switches the default name to an audio format, so it's never re-encoded just to fit.<br>
A single kept track uses its own format, e.g. `.opus` for Opus, `.m4a` for AAC or `.flac` for FLAC, several tracks use `.mka`, Matroska for audio.<br>
Pick which audio tracks are exported in the [Tracks](tracks.md#tracks-list) list.

## URLs

Media URLs mpv plays directly, e.g. `https://example.com/clip.mp4`, render like files, named after the title mpv shows.<br>
The headers, user agent and referrer mpv sends go to ffmpeg too, the headers are never saved, so a recovered render that needs them is skipped.<br>
`appending://` files still being downloaded render from the file, or from it without `.part` once it's renamed.<br>
Pages mpv plays through yt-dlp, e.g. YouTube, download the cut in the best quality first, then queue like a file.<br>
yt-dlp is the one mpv uses, with its `ytdl-raw-options`, the download is deleted once its renders are done.
