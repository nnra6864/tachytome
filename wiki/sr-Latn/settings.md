# Podešavanja

`s-s` u meniju.<br>
Prikazuje vaše [konfiguracije](config.md#configs) redosledom učitavanja, pa Jezik, Menije, Pakete, Uređaje, Verziju, Ažuriranje, Statistike, Režim prevođenja i Dev režim, svako se otvara Enterom ili svojim tasterom.

| Taster                           | Radi                                                                                   |
|----------------------------------|----------------------------------------------------------------------------------------|
| `Tab`                            | Uključuje ili isključuje konfiguraciju.                                                |
| `Enter`                          | Otvara je u [Uređivaču konfiguracije](#config-editor).                                 |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera je.                                                                             |
| `n`                              | Nova konfiguracija, uključena, odmah posle izabrane.                                   |
| `r`                              | Preimenuje je.                                                                         |
| `d`                              | Briše je, prvo pita.                                                                   |
| `e`                              | [Izvozi](#sharing) je kao kod.                                                         |
| `i`                              | [Uvozi](#sharing) kod.                                                                 |
| `R`                              | Resetuje na podrazumevano, prvo pita.                                                  |
| `l`                              | [Jezik](translations.md), čuva se u `user.conf`.                                       |
| `v`                              | [Verzija](upgrading.md#update), druga pita da ažurira odmah.                           |
| `u`                              | [Ažurira](upgrading.md#update) Tachytome.                                              |
| `m`                              | [Upravljanje menijima](menus.md#menu-manager).                                         |
| `p`                              | [Upravljanje paketima](packs.md#pack-manager).                                         |
| `D`                              | [Uređaji](devices.md) koji renderuju za vas.                                           |
| `s`                              | Prikazuje ili sakriva [Statistike](stats.md).                                          |
| `t`                              | Uključuje ili isključuje [Režim prevođenja](translations.md#translation-mode).         |
| `Ctrl+h`                         | Uključuje ili isključuje [Dev režim](contributing.md#dev-mode), radi na svakom ekranu. |
| `Esc`                            | Čuva redosled i ponovo učitava ako se promenio.                                        |

- Prvih 10 opcija izabrane konfiguracije se vidi ispod.
- Nova, preimenovanje i brisanje odmah menjaju datoteke, redosled se čuva pri zatvaranju.
- `user` se pomera kao svaka druga, ali se uvek učitava, pa ne može da se isključi, preimenuje ili obriše.
- Resetovanje prazni `user.conf`, ili briše sve konfiguracije i prazni `user.conf`, navodeći šta odlazi.
- Režim prevođenja uključuje [Režim prevođenja](translations.md#translation-mode) za sesiju.
- Dev režim prikazuje [sve što je skriveno](contributing.md#dev-mode) za sesiju.

## Deljenje <a id="sharing"></a>

`e` kopira konfiguraciju kao kod, nalepite ga kome god.<br>
Nosi svaku opciju koju postavlja, vaše presete koje koristi, i pakete koje koristi preko linka repoa.

`i` lepi jedan, navodeći šta postavlja, dodaje i prvo preuzima.
- Njegovi preseti idu u datoteke nazvane po konfiguraciji, paketi koji nedostaju se instaliraju.
- Zauzeto ime nudi prepisivanje, preimenovanje ili otkazivanje, rezervisano kao `user` traži drugo.

## Uređivač konfiguracije <a id="config-editor"></a>

Sve opcije jedne konfiguracije, grupisane kao Video i Boje, sa opisom opcije pod kursorom ispod.

| Taster  | Radi                                                                         |
|---------|------------------------------------------------------------------------------|
| `Enter` | Uključuje, bira ili upisuje vrednost.                                        |
| `r`     | Resetuje opciju, ponovo nasleđuje.                                           |
| `R`     | Resetuje sve opcije, prvo pita.                                              |
| `l`     | Učitaj trenutno, postavlja svaku opciju koju je sesija promenila, prvo pita. |
| `s`     | Čuva, prvo pita.                                                             |
| `/`     | Pretražuje.                                                                  |
| `Esc`   | Nazad, prvo pita kad nešto nije sačuvano.                                    |

- Opcije koje datoteka postavlja su svetle, označene sa `*` dok se ne sačuvaju, ostale blede, pokazujući šta nasleđuju.
- Opcija koju kasnija konfiguracija menja kaže na šta je promenjena.
- Boje se prikazuju uokvirene tom bojom.
- Kvalitet i Preset pokazuju opseg i preporučene vrednosti trenutnog enkodera.
- Imena, opisi i fiksne vrednosti su na vašem jeziku, datoteka čuva engleske, opis počinje ključem, npr. `font_size`.

### Izmena <a id="editing"></a>

- Izmene se odmah primenjuju, isključena konfiguracija se pregleda kao da je uključena.
- Da/ne se prebacuje, opcije koje u meniju imaju birač ga otvaraju, npr. enkoder ili trake, ostale se upisuju.
- Birač koji menja i druge opcije, kao enkoder koji postavlja preset, postavlja i njih.
- Fiksne vrednosti otvaraju listu, `e` tamo upisuje vrednost gde rade i druge, npr. `bezier(...)` ublažavanje.
- Brojevi se proveravaju prema opsegu, savet ga pokazuje.

### Čuvanje <a id="saving"></a>

- Upisuju se samo opcije koje ste promenili, ostale linije i komentari datoteke ostaju, nove idu na kraj.
- Opcija vraćena na ono što nasleđuje gubi svoju liniju.
- Čuvanje isključene konfiguracije pita da je uključi, Ne je čuva i vraća sesiju.
- Zatvaranje bez čuvanja pita Sačuvaj, Odbaci ili Otkaži, Odbaci vraća sesiju.
- Svaka potvrda navodi izmene, npr. `Kvalitet 35 -> 40`.

### Pretraga <a id="search"></a>

Najbolji pogoci prvi:
1. Opcije po imenu ili ključu, npr. `/kvalitet`, `/screenshot_format`.
2. Sve opcije grupe, npr. `/video`.
3. Opcije po vrednosti, npr. `/jxl` nalazi Format snimaka ekrana postavljen na `jxl`.

Pogoci zadržavaju naslov svoje grupe, Enter na jednom pogotku ga menja.
