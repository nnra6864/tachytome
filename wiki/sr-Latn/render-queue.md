# Red renderovanja

`r-q` u meniju.<br>
Svaki render koji pokrenete čeka ovde, i preuzimanja [stranica](path.md#urls), trenutni pokazuju napredak i preostalo vreme, i gore desno.
Sa tachytome daemonom red je zajednički za svaki mpv i nastavlja da renderuje i kad se mpv zatvori.

| Taster                           | Radi                                                                                                                                |
|----------------------------------|-------------------------------------------------------------------------------------------------------------------------------------|
| `P`                              | Pauzira ili nastavlja, na Windowsu samo red.                                                                                        |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera render u redu, trenutni ostaje prvi.                                                                                         |
| `Enter`, `e`                     | [Menja](#editing) ga.                                                                                                               |
| `p`                              | Menja mu putanju, drugi kontejner [prvo pita](containers.md) ako nešto gubi.                                                        |
| `d`                              | Briše ga, prvo pita ako to otkazuje render ili preuzimanje ili baca izvor u smeće.<br>Odbacuje neuspeli, zadržavajući njegov izvor. |
| `r`                              | Ponavlja neuspeli sa istim podešavanjima.                                                                                           |
| `l`                              | Prikazuje [zapis](#log) neuspelog.                                                                                                  |
| `/`                              | Pretražuje.                                                                                                                         |

## Izmena <a id="editing"></a>

`e` otvara meni sa podešavanjima rendera, njegov izvor na početku, Sačuvaj izmene ga vraća.<br>
Esc se vraća na vašu datoteku i podešavanja.

Sa drugim [uređajima](devices.md) postoji red Uređaj, `D`, on vezuje render za jedan od njih, `local` je ovaj računar.

- Trenutni render nastavlja, osim ako promenite nešto osim putanje, Izvora u smeće ili statistika, onda kreće iznova.
- Render koji se završi ili dođe na red dok ga menjate čeka vas.

## Neuspeli renderi <a id="failed-renders"></a>

- Ostaju u redu označeni kao Neuspelo, ffmpeg-ova greška se vidi ispod liste.
- Izvor im ide u smeće tek kad se ponove i završe.
- Odbacivanje jednog zadržava izvor, čak i ako je drugi render istog izvora hteo da ga baci.
- Zapisi se čuvaju u `logs` u [folderu stanja](recovery.md#state-dir), poslednjih 20.

### Zapis <a id="log"></a>

`l` prikazuje ffmpeg komandu i celu njenu grešku.

| Taster               | Radi                                            |
|----------------------|-------------------------------------------------|
| `Up`/`Down`, `j`/`k` | Skroluje liniju.                                |
| `PgUp`/`PgDn`        | Skroluje stranu, `Home`/`End` skaču na krajeve. |
| `c`                  | Kopira ceo zapis, npr. za issue.                |
| `Esc`                | Nazad u red.                                    |

## Zatvorili ste mpv usred rendera? <a id="closed-mpv-mid-render"></a>

Bez brige, vidi [Oporavak](recovery.md).
