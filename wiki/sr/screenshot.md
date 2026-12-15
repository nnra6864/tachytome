# Снимак екрана

`y` у менију копира тренутни фрејм у клипборд.<br>
У резолуцији самог видеа, без црних трака, без Tachytome менија, са титловима.

| Опција                 | Ради                                                                                     |
|------------------------|------------------------------------------------------------------------------------------|
| `screenshot_format`    | `png`, `jpg`, `webp`, `jxl` или `avif`, клипборд добија исто.                            |
| `screenshot_subtitles` | `no` за голи фрејм.                                                                      |
| `screenshot_save`      | `yes` га и чува.                                                                         |
| `screenshot_dir`       | Где иду сачувани, `output_dir` кад је празно, прима исте [префиксе](path.md) као Путања. |

- Windows и Mac добијају `webp`, `jxl` и `avif` као PNG, FFmpeg их конвертује.
- Сачувани се зову по извору и времену, без ичега што shell мора да стави под наводнике, `My Video (2024).mkv` на 1:23.456 је `My_Video_2024_00-01-23.456.png`.
- Размаци постају `space_replacement`, `_` кад је то размак, исти фрејм два пута добија `_2`.
- Копирање користи PowerShell на Windowsu, `osascript` на Мацу, wl-clipboard или xclip на Linuxu.
- [Глобални тастер](menu.md#global-keys) `screenshot` ради на сваком екрану.

## Квалитет <a id="quality"></a>

Ово су mpv-ove [опције снимка екрана](https://mpv.io/manual/stable/#screenshot), користе се само за Tachytome снимке, mpv-ovi задржавају оно из `mpv.conf`.<br>
Вредност коју mpv одбије упозорава и користи mpv-ovu.

| Формат | Опција                          | Подразумевано                     | Ради                                                                                    |
|--------|---------------------------------|-----------------------------------|-----------------------------------------------------------------------------------------|
| сви    | `screenshot_tag_colorspace`     | `yes`                             | Означава простор боја, искључено конвертује у sRGB.                                     |
| сви    | `screenshot_high_bit_depth`     | `yes`                             | Задржава дубину боје, 10-bitni извори могу дати огромне 16-bitne PNG-ove.               |
| сви    | `screenshot_sw`                 | `no`                              | Рендерује софтверски уместо на графичкој.                                               |
| png    | `screenshot_png_compression`    | `7`                               | `0`-`9`, више је мање и спорије, увек без губитака.                                     |
| png    | `screenshot_png_filter`         | `5`                               | `0` none, `1` sub, `2` up, `3` average, `4` Paeth, `5` mixed.                           |
| jpg    | `screenshot_jpeg_quality`       | `90`                              | `0`-`100`, више је боље.                                                                |
| jpg    | `screenshot_jpeg_source_chroma` | `yes`                             | Задржава подузорковање боје, искључено користи libjpeg-ovo подразумевано.               |
| webp   | `screenshot_webp_quality`       | `75`                              | `0`-`100`, више је боље.                                                                |
| webp   | `screenshot_webp_compression`   | `4`                               | `0`-`6`, више је мање и спорије.                                                        |
| webp   | `screenshot_webp_lossless`      | `no`                              | Без губитака, занемарује квалитет.                                                      |
| jxl    | `screenshot_jxl_distance`       | `0`                               | `0`-`15`, мање је боље, `0` без губитака, `0.1` визуелно без губитака, `1` око JPEG 90. |
| jxl    | `screenshot_jxl_effort`         | `5`                               | `1`-`9`, више је обично мање и спорије.                                                 |
| avif   | `screenshot_avif_encoder`       | `libaom-av1`                      | нпр. `libsvtav1`.                                                                       |
| avif   | `screenshot_avif_pixfmt`        |                                   | нпр. `yuv420p`, празно бира неки близак извору.                                         |
| avif   | `screenshot_avif_opts`          | `usage=allintra,crf=0,cpu-used=8` | `crf` је квалитет, мање је боље, подразумевано ради само са libaom-av1.                 |

Визуелно без губитака JPEG XL, мало више труда:
```
screenshot_format=jxl
screenshot_jxl_distance=0.1
screenshot_jxl_effort=7
```