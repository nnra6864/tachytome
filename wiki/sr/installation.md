# Инсталација

## Инсталер <a id="installer"></a>

Linux, Mac:
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

Windows (PowerShell):
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

Проналази ваш mpv конфигурациони фолдер и отвара екран са већ изабраним подешавањима, `j`/`k` померају, Enter мења ред, `i` инсталира, `u` деинсталира, `q` излази.<br>
Без терминала инсталира подразумевано, без пакета система.

| Ред                      | Шта ради                                                                                                                                                                                                                                                                                                                                             |
|--------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Version                  | `master`, `latest` (подразумевано) или издање, чува се као [`version`](upgrading.md#update).                                                                                                                                                                                                                                                         |
| mpv дир                  | Где иде, подразумевано оно нађено под Где, Path при дну узима оно што укуцате, нпр. portable mpv.                                                                                                                                                                                                                                                    |
| Method                   | `clone`, `submodule` репоа у ком је mpv конфигурација, комитује само то, или `archive` без гита. Поновна инсталација подмодула га мења на месту, комити који нису на серверу је заустављају.                                                                                                                                                         |
| Server                   | `github.com`, хост, `host/korisnik` или URL репоа.<br>Постојећи подмодул креће од оног који користи, други му мења URL.                                                                                                                                                                                                                              |
| Relative                 | Само подмодули, кад је родитељски репо на истом серверу, користи релативни URL.                                                                                                                                                                                                                                                                      |
| Даемон                   | Даемон који треба [Уређајима](devices.md), `tachytome-cli` са истог сервера, проверен преко `SHA256SUMS`.<br>`user` је `~/.local/bin`, `%LOCALAPPDATA%/Programs/tachytome` на Windowsu, подразумевано, без судо.<br>`system` је `/usr/local/bin`, `%ProgramFiles%/tachytome`, тражи судо или админа.<br>`off` га брише, рендерује само овај рачунар. |
| Аутостарт                | Подразумевано искључен, покреће даемон при пријави, треба само на рачунару који рендерује за друге.<br>Systemd user сервис или desktop аутостарт, LaunchAgent на Мацу, пречица у Стартуп-у на Windowsu.                                                                                                                                              |
| Updates                  | Укључено подразумевано, проверава ажурирања кад се мени први пут отвори, чува се као [`update_check`](upgrading.md#update).                                                                                                                                                                                                                          |
| Language                 | `auto` или језик, чува се као `language`.                                                                                                                                                                                                                                                                                                            |
| Menu                     | `default` или [`simple` мени](menu.md), чува се као `selected_menu`.                                                                                                                                                                                                                                                                                 |
| Presets                  | [`tachytome` пакет](packs.md), ефекти и пресети који долазе уз Tachytome.                                                                                                                                                                                                                                                                            |
| Packs                    | Enter додаје пакет преко линка репоа, `d` их брише.                                                                                                                                                                                                                                                                                                  |
| winget                   | Windows, инсталира winget кад га нема, поправља га кад не ради.                                                                                                                                                                                                                                                                                      |
| mpv, FFmpeg, yt-dlp, git | Инсталира шта фали преко вашег менаџера пакета, `brew` или `winget`.<br>mpv је `shinchiro.mpv` на Windowsu, са пречицом у Start менију, `stolendata-mpv` на Мацу.<br>Без git-a преузима архиву издања.                                                                                                                                               |
| Trash, Clipboard         | Linux, trash-cli и wl-clipboard или xclip, шта год одговара вашој сесији.                                                                                                                                                                                                                                                                            |
| Где                      | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, Flatpak-ov фолдер кад је то ваш једини mpv.<br>Windows: `portable_config` поред `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`.                                                                                                                                                                       |
| Поновна инсталација      | Замењује је тек кад преузимање успе, ако не успе остаје каква је била.<br>Прави резервну копију поред фолдера скрипти кад има локалних измена.                                                                                                                                                                                                       |
| Деинсталација            | Брише Tachytome, даемон и [правило за фајервол](devices.md#firewall) које је додао, пита да ли да задржи вашу конфигурацију и стате фолдер.<br>Локалне измене прво наведе и направи им резервну копију.                                                                                                                                              |

## Зависности <a id="dependencies"></a>

Потребне само за [ручну](#manual) инсталацију, [инсталер](#installer) нуди све.<br>
Недостајући FFmpeg се нуди при покретању, yt-dlp при првом рендеровању странице, на Linuxu преко `pkexec` или као команда за копирање.

| Зависност                                                                                                     | Потребна за                                                    |
|---------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------|
| [mpv](https://mpv.io/) 0.33+                                                                                  | Све, 0.40+ за лепљење у уносе.                                 |
| [FFmpeg](https://ffmpeg.org/)                                                                                 | Све.                                                           |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp)                                                                    | Опционо, обраду [страница](path.md#urls) као што је YouTube.   |
| [gio](https://www.gtk.org/docs/architecture/glib) или [trash-cli](https://github.com/andreafrancia/trash-cli) | Смеће на Linuxu, gio је већ инсталиран на већини дистрибуција. |
| [wl-clipboard](https://github.com/bugaevc/wl-clipboard) или [xclip](https://github.com/astrand/xclip)         | [Снимке екрана](screenshot.md) на Linuxu, Wayland или X11.     |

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

## Ручно <a id="manual"></a>

Набавите [зависности](#dependencies), па га клонирајте у mpv фолдер скрипти.

Linux, Mac:
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

Windows (PowerShell):
```powershell
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

### Подмодул <a id="submodule"></a>

Држите дотфајлове у git-u? Додајте га као подмодул.<br>
Инсталер то ради кад изаберете `submodule` за Method, или ручно:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` тера git да користи исти server као за ваше дотфајлове.<br>
> `https://github.com/name/dotfiles` иде два пута горе до `https://github.com/`, па додаје `nnra6864/tachytome`.