# Video and Audio

The Video and Audio submenus, `v` and `a` in the menu.

## Encoders

| Encoder                                 | Runs on | Quality          | Preset     | Good for                                                 |
|-----------------------------------------|---------|------------------|------------|----------------------------------------------------------|
| `av1`                                   | CPU     | `35`             | `4`        | Smallest files, best quality, widely supported. Default. |
| `aom_av1`                               | CPU     | `32`             | `5`        | Keeps HDR10+, much slower.                               |
| `h265`                                  | CPU     | `20`             | `slower`   | Balancing size, quality and speed.                       |
| `h264`                                  | CPU     | `20`             | `slower`   | Compatibility only, far less efficient.                  |
| `nv_av1`                                | Nvidia  | `25`             | `p7`       | AV1 much faster, larger files.                           |
| `nv_h265`                               | Nvidia  | `20`             | `p7`       | H265 much faster, larger files.                          |
| `nv_h264`                               | Nvidia  | `20`             | `p7`       | H264 much faster, larger files.                          |
| `amd_av1`, `amd_h265`, `amd_h264`       | AMD     | `25`, `20`, `20` | `quality`  | Same, on AMD.                                            |
| `intel_av1`, `intel_h265`, `intel_h264` | Intel   | `25`, `20`, `20` | `veryslow` | Same, on Intel.                                          |

Quality and Preset in the table are the recommended ones, picking an encoder sets them.<br>
The list only has what this machine and your turned on [devices](devices.md) can do, next to what only another device can do is its name.<br>
Without the tachytome daemon it has all of them.

| Option    | Does                                                                                                                                                                                                                    |
|-----------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Quality   | Lower is better quality and a larger file, `0`-`63` for AV1, `0`-`51` for the rest, `amd_av1` and `intel_av1`, Intel starts at `1`.                                                                                     |
| Preset    | More effort is slower but smaller at the same quality.<br>`av1` `0`-`13`, `aom_av1` `0`-`6`, `h265`/`h264` `placebo`-`ultrafast`, `nv_` `p7`-`p1`, `amd_` `quality`/`balanced`/`speed`, `intel_` `veryslow`-`veryfast`. |
| FPS       | Empty keeps the source's, variable FPS stays variable.                                                                                                                                                                  |
| Keyframes | Max distance between keyframes, e.g. `120` frames or `2s`.<br>Shorter seeks faster but makes larger files, empty matches the source, or the encoder's default under a second.                                           |

## Cuts

| Option       | Does                                                                                                                                                                                               |
|--------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Accurate Cut | Cuts at the exact frame, millisecond precise however far in. On by default, keep it on.                                                                                                            |
| Lossless Cut | Copies without re-encoding, instant and untouched, but larger files.<br>Turns off Accurate Cut, [Resolution](resolution.md) and [Effects](effects.md), mixes still get encoded, ignores Keyframes. |

## Audio

`copy`, the default, `opus`, `aac`, `mp3`, `flac`, `vorbis` and `pcm`.

- Anything but `copy` re-encodes every kept track.
- `copy` re-encodes only when it has to, for [effects](effects.md), [mixes](tracks.md), a set bitrate or a [container](containers.md) that can't hold the codec, keeping the codec where it can.
- Bitrate, e.g. `128k`, re-encodes every kept track.<br>
  Empty keeps the source's when the codec stays, otherwise the best: 256k per channel for Opus and AAC, 320k for MP3, quality 10 for Vorbis.<br>
  FLAC and PCM ignore it, lossless sources aren't re-encoded just for it.
