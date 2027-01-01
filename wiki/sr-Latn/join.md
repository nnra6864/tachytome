# Spoji

Pravi jedan video od klipova koji se preklapaju, npr. snimaka sačuvanih ubrzo jedan za drugim, bez dela koji se ponavlja.<br>
`J` u meniju otvara listu, sa datotekama iz plejliste po vremenu kad su sačuvane i izabranom trenutnom.

| Taster                           | Radi                                             |
|----------------------------------|--------------------------------------------------|
| `a`                              | Nalazi i bira klipove koji se preklapaju s ovim. |
| `Tab`/`0`-`9`                    | Bira klip ili ga izostavlja.                     |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera ga.                                       |
| `Enter`                          | Spaja izabrane klipove i otvara rezultat.        |
| `/`                              | Pretražuje.                                      |
| `Esc`                            | Prekida ono što je u toku, ili zatvara.          |

Posle ga secite kao svaki drugi video.

- Ništa se ne enkodira, spajanje traje par sekundi i zauzima koliko i klipovi bez delova koji se ponavljaju.
- Izabrani klipovi kažu kako se nastavljaju na onaj iznad, npr. `1:38 preklapanja` ili `0:14 razmaka`.
- Klipovi koji se ne preklapaju idu jedan za drugim.
- Klip koji je ceo u drugom se izostavlja.
- Svaki klip je poglavlje, pa mpv tasteri za poglavlja skaču na mesta gde se spajaju.
- Renderi se zovu kao prvi klip i idu gde bi i njegovi.
- `J` na spojenom videu otvara listu sa njegovim klipovima, da ga promenite.

## Posle spajanja <a id="after-joining"></a>

- Sledeće vodi na datoteku posle njegovih klipova, `join_next=clip` umesto toga na njegov sledeći klip.
- Spojeni video je privremen, briše se kad ga napustite i kad ga nijedan render više ne koristi, `J` ga pravi ponovo.
- Izvor u smeće premešta sve njegove klipove, kad se završi poslednji render koji ih koristi i kad ga napustite.
- `d` u meniju ih premešta odmah.
- Klip koji se u međuvremenu promenio ostaje.

## Šta može da se spoji <a id="what-can-be-joined"></a>

- Klipovi moraju imati isti kontejner, format i veličinu videa, i iste zvučne trake.
- Preklapanja se nalaze kad klipovi imaju iste podatke, npr. snimci iz istog programa, ne i ponovo enkodirani.
- Klipovi koji se preklapaju traže FFmpeg 5.0 ili noviji.
- Samo lokalne datoteke, ne i linkovi.
