# Screenshot

`y` in the menu copies the current frame to the clipboard.<br>
At the video's own resolution, no black bars, no Tachytome menu, subtitles included.

| Option                 | Does                                                                                      |
|------------------------|-------------------------------------------------------------------------------------------|
| `screenshot_format`    | `png`, `jpg`, `webp`, `jxl` or `avif`, the clipboard gets the same.                       |
| `screenshot_subtitles` | `no` for the bare frame.                                                                  |
| `screenshot_save`      | `yes` saves it too.                                                                       |
| `screenshot_dir`       | Where saved ones go, `output_dir` when empty, takes the same [prefixes](path.md) as Path. |

- Windows and Mac get `webp`, `jxl` and `avif` as PNG, FFmpeg converts them.
- Saved ones are named after the source and time with nothing a shell needs quoted, `My Video (2024).mkv` at 1:23.456 is `My_Video_2024_00-01-23.456.png`.
- Spaces become `space_replacement`, `_` when that's a space, the same frame twice gets `_2`.
- Copying uses PowerShell on Windows, `osascript` on Mac, wl-clipboard or xclip on Linux.
- The `screenshot` [global key](menu.md#global-keys) works on any screen.

## Quality

These are mpv's own [screenshot options](https://mpv.io/manual/stable/#screenshot), only used for Tachytome's screenshots, mpv's keep what's in `mpv.conf`.<br>
A value mpv rejects warns and uses mpv's own.

| Format | Option                          | Default                           | Does                                                                                 |
|--------|---------------------------------|-----------------------------------|--------------------------------------------------------------------------------------|
| all    | `screenshot_tag_colorspace`     | `yes`                             | Tags the colorspace, off converts to sRGB.                                           |
| all    | `screenshot_high_bit_depth`     | `yes`                             | Keeps the bit depth, 10-bit sources can give huge 16-bit PNGs.                       |
| all    | `screenshot_sw`                 | `no`                              | Renders in software instead of on the GPU.                                           |
| png    | `screenshot_png_compression`    | `7`                               | `0`-`9`, higher is smaller and slower, always lossless.                              |
| png    | `screenshot_png_filter`         | `5`                               | `0` none, `1` sub, `2` up, `3` average, `4` Paeth, `5` mixed.                        |
| jpg    | `screenshot_jpeg_quality`       | `90`                              | `0`-`100`, higher is better.                                                         |
| jpg    | `screenshot_jpeg_source_chroma` | `yes`                             | Keeps the chroma subsampling, off uses libjpeg's default.                            |
| webp   | `screenshot_webp_quality`       | `75`                              | `0`-`100`, higher is better.                                                         |
| webp   | `screenshot_webp_compression`   | `4`                               | `0`-`6`, higher is smaller and slower.                                               |
| webp   | `screenshot_webp_lossless`      | `no`                              | Lossless, ignores the quality.                                                       |
| jxl    | `screenshot_jxl_distance`       | `0`                               | `0`-`15`, lower is better, `0` lossless, `0.1` visually lossless, `1` about JPEG 90. |
| jxl    | `screenshot_jxl_effort`         | `5`                               | `1`-`9`, higher is usually smaller and slower.                                       |
| avif   | `screenshot_avif_encoder`       | `libaom-av1`                      | e.g. `libsvtav1`.                                                                    |
| avif   | `screenshot_avif_pixfmt`        |                                   | e.g. `yuv420p`, empty picks one close to the source.                                 |
| avif   | `screenshot_avif_opts`          | `usage=allintra,crf=0,cpu-used=8` | `crf` is quality, lower is better, the default only works with libaom-av1.           |

Visually lossless JPEG XL, a bit more effort:
```
screenshot_format=jxl
screenshot_jxl_distance=0.1
screenshot_jxl_effort=7
```
