# Interfejs

Tasteri koji rade isto na svakom ekranu.<br>
Svaki ekran svoje navodi na dnu, pod Tasteri.<br>
`Backspace` radi kao `Esc` svuda osim u unosu.

## Liste <a id="lists"></a>

| Taster           | Radi                                     |
|------------------|------------------------------------------|
| `Up`/`k`         | Gore, sa vrha ide na dno.                |
| `Down`/`j`       | Dole, sa dna ide na vrh.                 |
| `0`-`9`          | Bira stavku po broju, `0` je deseta.     |
| `Enter`          | Radi sa redom, uključuje ga ili menja.   |
| `Tab`            | Uključuje red, gde se redovi uključuju.  |
| `Shift+Up`/`K`   | Pomera red gore, gde se redovi pomeraju. |
| `Shift+Down`/`J` | Pomera red dole.                         |
| `s`              | Čuva, gde ima šta da se sačuva.          |
| `/`              | [Pretraga](#search).                     |
| `Esc`            | Nazad.                                   |

- Brojeve dobija samo prvih 10 stavki, ostale su par pritisaka Up/Down daleko.
- Retko potrebni redovi stoje poslednji, pa su par pritisaka Up od vrha.
- Liste Efekti, Rezolucija i Trake zadržavaju izmene kad ih zatvorite.
- Učitavanje druge datoteke dok je lista otvorena je iscrtava za tu datoteku.

### Pretraga <a id="search"></a>

`/` filtrira listu dok kucate, bez obzira na velika i mala slova.

| Taster      | Radi                                                                                                                                                             |
|-------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Enter`     | Jedan pogodak, ili jedno tačno ime, ga bira, npr. `/av1` bira `av1`, ne `nv_av1`.<br>Više pogodaka ih zadržava, numerisane od 1.<br>Bez pogodaka briše pretragu. |
| `Up`/`Down` | Prestaje kucanje, kreće se kroz pogotke.                                                                                                                         |
| `Esc`       | Briše pretragu.                                                                                                                                                  |

- Biranje pogotka radi isto što i Enter na njemu.
- Redovi ne mogu da se pomeraju tokom pretrage.
- Preseti i efekti se traže kao `datoteka/ime`, pa `/mine/` prikazuje sve iz `mine.eff`.

## Unosi <a id="inputs"></a>

| Taster                                   | Radi                                              |
|------------------------------------------|---------------------------------------------------|
| `Left`/`Right`                           | Pomera za jedan znak.                             |
| `Ctrl+Left`/`Ctrl+Right`                 | Pomera za jednu reč.                              |
| `Home`/`End`, `Ctrl+a`/`Ctrl+e`          | Skače na početak ili kraj.                        |
| `Backspace`/`Delete`                     | Briše znak pre ili posle.                         |
| `Ctrl+Backspace`, `Ctrl+w`               | Briše reč pre.                                    |
| `Ctrl+Delete`                            | Briše reč posle.                                  |
| `Ctrl+u`                                 | Briše ceo unos.                                   |
| `Ctrl+v`, `Ctrl+Shift+v`, `Shift+Insert` | Lepi, treba mpv 0.40+.                            |
| `Up`/`Ctrl+k`, `Down`/`Ctrl+j`           | Ide kroz istoriju, gde je ima, npr. Putanja.      |
| `Shift+Enter`                            | Novi red, samo u opisima.                         |
| `Enter`                                  | Potvrđuje, prazno vraća podrazumevano gde ga ima. |
| `Esc`                                    | Otkazuje.                                         |

- Radi sve što vaša tastatura kuca, i dijakritici, ćirilica i numerička tastatura.
- Ispod unosa stoji trenutna vrednost i savet šta prima.
- Reči se završavaju na razmaku, zagradama i `-_/\.,:;`, pa `Ctrl+w` na `~/Videos/my_clip` ostavlja `~/Videos/my_`.
- Kursor je `cursor_style`, `bar`, `underline` ili `block`, vidi [Kursor unosa](options.md#input-cursor).

## Dijalozi <a id="dialogs"></a>

| Taster       | Radi                                      |
|--------------|-------------------------------------------|
| `1`-`9`      | Bira taj izbor, svaki pokazuje svoj broj. |
| `Enter`, `y` | Bira prvi izbor.                          |
| `Esc`, `n`   | Otkazuje, ništa se ne menja.              |

Dijalog koji menja stvari koje ne vidite ih navodi ispod izbora, `Up`/`Down` skroluju dugačku listu.<br>
Sve destruktivno prvo pita, nema poništavanja.

## Pomoć <a id="help"></a>

| Taster | Radi                                                    |
|--------|---------------------------------------------------------|
| `?`    | U meniju čeka taster i prikazuje njegovu dokumentaciju. |
| `?`    | Bilo gde drugde prikazuje dokumentaciju tog ekrana.     |
| `Esc`  | Otkazuje, pre nego što izaberete taster.                |

- Taster podmenija prikazuje taj podmeni, `?` u njemu prikazuje njegove stavke, tasteri kao `r-q` čekaju ostatak.
- Otvara wiki sajt u pretraživaču, na izdanju ili `master`-u koji imate instaliran, forkovi otvaraju svoj forge na vašem komitu, GitHub, GitLab, Forgejo/Gitea ili cgit.<br>
  Ako stranice nema, otvara sledeći link, na kraju `master` na sajtu.<br>
  `help_viewer=mpv` ga umesto toga prikazuje pravo u mpv-u, bez interneta, `Up`/`Down` skroluju, `c` kopira.
- Prvi `?` pita gde i čuva izbor kao `help_viewer`.
- Meni i ekrani sa dokumentacijom prikazuju `? pomoć` kao poslednji savet, dok ga prvi put ne iskoristite, vidi `help_hint`.
- Unosi ne primaju `?`, možda kucate baš njega.

## Držani tasteri <a id="held-keys"></a>

Dok je Tachytome otvoren, držani tasteri se ponavljaju `key_repeat_rate` puta u sekundi posle `key_repeat_delay` ms.<br>
mpv-ovo ponavljanje se vraća kad se zatvori.

## Saveti <a id="hints"></a>

Snalazite se? `tips=no` sakriva savete i opise, `key_hints=no` sakriva Tastere.
