# Instalacija

## Instaler <a id="installer"></a>

Linux, Mac:
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

Windows (PowerShell):
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

Pronalazi vaš mpv konfiguracioni folder i otvara ekran sa već izabranim podešavanjima, `j`/`k` pomeraju, Enter menja red, `i` instalira, `u` deinstalira, `q` izlazi.<br>
Bez terminala instalira podrazumevano, bez paketa sistema.

| Red                      | Šta radi                                                                                                                                                                                                                                                                                                                                             |
|--------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Version                  | `master`, `latest` (podrazumevano) ili izdanje, čuva se kao [`version`](upgrading.md#update).                                                                                                                                                                                                                                                        |
| mpv dir                  | Gde ide, podrazumevano ono nađeno pod Gde, Path pri dnu uzima ono što ukucate, npr. portable mpv.                                                                                                                                                                                                                                                    |
| Method                   | `clone`, `submodule` repoa u kom je mpv konfiguracija, komituje samo to, ili `archive` bez gita. Ponovna instalacija podmodula ga menja na mestu, komiti koji nisu na serveru je zaustavljaju.                                                                                                                                                       |
| Server                   | `github.com`, host, `host/korisnik` ili URL repoa.<br>Postojeći podmodul kreće od onog koji koristi, drugi mu menja URL.                                                                                                                                                                                                                             |
| Relative                 | Samo podmoduli, kad je roditeljski repo na istom serveru, koristi relativni URL.                                                                                                                                                                                                                                                                     |
| Daemon                   | Daemon koji treba [Uređajima](devices.md), `tachytome-cli` sa istog servera, proveren preko `SHA256SUMS`.<br>`user` je `~/.local/bin`, `%LOCALAPPDATA%/Programs/tachytome` na Windowsu, podrazumevano, bez sudo.<br>`system` je `/usr/local/bin`, `%ProgramFiles%/tachytome`, traži sudo ili admina.<br>`off` ga briše, renderuje samo ovaj računar. |
| Autostart                | Podrazumevano isključen, pokreće daemon pri prijavi, treba samo na računaru koji renderuje za druge.<br>Systemd user servis ili desktop autostart, LaunchAgent na Macu, prečica u Startup-u na Windowsu.                                                                                                                                             |
| Updates                  | Uključeno podrazumevano, proverava ažuriranja kad se meni prvi put otvori, čuva se kao [`update_check`](upgrading.md#update).                                                                                                                                                                                                                        |
| Language                 | `auto` ili jezik, čuva se kao `language`.                                                                                                                                                                                                                                                                                                            |
| Menu                     | `default` ili [`simple` meni](menu.md), čuva se kao `selected_menu`.                                                                                                                                                                                                                                                                                 |
| Presets                  | [`tachytome` paket](packs.md), efekti i preseti koji dolaze uz Tachytome.                                                                                                                                                                                                                                                                            |
| Packs                    | Enter dodaje paket preko linka repoa, `d` ih briše.                                                                                                                                                                                                                                                                                                  |
| winget                   | Windows, instalira winget kad ga nema, popravlja ga kad ne radi.                                                                                                                                                                                                                                                                                     |
| mpv, FFmpeg, yt-dlp, git | Instalira šta fali preko vašeg menadžera paketa, `brew` ili `winget`.<br>mpv je `shinchiro.mpv` na Windowsu, sa prečicom u Start meniju, `stolendata-mpv` na Macu.<br>Bez git-a preuzima arhivu izdanja.                                                                                                                                             |
| Trash, Clipboard         | Linux, trash-cli i wl-clipboard ili xclip, šta god odgovara vašoj sesiji.                                                                                                                                                                                                                                                                            |
| Gde                      | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, Flatpak-ov folder kad je to vaš jedini mpv.<br>Windows: `portable_config` pored `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`.                                                                                                                                                                       |
| Ponovna instalacija      | Zamenjuje je tek kad preuzimanje uspe, ako ne uspe ostaje kakva je bila.<br>Pravi rezervnu kopiju pored foldera skripti kad ima lokalnih izmena.                                                                                                                                                                                                     |
| Deinstalacija            | Briše Tachytome, daemon i [pravilo za fajervol](devices.md#firewall) koje je dodao, pita da li da zadrži vašu konfiguraciju i state folder.<br>Lokalne izmene prvo navede i napravi im rezervnu kopiju.                                                                                                                                              |

## Zavisnosti <a id="dependencies"></a>

Potrebne samo za [ručnu](#manual) instalaciju, [instaler](#installer) nudi sve.<br>
Nedostajući FFmpeg se nudi pri pokretanju, yt-dlp pri prvom renderovanju stranice, na Linuxu preko `pkexec` ili kao komanda za kopiranje.

| Zavisnost                                                                                                     | Potrebna za                                                    |
|---------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------|
| [mpv](https://mpv.io/) 0.33+                                                                                  | Sve, 0.40+ za lepljenje u unose.                               |
| [FFmpeg](https://ffmpeg.org/)                                                                                 | Sve.                                                           |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp)                                                                    | Opciono, obradu [stranica](path.md#urls) kao što je YouTube.   |
| [gio](https://www.gtk.org/docs/architecture/glib) ili [trash-cli](https://github.com/andreafrancia/trash-cli) | Smeće na Linuxu, gio je već instaliran na većini distribucija. |
| [wl-clipboard](https://github.com/bugaevc/wl-clipboard) ili [xclip](https://github.com/astrand/xclip)         | [Snimke ekrana](screenshot.md) na Linuxu, Wayland ili X11.     |

Arch:
```sh
sudo pacman -S ffmpeg yt-dlp
```

Mac:
```sh
brew install ffmpeg yt-dlp
```

Windows:
```powershell
winget install -e --id Gyan.FFmpeg
winget install -e --id yt-dlp.yt-dlp
```

## Ručno <a id="manual"></a>

Nabavite [zavisnosti](#dependencies), pa ga klonirajte u mpv folder skripti.

Linux, Mac:
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

Windows (PowerShell):
```powershell
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

### Podmodul <a id="submodule"></a>

Držite dotfajlove u git-u? Dodajte ga kao podmodul.<br>
Instaler to radi kad izaberete `submodule` za Method, ili ručno:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` tera git da koristi isti server kao za vaše dotfajlove.<br>
> `https://github.com/name/dotfiles` ide dva puta gore do `https://github.com/`, pa dodaje `nnra6864/tachytome`.
