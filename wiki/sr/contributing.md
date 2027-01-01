# Допринос

Ако желите да допринесете, слободно отворите PR.<br>
Једино што тражим је да пратите [конвенцију именовања комита](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI је дозвољен док год код потпуно прегледате, разумете и, најважније, тестирате.

## Тестови <a id="tests"></a>

```sh
luajit tests/run.lua                      # sve
luajit tests/run.lua tracks               # datoteke koje se poklapaju sa tracks
UPDATE=1 luajit tests/run.lua             # ponovo piše snimke ekrana testova
FFMPEG=1 luajit tests/run.lua ffmpeg_live # renderuje napravljene klipove vašim ffmpeg-om
```

Раде над лажним `mp` у привременом фолдеру, mpv није потребан.<br>
mpv користи LuaJIT, Lua 5.1 или 5.2, код мора да ради на свима.<br>
[Даемон](devices.md) има [свој репо](https://github.com/nnra6864/tachytome-cli).

## Преводи <a id="translations"></a>

Види [Режим превођења](translations.md#translation-mode), извезите и пошаљите, или отворите PR са `lang/` датотеком.<br>
Описи опција живе у `wiki/<kod>/options.md`, Уређивач конфигурације чита колону Опис, `<br>` почиње линију, а блок кода означен опцијом, нпр. ```` ```resolution ````, иде испод њене прве линије.<br>
Остатак wikija је у `wiki/<kod>/`, наслови задржавају енглеска сидра, нпр. `## Lista Trake <a id="tracks-list"></a>`, да би линкови и `?` радили.<br>
Српски се пише латиницом, `lang/sr-Latn.lua` и `wiki/sr-Latn/`, па `tools/transliterate.sh` пише ћирилични `sr`, тест пада док га не покренете.

## Дев режим <a id="dev-mode"></a>

`Ctrl+h` на било ком екрану, или Дев режим у [Подешавањима](settings.md), приказује све што је скривено, док га не притиснете опет или затворите mpv:

- Енкодере које ниједан уређај нема.
- Редове менија скривене са [`hide`](menus.md).

За нешто ново што се крије проверите `enabled` из [`src/dev.lua`](../../src/dev.lua).

## Издања <a id="releases"></a>

- Подигните верзију у [`src/version.lua`](../../src/version.lua).
- Кварите старе конфигурације или датотеке? Додајте handler у [`src/migrations`](../../src/migrations), назван по верзији, нпр. `3_0_0.lua`, и наведите га у [`src/migrate.lua`](../../src/migrate.lua).

| Handler   | Ради                                    |
|-----------|-----------------------------------------|
| `detect`  | За инсталације без датотеке верзије.    |
| `prepare` | Тиха премештања при покретању.          |
| `plan`    | Наводи шта се мења, да корисник одлучи. |
| `apply`   | Пренеси.                                |
| `skip`    | Прескочи, крени испочетка.              |

`apply` и `skip` пишу кроз [`transaction.lua`](../../src/migrations/transaction.lua), он чува `.bak` датотеке и поништава пренос који није завршен, `false` из њих га такође поништава.

Чувајте уграђене датотеке претходне верзије у `src/migrations/<verzija>/` кад handler треба да разликује ваше измене од подразумеваних.