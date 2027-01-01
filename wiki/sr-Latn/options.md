# Opcije

Svaka opcija, njen tip i podrazumevana vrednost.<br>
Postavljaju se u [Uređivaču konfiguracije](settings.md#config-editor) ili u [konfiguraciji](config.md), npr. `quality=40`.

## Opšte <a id="general"></a>

Vidi [Prevodi](translations.md) i [Ažuriranje](upgrading.md#update).

| Opcija         | Opis                                                                                                                         | Tip    | Podrazumevano |
|----------------|------------------------------------------------------------------------------------------------------------------------------|--------|---------------|
| `language`     | automatski prati jezik sistema<br>e upisuje nov kod, npr. de, da započne jezik                                               | string | `auto`        |
| `version`      | Verzija koju Ažuriranje instalira<br>`latest` najnovije izdanje<br>`master` grana<br>`2.1` najnovija verzija koja se poklapa | string | `latest`      |
| `update_check` | Proverava ažuriranje kad se meni prvi put otvori, javlja jednom po verziji                                                   | bool   | `no`          |

## Meni <a id="menu"></a>

Vidi [Meni](menu.md), [Interfejs](interface.md) i [Putanja](path.md#display).

| Opcija                 | Opis                                                                                                                                                                       | Tip                                 | Podrazumevano |
|------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------|---------------|
| `selected_menu`        | default, simple ili neka od vaših .menu datoteka                                                                                                                           | string                              | `default`     |
| `tips`                 | Opisi ispod lista i saveti ispod unosa                                                                                                                                     | bool                                | `yes`         |
| `key_hints`            | Tasteri na dnu lista, unosa i dijaloga                                                                                                                                     | bool                                | `yes`         |
| `help_viewer`          | Gde `?` otvara dokumentaciju<br>`pretraživač` viki na internetu<br>`mpv` viki ovde, bez interneta                                                                          | `browser`, `mpv`                    | `browser`     |
| `help_hint`            | Savet `? pomoć` ispod menija i ekrana<br>`automatski` dok prvi put ne iskoristite `?`<br>`prikaži` uvek<br>`sakrij` nikad                                                  | `auto`, `show`, `hide`              | `auto`        |
| `key_repeat_delay`     | Koliko ms držan taster čeka pre ponavljanja                                                                                                                                | int                                 | `250`         |
| `key_repeat_rate`      | Ponavljanja u sekundi, 0 ga isključuje                                                                                                                                     | int                                 | `25`          |
| `layer_preview`        | Pregled sloja pod kursorom u Rezoluciji i Trakama<br>`uključeno` naslov prikazuje rezultat posle njega<br>`isključeno` svaki sloj prikazuje svoj                           | bool                                | `yes`         |
| `menu_path_separator`  | Između podmenija u naslovima, npr. Tac/Video                                                                                                                               | string                              | `/`           |
| `menu_path_display`    | Kako naslovi pokazuju gde ste<br>`cela` Tachytome/Video<br>`skraćena` Tac/Video<br>`poslednji` Video                                                                       | `full`, `short`, `last`             | `short`       |
| `menu_path_dir_length` | Koliko slova skraćeni naslovi čuvaju po delu                                                                                                                               | int                                 | `3`           |
| `file_path_display`    | Kako se prikazuju putanje fajlova<br>`apsolutna` /home/me/Videos/clips/test.mkv<br>`cela` ~/Videos/clips/test.mkv<br>`skraćena` ~/Vid/cli/test.mkv<br>`poslednji` test.mkv | `absolute`, `full`, `short`, `last` | `short`       |
| `file_path_dir_length` | Koliko slova skraćene putanje čuvaju po folderu                                                                                                                            | int                                 | `3`           |

## Izlaz <a id="output"></a>

Vidi [Putanja](path.md) i [Kontejneri](containers.md).

| Opcija              | Opis                                                                                                                                                                       | Tip             | Podrazumevano        |
|---------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------|----------------------|
| `output_dir`        | Gde idu renderi, prazno koristi direktorijum izvora                                                                                                                        | path            | `~/Videos/tachytome` |
| `container`         | Format izlaza, prazno koristi format izvora<br>Trake koje ne može da drži se pretvaraju ili izbacuju uz pitanje<br>mka, opus, ogg, m4a, mp3, aac, flac i wav su samo audio | string          | `mkv`                |
| `suffix`            | Dodaje se na podrazumevano ime da ne prepiše izvor                                                                                                                         | string          | ` Remuxed`           |
| `trash_source`      | Baca izvor u smeće kad se njegovi renderi završe                                                                                                                           | bool            | `yes`                |
| `join_next`         | Gde sledeće vodi sa [spojenog](join.md) videa<br>`posle` datoteka posle njegovih klipova, sledeći klip ako je nema<br>`klip` njegov sledeći klip                           | `after`, `clip` | `after`              |
| `space_replacement` | Zamenjuje razmake u imenima izlaza, prazno ih uklanja                                                                                                                      | string          | `_`                  |

## Video <a id="video"></a>

Vidi [Video i audio](video-audio.md).

| Opcija              | Opis                                                                                                                                           | Tip                                | Podrazumevano |
|---------------------|------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------|---------------|
| `video_encoder`     | nv_, amd_ i intel_ rade na grafičkoj, brži ali veće datoteke                                                                                   | [encoder](video-audio.md#encoders) | `av1`         |
| `quality`           | Manje je bolji kvalitet i veća datoteka                                                                                                        | int                                | `35`          |
| `fps`               | FPS rendera, prazno zadržava izvorni, promenljivi ostaje promenljiv                                                                            | float                              |               |
| `preset`            | Više truda daje manju datoteku istog kvaliteta                                                                                                 | string                             | `4`           |
| `lossless_cut`      | Seče bez ponovnog enkodiranja, odmah ali veće datoteke<br>Isključuje Precizan rez, Rezoluciju i Efekte                                         | bool                               | `no`          |
| `accurate_cut`      | Seče na tačan frejm, ne na najbliži ključni                                                                                                    | bool                               | `yes`         |
| `keyframe_interval` | Najviše frejmova, npr. 120, ili sekundi, npr. 2s, između ključnih frejmova<br>Kraći brže premotava ali pravi veće datoteke, prazno prati izvor | int or `Ns`                        |               |

## Audio <a id="audio"></a>

Vidi [Video i audio](video-audio.md#audio).

| Opcija          | Opis                                                                                       | Tip                                                   | Podrazumevano |
|-----------------|--------------------------------------------------------------------------------------------|-------------------------------------------------------|---------------|
| `audio_encoder` | copy zadržava audio izvora, ostali ponovo enkodiraju svaku zadržanu traku                  | `copy`, `opus`, `aac`, `mp3`, `flac`, `vorbis`, `pcm` | `copy`        |
| `audio_bitrate` | npr. 128k, ponovo enkodira svaku zadržanu traku, prazno zadržava izvorni ili bira najbolji | string                                                |               |

## Rezolucija <a id="resolution"></a>

Vidi [Rezolucija](resolution.md).

| Opcija               | Opis                                                                                                                                                                                                          | Tip                               | Podrazumevano |
|----------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------|---------------|
| `resolution_enabled` | Primenjuje lanac rezolucije na rendere                                                                                                                                                                        | bool                              | `no`          |
| `resolution`         | Slojevi se primenjuju redom, prazno zadržava izvor<br>Režim ili skaliranje posle veličine važi za nju, npr. 4:3 crop                                                                                          | [chain](resolution.md#chain)      |               |
| `resolution_mode`    | Režim za okvire i odnose strana koji ga ne postavljaju<br>`uklopi` staje unutra, ostatak popunjava<br>`pokrij` pokriva, višak seče<br>`razvuci` ne čuva odnos strana<br>`iseci` iseca sredinu, bez skaliranja | `fit`, `cover`, `stretch`, `crop` | `fit`         |
| `scaler_down`        | Za smanjivanje, lanczos je najoštriji, area mekši                                                                                                                                                             | [scaler](resolution.md#chain)     | `lanczos`     |
| `scaler_up`          | Za povećavanje, neighbor čuva oštre ivice piksela                                                                                                                                                             | [scaler](resolution.md#chain)     | `lanczos`     |
| `pad_color`          | Boja traka koje dodaje uklopi, npr. black ili 0x202020                                                                                                                                                        | ffmpeg color                      | `black`       |

```resolution
0.5x, 50%  množilac       1920x1080  okvir, popunjen po režimu
1280w      širina         720h       visina
720p       kraća strana   4:3        odnos strana
auto       seče crne trake
halfres    preset
```

## Trake <a id="tracks"></a>

Vidi [Trake](tracks.md).

| Opcija        | Opis                                                                                                                 | Tip                      | Podrazumevano |
|---------------|----------------------------------------------------------------------------------------------------------------------|--------------------------|---------------|
| `tracks`      | Slojevi se primenjuju redom, prazno zadržava sve trake<br>Liste su brojevi ili imena, all, none, @mixes ili @sources | [chain](tracks.md#chain) |               |
| `tracks_type` | Vrsta na kojoj se otvara lista Traka                                                                                 | `audio`, `video`         | `audio`       |

```tracks
keep <lista>                 zadržava samo ove
drop <lista>                 izbacuje ove
mix [lista] ["ime"] [at N]   dodaje miks
rename <traka> "ime"         postavlja naslov
move <traka> at N            pomera traku
video <lista>                zadržane video trake
combined                     preset
```

## Efekti <a id="effects"></a>

Vidi [Efekti](effects.md).

| Opcija            | Opis                                                | Tip  | Podrazumevano |
|-------------------|-----------------------------------------------------|------|---------------|
| `effects_enabled` | Primenjuje izabrane efekte na rendere               | bool | `no`          |
| `effects_presets` | Efekti izabrani pri pokretanju, npr. fade,blur_fade | list |               |

## Snimak ekrana <a id="screenshot"></a>

Vidi [Snimak ekrana](screenshot.md).

| Opcija                          | Opis                                                                                         | Tip                                 | Podrazumevano                     |
|---------------------------------|----------------------------------------------------------------------------------------------|-------------------------------------|-----------------------------------|
| `screenshot_save`               | Snimke ekrana i čuva, uvek se kopiraju                                                       | bool                                | `no`                              |
| `screenshot_dir`                | Gde idu snimci ekrana, prazno koristi Direktorijum izlaza                                    | path                                |                                   |
| `screenshot_format`             | Format u kom se kopiraju i čuvaju                                                            | `png`, `jpg`, `webp`, `jxl`, `avif` | `png`                             |
| `screenshot_subtitles`          | Uključuje titlove                                                                            | bool                                | `yes`                             |
| `screenshot_tag_colorspace`     | Označava prostor boja videa, isključeno pretvara u sRGB                                      | bool                                | `yes`                             |
| `screenshot_high_bit_depth`     | Zadržava dubinu boje izvora, 10-bitni mogu dati ogromne PNG-ove                              | bool                                | `yes`                             |
| `screenshot_jpeg_quality`       | Od 0 do 100, veće je bolje                                                                   | int                                 | `90`                              |
| `screenshot_jpeg_source_chroma` | Zadržava poduzorkovanje boje videa                                                           | bool                                | `yes`                             |
| `screenshot_png_compression`    | Od 0 do 9, veće je manje i sporije, uvek bez gubitaka                                        | int                                 | `7`                               |
| `screenshot_png_filter`         | 0 nijedan, 1 sub, 2 up, 3 average, 4 Paeth, 5 mixed, najbolji za većinu                      | int                                 | `5`                               |
| `screenshot_webp_lossless`      | Zanemaruje kvalitet                                                                          | bool                                | `no`                              |
| `screenshot_webp_quality`       | Od 0 do 100, veće je bolje                                                                   | int                                 | `75`                              |
| `screenshot_webp_compression`   | Od 0 do 6, veće je manje i sporije                                                           | int                                 | `4`                               |
| `screenshot_jxl_distance`       | Od 0 do 15, manje je bolje, 0 bez gubitaka, 0.1 vizuelno bez gubitaka                        | float                               | `0`                               |
| `screenshot_jxl_effort`         | Od 1 do 9, veće je manje i sporije                                                           | int                                 | `5`                               |
| `screenshot_avif_encoder`       | npr. libaom-av1 ili libsvtav1                                                                | string                              | `libaom-av1`                      |
| `screenshot_avif_pixfmt`        | npr. yuv420p, prazno bira jedan blizak izvoru                                                | string                              |                                   |
| `screenshot_avif_opts`          | ključ=vrednost,..., crf je kvalitet, manje je bolje<br>Podrazumevane rade samo sa libaom-av1 | string                              | `usage=allintra,crf=0,cpu-used=8` |
| `screenshot_sw`                 | Renderuje ih softverski umesto na grafičkoj                                                  | bool                                | `no`                              |

## Uređaji <a id="devices"></a>

Vidi [Uređaji](devices.md).

| Opcija               | Opis                                                                                                                               | Tip            | Podrazumevano |
|----------------------|------------------------------------------------------------------------------------------------------------------------------------|----------------|---------------|
| `device_grace`       | Koliko sekundi uređaj koji nestane zadržava svoj render, posle ga dobija drugi                                                     | int            | `60`          |
| `device_unreachable` | Šta kad uključen uređaj nije dostupan<br>`sledeći` upozorava i koristi sledeći<br>`stani` upozorava i pauzira red                  | `next`, `stop` | `next`        |

## Statistike <a id="stats"></a>

Vidi [Statistike](stats.md).

| Opcija                 | Opis                                                                                                 | Tip              | Podrazumevano |
|------------------------|------------------------------------------------------------------------------------------------------|------------------|---------------|
| `show_stats_screen`    | Prikazuje statistike posle renderovanja                                                              | bool             | `yes`         |
| `show_stats_terminal`  | Ispisuje statistike posle renderovanja                                                               | bool             | `yes`         |
| `show_stats_with_menu` | Prikazuje statistike uz meni                                                                         | bool             | `no`          |
| `stats_osd_time`       | Koliko sekundi statistike ostaju                                                                     | float            | `8`           |
| `stats_scope`          | Šta statistike broje<br>`u smeću` izvore koje je Tachytome bacio u smeće<br>`sve` svako renderovanje | `trashed`, `all` | `trashed`     |

## Tekst <a id="text"></a>

| Opcija            | Opis                                       | Tip    | Podrazumevano |
|-------------------|--------------------------------------------|--------|---------------|
| `font`            | Neka bude monospace, prazno bira sistemski | string |               |
| `font_size`       | Veličina teksta                            | int    | `18`          |
| `small_font_size` | Veličina saveta i opisa                    | int    | `16`          |
| `glow_size`       | Sjaj oko teksta, 0 ga isključuje           | float  | `2.5`         |
| `glow_blur`       | Od 0 oštre ivice do 1 potpuno zamućeno     | float  | `0.5`         |
| `glow_color`      | RRGGBB ili RRGGBBAA                        | color  | `000000FF`    |

## Boje <a id="colors"></a>

| Opcija           | Opis                                  | Tip    | Podrazumevano |
|------------------|---------------------------------------|--------|---------------|
| `text_color`     | Boja teksta                           | color  | `c3e6ed`      |
| `dim_text_color` | Saveti, opisi i trenutne vrednosti    | color  | `a3c5cc`      |
| `value_color`    | Vrednosti, npr. 30                    | color  | `51a6b8`      |
| `on_text`        | Pored prekidača i izabranih stavki    | string | `🞜`           |
| `on_color`       | Boja za uključeno                     | color  | `5eb97e`      |
| `off_text`       | Tekst za isključeno                   | string | `🞖`           |
| `off_color`      | Boja za isključeno                    | color  | `ba5b64`      |
| `warning_color`  | Greške u konfiguraciji ispod menija   | color  | `98b95d`      |
| `error_color`    | Boja grešaka                          | color  | `ba5b64`      |
| `flash_color`    | Boja kojom zatreperi pokrenuta stavka | color  | `4eb0b5`      |

## Kursor unosa <a id="input-cursor"></a>

Vidi [Interfejs](interface.md#inputs).

| Opcija              | Opis                                                                                           | Tip                         | Podrazumevano |
|---------------------|------------------------------------------------------------------------------------------------|-----------------------------|---------------|
| `cursor_style`      | Oblik kursora unosa<br>`crta` tanka linija<br>`podvlaka` linija ispod<br>`blok` popunjava znak | `bar`, `underline`, `block` | `bar`         |
| `cursor_color`      | Prazno koristi boju vrednosti                                                                  | color                       | `c3e6ed`      |
| `cursor_glow_size`  | 0 ga isključuje                                                                                | float                       | `1.5`         |
| `cursor_glow_blur`  | Od 0 oštre ivice do 1 potpuno zamućeno                                                         | float                       | `0.5`         |
| `cursor_glow_color` | Boja sjaja kursora                                                                             | color                       | `000000FF`    |
| `cursor_text_color` | Znak ispod blok kursora, prazno obrće boju                                                     | color                       |               |

## Animacije <a id="animations"></a>

| Opcija               | Opis                                                      | Tip                          | Podrazumevano    |
|----------------------|-----------------------------------------------------------|------------------------------|------------------|
| `flash_in_duration`  | Koliko sekundi pokrenuta stavka treperi                   | float                        | `0.1`            |
| `flash_in_easing`    | npr. ease_out_expo ili bezier(0.22, 1, 0.36, 1)           | [easing](effects.md#easings) | `ease_out_expo`  |
| `flash_out_duration` | Koliko sekundi treba da se vrati                          | float                        | `0.5`            |
| `flash_out_easing`   | Ublažavanje vraćanja                                      | [easing](effects.md#easings) | `ease_out_cubic` |
| `start_stagger`      | Sekunde između treptaja stavki kad se meni otvori         | float                        | `0.03`           |
| `start_in_duration`  | Treptaj kad se meni otvori, -1 koristi Trajanje treptaja  | float                        | `0.25`           |
| `start_in_easing`    | Prazno koristi Ublažavanje treptaja                       | [easing](effects.md#easings) | `ease_out_sine`  |
| `start_out_duration` | Vraćanje kad se meni otvori, -1 koristi Trajanje vraćanja | float                        | `0.75`           |
| `start_out_easing`   | Prazno koristi Ublažavanje vraćanja                       | [easing](effects.md#easings) | `ease_out_cubic` |
