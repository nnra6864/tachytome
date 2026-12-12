# Containers

`container=mkv` by default, it holds the most.<br>
Empty uses the source's, an extension typed in the [Path](path.md) wins for that render, e.g. `clip.mp4`.

Anything a render would lose is listed in one dialog before it's queued, `y` or Enter renders anyway, `n` or Esc cancels.<br>
Below it are the containers that would keep it all.<br>
Changing a queued render's path to another container asks the same.

## What they hold

| Container          | Video                 | Audio not held becomes | Subtitles                         | Other                                    |
|--------------------|-----------------------|------------------------|-----------------------------------|------------------------------------------|
| `mkv`              | Anything              | -                      | Anything                          | Attachments, e.g. fonts, timecode.       |
| `mp4`              | Anything              | -                      | `mov_text`                        | Timecode, GoPro telemetry.               |
| `mov`              | H264, H265            | AAC                    | `mov_text`                        | Timecode, GoPro telemetry.               |
| `m4v`              | H264                  | AAC                    | `mov_text`                        |                                          |
| `webm`             | AV1, VP9, VP8         | Opus                   | WebVTT                            | Timecode.                                |
| `wmv`              | H264, AV1, VP9        | AAC                    | None                              |                                          |
| `avi`, `flv`       | Anything              | AAC                    | None                              |                                          |
| `ts`               | Anything              | -                      | DVB only                          |                                          |

- Styled ASS/SSA subtitles lose fonts, colors and positions in `mov_text` and WebVTT, picture ones like PGS are left out.
- Attachments only go in `mkv`.
- The timecode phones and cameras write is kept in `mkv`, `mp4`, `mov` and `webm`.
- Other data tracks can't be copied by ffmpeg and are left out.
- Cover pictures a container can't hold are left out.
- Video a container can't hold stops the render before it's queued.

## Audio only

End the path with an audio extension, e.g. `clip.opus`, video and subtitles are dropped.

| Format                       | Holds                                                     |
|------------------------------|-----------------------------------------------------------|
| `mka`, `ogg`, `oga`, `m4a`   | Every kept track.                                         |
| `opus`, `mp3`, `aac`, `flac`, `wav` | One track, the first mix, or the first kept track. |

- With `copy` the audio is copied when the format can hold it, otherwise it gets the format's codec, e.g. Opus for `.opus`, AAC for `.m4a`.
- The format also wins over an Audio Encoder it can't hold, `mp3` with `clip.opus` gives Opus.
- Audio is only re-encoded when it has to be, see [Video and Audio](video-audio.md#audio).
- Dropping every video track in [Tracks](tracks.md) switches the default name to an audio format, so nothing is re-encoded just to fit.<br>
  One track uses its own, e.g. `.opus`, `.m4a`, `.flac`, several use `.mka`.
