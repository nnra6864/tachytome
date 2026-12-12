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

Pronalazi vaš mpv konfiguracioni folder, instalira najnovije izdanje i pita za ostalo:

| Korak               | Šta radi                                                                                                                                                                       |
|---------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Gde                 | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, Flatpak-ov folder kad je to vaš jedini mpv.<br>Windows: `portable_config` pored `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`. |
| Tachytome           | Klonira izdanje označeno kao Latest pomoću git-a, nudi da instalira git, bez njega preuzima arhivu izdanja.                                                                    |
| Paketi              | Nudi [`tachytome` paket](packs.md), efekte i presete koji dolaze uz Tachytome.<br>Zatim traži linkove repoa drugih paketa, prazno ide dalje.                                   |
| Meni                | Nudi [`simple` meni](menu.md) kad vaš `user.conf` ne bira neki.                                                                                                                |
| Zavisnosti          | Nudi FFmpeg, yt-dlp, a na Linuxu gio ili trash-cli i wl-clipboard ili xclip, šta god odgovara vašoj sesiji, preko vašeg menadžera paketa, `brew` ili `winget`.                 |
| Ponovna instalacija | Prvo pita, premešta staru instalaciju pored foldera skripti, vašu konfiguraciju dira samo da izabere meni.                                                                     |

## Zavisnosti <a id="dependencies"></a>

Potrebne samo za [ručnu](#manual) instalaciju, [instaler](#installer) nudi sve osim mpv-a.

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

Držite dotfajlove u git-u? Dodajte ga kao podmodul:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` tera git da koristi isti server kao za vaše dotfajlove.<br>
> `https://github.com/name/dotfiles` ide dva puta gore do `https://github.com/`, pa dodaje `nnra6864/tachytome`.
