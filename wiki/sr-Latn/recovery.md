# Oporavak

mpv se srušio, ili ste ga zatvorili usred rendera? Ništa nije izgubljeno.

Redovi renderovanja se čuvaju kao datoteke vezane za mpv-ov PID.<br>
Pri pokretanju Tachytome traži redove mpv-a koji više ne radi i pita:

| Izbor        | Radi                           |
|--------------|--------------------------------|
| **Oporavi**  | Ponovo ih stavlja u red.       |
| **Odbaci**   | Baca ih, prvo još jednom pita. |
| **Ignoriši** | Ostavlja ih za sledeći put.    |

- Oporavljeni renderi čekaju pauzirani, `P` u [redu renderovanja](render-queue.md) ih pokreće. Kad [daemon](devices.md) radi, idu u njegov red i renderuju se.
- Neuspeli renderi se ne oporavljaju, njihovi zapisi ostaju.
- Za rendere čiji izvor nije tu, npr. na disku koji nije montiran, pita ponovo sledeći put.
- Renderi linkova kojima su trebala mpv-ova zaglavlja se preskaču, zaglavlja se nikad ne čuvaju.
- Izvori koji još čekaju da odu u smeće se takođe nude kad ih nijedan render više ne koristi, **U smeće**, **Zadrži** ili **Ignoriši**.
- Nesačuvane izmene u Uređivaču efekata, Uređivaču menija i izmeni preseta se čuvaju na isti način, Oporavi ponovo otvara uređivač sa njima.
- Pokvarene datoteke redova i nesačuvanih izmena ostaju kao `.bad`.

## Folder stanja <a id="state-dir"></a>

| Sistem  | Folder                                                             |
|---------|--------------------------------------------------------------------|
| Linux   | `$XDG_STATE_HOME/tachytome`, bez njega `~/.local/state/tachytome`. |
| Mac     | `~/Library/Application Support/tachytome`                          |
| Windows | `%LOCALAPPDATA%/tachytome`                                         |

| Datoteka                                                                      | Sadrži                                                                         |
|-------------------------------------------------------------------------------|--------------------------------------------------------------------------------|
| `history.json`                                                                | Istoriju putanja.                                                              |
| `resolution_history.json`, `tracks_history.json`, `tracks_names_history.json` | Lance i imena koje ste upisali.                                                |
| `device_list.json`                                                            | Listu [uređaja](devices.md).                                                   |
| `firewall`                                                                    | Pravilo za fajervol koje je Tachytome dodao, ili da ne pita.                   |
| `config_warnings`                                                             | Greške u konfiguraciji za koje više ne pita.                                   |
| `stats.json`                                                                  | [Statistike](stats.md).                                                        |
| `stats.v1.json`                                                               | Kopiju statistika od pre 3.0.0.                                                |
| `version`                                                                     | Verziju koja je poslednja radila, za [prenos](upgrading.md#migrations).        |
| `migration.json`                                                              | Izmene prenosa koji nije završen, da se ponište.                               |
| `daemon/`                                                                     | Red i uparivanja [daemona](devices.md) i `daemon.log`.                         |
| `downloads/`                                                                  | Isečke preuzete sa [stranica](path.md#urls), dok se njihovi renderi ne završe. |
| `welcomed`, `help_used`, `update_seen`                                        | Šta vam je Tachytome već pokazao.                                              |
| `logs/`                                                                       | Zapise poslednjih 20 neuspelih rendera.                                        |
| Datoteke redova                                                               | Redove renderovanja, po mpv-u.                                                 |
| Datoteke izmena                                                               | Nesačuvane izmene iz uređivača, po mpv-u.                                      |
| Datoteke za smeće                                                             | Izvore koji čekaju smeće, po mpv-u.                                            |
| Datoteke procesa                                                              | U kom programu mpv radi, ako nije sam mpv.                                     |
