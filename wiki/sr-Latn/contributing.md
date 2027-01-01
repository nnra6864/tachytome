# Doprinos

Ako želite da doprinesete, slobodno otvorite PR.<br>
Jedino što tražim je da pratite [konvenciju imenovanja komita](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI je dozvoljen dok god kod potpuno pregledate, razumete i, najvažnije, testirate.

## Testovi <a id="tests"></a>

```sh
luajit tests/run.lua                      # sve
luajit tests/run.lua tracks               # datoteke koje se poklapaju sa tracks
UPDATE=1 luajit tests/run.lua             # ponovo piše snimke ekrana testova
FFMPEG=1 luajit tests/run.lua ffmpeg_live # renderuje napravljene klipove vašim ffmpeg-om
```

Rade nad lažnim `mp` u privremenom folderu, mpv nije potreban.<br>
mpv koristi LuaJIT, Lua 5.1 ili 5.2, kod mora da radi na svima.<br>
[Daemon](devices.md) ima [svoj repo](https://github.com/nnra6864/tachytome-cli).

## Prevodi <a id="translations"></a>

Vidi [Režim prevođenja](translations.md#translation-mode), izvezite i pošaljite, ili otvorite PR sa `lang/` datotekom.<br>
Opisi opcija žive u `wiki/<kod>/options.md`, Uređivač konfiguracije čita kolonu Opis, `<br>` počinje liniju, a blok koda označen opcijom, npr. ```` ```resolution ````, ide ispod njene prve linije.<br>
Ostatak wikija je u `wiki/<kod>/`, naslovi zadržavaju engleska sidra, npr. `## Lista Trake <a id="tracks-list"></a>`, da bi linkovi i `?` radili.<br>
Srpski se piše latinicom, `lang/sr-Latn.lua` i `wiki/sr-Latn/`, pa `tools/transliterate.sh` piše ćirilični `sr`, test pada dok ga ne pokrenete.

## Dev režim <a id="dev-mode"></a>

`Ctrl+h` na bilo kom ekranu, ili Dev režim u [Podešavanjima](settings.md), prikazuje sve što je skriveno, dok ga ne pritisnete opet ili zatvorite mpv:

- Enkodere koje nijedan uređaj nema.
- Redove menija skrivene sa [`hide`](menus.md).

Za nešto novo što se krije proverite `enabled` iz [`src/dev.lua`](../../src/dev.lua).

## Izdanja <a id="releases"></a>

- Podignite verziju u [`src/version.lua`](../../src/version.lua).
- Kvarite stare konfiguracije ili datoteke? Dodajte handler u [`src/migrations`](../../src/migrations), nazvan po verziji, npr. `3_0_0.lua`, i navedite ga u [`src/migrate.lua`](../../src/migrate.lua).

| Handler   | Radi                                     |
|-----------|------------------------------------------|
| `detect`  | Za instalacije bez datoteke verzije.     |
| `prepare` | Tiha premeštanja pri pokretanju.         |
| `plan`    | Navodi šta se menja, da korisnik odluči. |
| `apply`   | Prenesi.                                 |
| `skip`    | Preskoči, kreni ispočetka.               |

`apply` i `skip` pišu kroz [`transaction.lua`](../../src/migrations/transaction.lua), on čuva `.bak` datoteke i poništava prenos koji nije završen, `false` iz njih ga takođe poništava.

Čuvajte ugrađene datoteke prethodne verzije u `src/migrations/<verzija>/` kad handler treba da razlikuje vaše izmene od podrazumevanih.
