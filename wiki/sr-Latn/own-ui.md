# Sopstveni interfejs

[tachytome daemon](devices.md) sam ume sve što renderu treba, pa Tachytome može da radi u bilo kom plejeru ili iz skripte.<br>
Vaš interfejs šalje fajl, oznake i opcije, a daemon radi ostalo, sa istim konfiguracijama, presetima i efektima kao u mpv-u.

mpv-u ništa od ovoga ne treba, Tachytome u njemu ima sve što mu treba.

## Iz terminala <a id="from-a-terminal"></a>

```sh
tachytome render clip.mkv --from 1:05 --to 1:20.5 --output "my cut.mkv"
tachytome render clip.mkv --preset sharing quality=30
```

| Argument              | Šta radi                                                              |
|-----------------------|-----------------------------------------------------------------------|
| `--from`, `--to`      | Oznake, u sekundama ili `1:02:03.5`. Bez njih je to početak ili kraj. |
| `--output`            | Ime ili [putanja](path.md) rendera.                                   |
| `--preset`            | Uključuje [preset](presets.md), može više puta.                       |
| `<opcija>=<vrednost>` | Bilo koja [opcija](options.md).                                       |
| `--overwrite`         | Zamenjuje fajl koji već postoji.                                      |
| `--accept-losses`     | Renderuje i ako [kontejner](containers.md) mora nešto da izbaci.      |

- Dodaje render u red i izlazi. `tachytome` prikazuje dokle je stigao.
- Rade i linkovi, za strane kao što je YouTube treba yt-dlp.

## Iz programa <a id="from-a-program"></a>

Upišite JSON fajl u `daemon/in/` u [folderu stanja](recovery.md), prvo pod drugim imenom, pa ga preimenujte u `<bilo šta>.json`:

```json
{
    "type":     "make",
    "version":  1,
    "client":   4242,
    "id":       "0f8c1f3e-41aa-4c0e-9d0b-0123456789ab",
    "file":     "/videos/clip.mkv",
    "mark_in":  65,
    "mark_out": 80.5,
    "options":  { "quality": 30 }
}
```

Odgovor je u `daemon/answers/<id>.json`, sa izlaznim fajlom ili razlogom zašto ne može, na vašem jeziku.

| `type`     | Šta radi                                                             |
|------------|----------------------------------------------------------------------|
| `make`     | Dodaje render u red, uz `check` samo kaže kakav bi bio.              |
| `describe` | Vraća opcije sa imenima, opisima, vrednostima i opsezima, i presete. |
| `join`     | [Spaja](join.md) fajlove u jedan, da ga pustite i označite.          |
| `cancel`   | Otkazuje render, i onaj koji se još pravi.                           |

- `daemon/queue.json` ima red, `daemon/jobs/<id>.json` dokle je render stigao.
- Daemon se pokreće sa `tachytome --exit-when-idle`, ako već radi ne dešava se ništa.
- Sva polja, odgovori i zahtevi su u [DESIGN.md](https://github.com/nnra6864/tachytome-cli/blob/master/doc/DESIGN.md).
