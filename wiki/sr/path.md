# Putanja

`p` u meniju imenuje izlaz.<br>
Samo ime ide u `output_dir`, podrazumevano `~/Videos/tachytome`, cela putanja se vidi ispod unosa dok kucate.

| Unos          | Ide u                                                                                 |
|---------------|---------------------------------------------------------------------------------------|
| `CutClip`     | `~/Videos/tachytome/CutClip.mkv`                                                      |
| `~/CutClip`   | `~/CutClip.mkv`                                                                       |
| `/CutClip`    | `/CutClip.mkv`                                                                        |
| `./CutClip`   | Pored izvora.                                                                         |
| `../CutClip`  | `~/Videos/CutClip.mkv`, roditelj od `output_dir`.                                     |
| `CutClip.mp4` | mp4, ekstenzija pobeđuje `container` za taj render, vidi [Kontejneri](containers.md). |

| Prefiks | U odnosu na                                 |
|---------|---------------------------------------------|
|         | `output_dir`.                               |
| `~`     | Home, vaš korisnički folder na Windowsu.    |
| `/`     | Koren.                                      |
| `./`    | Folder izvora, mpv-ov radni folder za link. |
| `../`   | Roditelj od `output_dir`.                   |

`Up`/`Ctrl+k` i `Down`/`Ctrl+j` idu kroz putanje koje ste ranije koristili, pamte se i posle restarta.

## Podrazumevano ime <a id="default-name"></a>

- Ime izvora, ili naslov koji aplikacija postavi mpv-ovim `force-media-title`.
- `suffix`, podrazumevano ` Remuxed`, se dodaje samo pored izvora, pa ga nikad ne prepiše.
- Razmaci postaju `space_replacement`, podrazumevano `_`, prazno ih uklanja.
- Prepisivanje datoteke, i samog izvora, baca staru u smeće kad se render završi.

## Prikaz <a id="display"></a>

Putanje se prikazuju skraćeno da meni ostane uzak, koristi se uvek cela putanja.

| `file_path_display` | Prikazuje                                                                        |
|---------------------|----------------------------------------------------------------------------------|
| `absolute`          | `/home/me/Videos/clips/test.mkv`                                                 |
| `full`              | `~/Videos/clips/test.mkv`                                                        |
| `short`             | `~/Vid/cli/test.mkv`, folderi skraćeni na `file_path_dir_length`. Podrazumevano. |
| `last`              | `test.mkv`                                                                       |

Ispod foldera izvora je `./`, ispod home-a `~/`, šta je kraće.

## Linkovi <a id="urls"></a>

| Izvor                                                | Renderuje                                                |
|------------------------------------------------------|----------------------------------------------------------|
| Linkovi medija, npr. `https://example.com/clip.mp4`  | Kao datoteku, sa imenom po mpv-ovom naslovu.             |
| Stranice koje mpv pušta preko yt-dlp-a, npr. YouTube | Prvo preuzme rez u najboljem kvalitetu, pa kao datoteku. |
| `appending://`, još se preuzima                      | Iz datoteke, ili preimenovane kad `.part` nestane.       |

- Zaglavlja, user agent i referrer koje mpv šalje idu i ffmpeg-u.
- Zaglavlja se nikad ne čuvaju, pa se [oporavljeni](recovery.md) render kome trebaju preskače.
- yt-dlp je onaj koji mpv koristi, sa njegovim `ytdl-raw-options`, ili onaj na PATH-u.<br>
  Ako nedostaje, renderovanje stranice nudi da ga instalira i nastavlja, bez restarta.
- Preuzimanja se vide u [redu renderovanja](render-queue.md), `d` otkazuje jedno, i brišu se kad se njihovi renderi završe.
- Linkovi se nikad ne bacaju u smeće.
