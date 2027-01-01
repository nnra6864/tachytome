# Red renderovanja

`r-q` u meniju.<br>
Svaki render koji pokrenete čeka ovde, i preuzimanja [stranica](path.md#urls), trenutni pokazuju napredak i preostalo vreme, i gore desno.
Sa tachytome daemonom red je zajednički za svaki mpv, svaki prikazuje napredak, i nastavlja da renderuje i kad se mpv zatvori.<br>
Završeni se čuvaju, broje u [statistici](stats.md) i izvor im ide u smeće i kad nijedan mpv nije otvoren. Izvor koji je pušten u nekom mpv-u čeka dok ga ne napustite.

| Taster                           | Radi                                                                                                                                |
|----------------------------------|-------------------------------------------------------------------------------------------------------------------------------------|
| `P`                              | Pauzira ili nastavlja, sa daemonom i rendere iz drugog mpv-a.<br>Na Windowsu bez njega samo red.                                    |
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

## Isti fajl <a id="same-file"></a>

Render čeka one pre sebe u redu koji koriste isti fajl, i na drugim [uređajima](devices.md):

| On                                 | Npr.                                                                                                |
|------------------------------------|-----------------------------------------------------------------------------------------------------|
| Prepisuje fajl koji oni još čitaju | Isečete `a.mkv` pa `b` iz `clip.mkv`, `b` sačuvan preko `clip.mkv`. `b` kreće kad je `a.mkv` gotov. |
| Piše isti fajl                     | Ostaje poslednji dodat.                                                                             |

- Čeka i dok [menjate](#editing) ili pauzirate onaj pre njega, renderi posle njega idu dalje.
- Neuspeli se ne čekaju.
- Renderi koji samo čitaju isti fajl ne čekaju.
- Dok render u redu treba da prepiše fajl, iz njega ne mogu da se dodaju novi, njihove oznake bi bile za stari.

## Neuspeli renderi <a id="failed-renders"></a>

- Ostaju u redu označeni kao Neuspelo, ffmpeg-ova greška se vidi ispod liste.
- Izvor im ide u smeće tek kad se ponove i završe.
- Odbacivanje jednog zadržava izvor, čak i ako je drugi render istog izvora hteo da ga baci.
- Onaj koji nije mogao da se premesti u svoj folder sa daemonom zadržava fajl, `r` ili nova putanja ga samo premešta.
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
