# Statistike

Koliko vam je sečenje uštedelo prostora i vremena.<br>
`S` u meniju, ili `s` u [Podešavanjima](settings.md), uključuje prikaz statistika za sve vreme.
Statistike datoteke se prikazuju i posle svakog rendera.

| Statistika         | Je                              |
|--------------------|---------------------------------|
| Ulazna veličina    | Veličina izvora.                |
| Izlazna veličina   | Veličina rendera.               |
| Ušteđena veličina  | Razlika.                        |
| Ulazno vreme       | Dužina izvora.                  |
| Izlazno vreme      | Dužina rendera.                 |
| Ušteđeno vreme     | Razlika.                        |
| Vreme renderovanja | Vreme provedeno u renderovanju. |

## Šta se računa <a id="what-counts"></a>

| `stats_scope` | Računa                                                                                 |
|---------------|----------------------------------------------------------------------------------------|
| `trashed`     | Izvore koje je Tachytome bacio u smeće, svaki jednom sa svim renderima. Podrazumevano. |
| `all`         | Svaki render, izvor isečen 3 puta se računa 3 puta, i linkovi.                         |

Vreme renderovanja uvek računa svaki render.<br>
Ideja iza `trashed`: izvor koji ste isekli i bacili u smeće je prostor koji ste stvarno vratili.

## Opcije <a id="options"></a>

| Opcija                 | Radi                                                  |
|------------------------|-------------------------------------------------------|
| `show_stats_screen`    | Prikazuje ih posle rendera, `stats_osd_time` sekundi. |
| `show_stats_terminal`  | Ispisuje ih u terminal posle rendera.                 |
| `show_stats_with_menu` | Prikazuje ih uz meni, `S` ih sakriva za sesiju.       |

Čuvaju se u `stats.json` u [folderu stanja](recovery.md#state-dir), lokalne datoteke i linkovi u zasebnim zbirovima.
