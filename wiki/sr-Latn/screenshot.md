# Snimak ekrana

`y` u meniju kopira trenutni frejm u klipbord.<br>
U rezoluciji samog videa, bez crnih traka, bez Tachytome menija, sa titlovima.

| Opcija                 | Radi                                                                                      |
|------------------------|-------------------------------------------------------------------------------------------|
| `screenshot_format`    | `png`, `jpg`, `webp`, `jxl` ili `avif`, klipbord dobija isto.                             |
| `screenshot_subtitles` | `no` za goli frejm.                                                                       |
| `screenshot_save`      | `yes` ga i čuva.                                                                          |
| `screenshot_dir`       | Gde idu sačuvani, `output_dir` kad je prazno, prima iste [prefikse](path.md) kao Putanja. |

- Windows i Mac dobijaju `webp`, `jxl` i `avif` kao PNG, FFmpeg ih konvertuje.
- Sačuvani se zovu po izvoru i vremenu, bez ičega što shell mora da stavi pod navodnike, `My Video (2024).mkv` na 1:23.456 je `My_Video_2024_00-01-23.456.png`.
- Razmaci postaju `space_replacement`, `_` kad je to razmak, isti frejm dva puta dobija `_2`.
- Kopiranje koristi PowerShell na Windowsu, `osascript` na Macu, wl-clipboard ili xclip na Linuxu.
- [Globalni taster](menu.md#global-keys) `screenshot` radi na svakom ekranu.

## Kvalitet <a id="quality"></a>

Ovo su mpv-ove [opcije snimka ekrana](https://mpv.io/manual/stable/#screenshot), koriste se samo za Tachytome snimke, mpv-ovi zadržavaju ono iz `mpv.conf`.<br>
Vrednost koju mpv odbije upozorava i koristi mpv-ovu.

| Format | Opcija                          | Podrazumevano                     | Radi                                                                                      |
|--------|---------------------------------|-----------------------------------|-------------------------------------------------------------------------------------------|
| svi    | `screenshot_tag_colorspace`     | `yes`                             | Označava prostor boja, isključeno konvertuje u sRGB.                                      |
| svi    | `screenshot_high_bit_depth`     | `yes`                             | Zadržava dubinu boje, 10-bitni izvori mogu dati ogromne 16-bitne PNG-ove.                 |
| svi    | `screenshot_sw`                 | `no`                              | Renderuje softverski umesto na grafičkoj.                                                 |
| png    | `screenshot_png_compression`    | `7`                               | `0`-`9`, više je manje i sporije, uvek bez gubitaka.                                      |
| png    | `screenshot_png_filter`         | `5`                               | `0` none, `1` sub, `2` up, `3` average, `4` Paeth, `5` mixed.                             |
| jpg    | `screenshot_jpeg_quality`       | `90`                              | `0`-`100`, više je bolje.                                                                 |
| jpg    | `screenshot_jpeg_source_chroma` | `yes`                             | Zadržava poduzorkovanje boje, isključeno koristi libjpeg-ovo podrazumevano.               |
| webp   | `screenshot_webp_quality`       | `75`                              | `0`-`100`, više je bolje.                                                                 |
| webp   | `screenshot_webp_compression`   | `4`                               | `0`-`6`, više je manje i sporije.                                                         |
| webp   | `screenshot_webp_lossless`      | `no`                              | Bez gubitaka, zanemaruje kvalitet.                                                        |
| jxl    | `screenshot_jxl_distance`       | `0`                               | `0`-`15`, manje je bolje, `0` bez gubitaka, `0.1` vizuelno bez gubitaka, `1` oko JPEG 90. |
| jxl    | `screenshot_jxl_effort`         | `5`                               | `1`-`9`, više je obično manje i sporije.                                                  |
| avif   | `screenshot_avif_encoder`       | `libaom-av1`                      | npr. `libsvtav1`.                                                                         |
| avif   | `screenshot_avif_pixfmt`        |                                   | npr. `yuv420p`, prazno bira neki blizak izvoru.                                           |
| avif   | `screenshot_avif_opts`          | `usage=allintra,crf=0,cpu-used=8` | `crf` je kvalitet, manje je bolje, podrazumevano radi samo sa libaom-av1.                 |

Vizuelno bez gubitaka JPEG XL, malo više truda:
```
screenshot_format=jxl
screenshot_jxl_distance=0.1
screenshot_jxl_effort=7
```
