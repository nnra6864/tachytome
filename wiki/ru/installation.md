# Установка

## Установщик <a id="installer"></a>

Linux, Mac:
```sh
curl -fsSL https://raw.githubusercontent.com/nnra6864/tachytome/master/install.sh | sh
```

Windows (PowerShell):
```powershell
irm https://raw.githubusercontent.com/nnra6864/tachytome/master/install.ps1 | iex
```

Он находит вашу папку конфига mpv и открывает экран, где всё уже выбрано: `j`/`k` двигают, Enter меняет строку, `i` устанавливает, `u` удаляет, `q` выходит.<br>
Без терминала ставит значения по умолчанию и без системных пакетов.

| Строка                   | Что делает                                                                                                                                                                                    |
|--------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Version                  | `master`, `latest` (по умолчанию) или релиз, сохраняется как [`version`](upgrading.md#update).                                                                                                |
| mpv dir                  | Куда ставить, по умолчанию найденная в Куда, Path внизу берёт введённый путь, например портативный mpv.                                                                                       |
| Method                   | `clone`, `submodule` репозитория, где лежит конфиг mpv, с коммитом только его, или `archive` без git. Переустановка сабмодуля меняет его на месте.                                            |
| Server                   | Только для git, `github.com` или введённый хост или URL репозитория.                                                                                                                          |
| Relative                 | Только сабмодули, если родительский репозиторий на том же сервере, добавляет его относительным URL.                                                                                           |
| Updates                  | Включено по умолчанию, проверяет обновления при первом открытии меню, сохраняется как [`update_check`](upgrading.md#update).                                                                  |
| Language                 | `auto` или язык, сохраняется как `language`.                                                                                                                                                  |
| Menu                     | `default` или [меню `simple`](menu.md), сохраняется как `selected_menu`.                                                                                                                      |
| Presets                  | [Пак `tachytome`](packs.md): эффекты и пресеты, которые идут с Tachytome.                                                                                                                     |
| Packs                    | Enter добавляет пак по URL репозитория, `d` очищает.                                                                                                                                          |
| winget                   | Windows: ставит winget, если его нет, чинит, если он не запускается.                                                                                                                          |
| mpv, FFmpeg, yt-dlp, git | Ставит недостающее через ваш пакетный менеджер, `brew` или `winget`.<br>mpv на Windows — `shinchiro.mpv` с ярлыком в меню Пуск, на Mac — `stolendata-mpv`.<br>Без git скачивает архив релиза. |
| Trash, Clipboard         | Linux: trash-cli и wl-clipboard или xclip, что подходит к вашей сессии.                                                                                                                       |
| Куда                     | `$MPV_HOME`, `$XDG_CONFIG_HOME/mpv`, `~/.config/mpv`, папка Flatpak, если у вас только этот mpv.<br>Windows: `portable_config` рядом с `mpv.exe`, `$MPV_HOME`, `%APPDATA%/mpv`.               |
| Переустановка            | Заменяет её, только когда загрузка удалась, при ошибке она остаётся как была.<br>Если git видит локальные изменения, делает копию рядом с папкой скриптов.                                    |
| Удаление                 | Удаляет Tachytome, спрашивает, оставить ли конфиг и папку состояния.                                                                                                                          |

## Зависимости <a id="dependencies"></a>

Нужны только при [ручной](#manual) установке, [установщик](#installer) предлагает всё.<br>
Отсутствующий FFmpeg предлагается при запуске, yt-dlp при первом рендере страницы, на Linux через `pkexec` или командой для копирования.

| Зависимость                                                                                                   | Нужна для                                                         |
|---------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------|
| [mpv](https://mpv.io/) 0.33+                                                                                  | Всего, 0.40+ для вставки в поля ввода.                            |
| [FFmpeg](https://ffmpeg.org/)                                                                                 | Всего.                                                            |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp)                                                                    | Необязательно, обработка [страниц](path.md#urls) вроде YouTube.   |
| [gio](https://www.gtk.org/docs/architecture/glib) или [trash-cli](https://github.com/andreafrancia/trash-cli) | Корзины на Linux, gio предустановлен в большинстве дистрибутивов. |
| [wl-clipboard](https://github.com/bugaevc/wl-clipboard) или [xclip](https://github.com/astrand/xclip)         | [Скриншотов](screenshot.md) на Linux, Wayland или X11.            |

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

## Вручную <a id="manual"></a>

Установите [зависимости](#dependencies), затем клонируйте его в папку скриптов mpv.

Linux, Mac:
```sh
git clone https://github.com/nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

Windows (PowerShell):
```powershell
git clone https://github.com/nnra6864/tachytome "$env:APPDATA/mpv/scripts/tachytome"
```

### Сабмодуль <a id="submodule"></a>

Храните dotfiles в git? Добавьте его как сабмодуль.<br>
Установщик делает это, если выбрать `submodule` в Method, или вручную:
```sh
git submodule add ../../nnra6864/tachytome ~/.config/mpv/scripts/tachytome
```

> [!NOTE]
> `../../` заставляет git использовать тот же сервер, что и для ваших dotfiles.<br>
> `https://github.com/name/dotfiles` поднимается на два уровня до `https://github.com/`, затем добавляет `nnra6864/tachytome`.
