# Screenshot

Screenshot, `y` in the menu, copies the current frame to the clipboard at the video's own resolution, without black bars or the Tachytome menu.<br>
It includes the subtitles, set `screenshot_subtitles=no` for the bare frame.<br>
`screenshot_format` picks the format, `png` by default, or `jpg`, `webp`, `jxl` or `avif`, the clipboard gets that same format.<br>
On Windows and Mac `webp`, `jxl` and `avif` are copied as PNG, FFmpeg converts them.<br>
Nothing is saved by default, set `screenshot_save=yes` to also save it.<br>
Saved screenshots go to `output_dir`, the same dir as renders, or to `screenshot_dir` when it's set, which takes the same [prefixes](path.md#prefixes) as Path, e.g. `~/Pictures` or `./` for the source's dir.<br>
They're named after the source and the time, with no spaces or characters a shell needs quoted, e.g. `My Video (2024).mkv` at 1:23.456 gives `My_Video_2024_00-01-23.456.png`.<br>
Spaces become the `space_replacement`, or `_` when that's a space, and a second screenshot of the same frame gets `_2` instead of overwriting the first.<br>
Copying uses PowerShell on Windows, `osascript` on Mac and wl-clipboard or xclip on Linux, see [Dependencies](installation.md#dependencies).

## Quality

Quality, compression effort and the rest are Tachytome options, set in your config or the [Config Editor](config.md#config-editor) under Screenshot.<br>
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
