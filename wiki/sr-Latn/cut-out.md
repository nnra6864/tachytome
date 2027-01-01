# Iseci deo

Izostavlja delove iz rendera, koliko god hoćete.<br>
Pritisnite `x` u meniju tamo gde deo počinje i opet `x` gde se završava, sledeći `x` počinje novi. Oznake početka i kraja ostaju kakve jesu.

`X` otvara listu, najnoviji su prvi, pa `X`, `d` briše poslednji. Onaj koji ste počeli a niste završili je na vrhu.

| Taster                | Radi                                                       |
|-----------------------|------------------------------------------------------------|
| `Enter`/`Tab`/`0`-`9` | Uključuje ili isključuje, isključen deo je opet u renderu. |
| `d`                   | Briše ga.                                                  |
| `Esc`                 | Vraća nazad.                                               |

- Pri puštanju se preskaču, premotajte u neki da vidite šta je u njemu.
- Svaki je poglavlje, pa mpv tasteri za poglavlja skaču na njih.
- Render ne počinje dok neki nema kraj, završite ga ili obrišite.
- Delovi koji se dodiruju ili preklapaju renderuju se kao jedan.
- Sve trake se seku na istim mestima, poglavlja i titlovi se pomeraju s njima.
- Vremena efekata se računaju bez isečenih delova.
- Resetuju se s oznakama kad se učita druga datoteka, renderi u redu zadržavaju svoje.
- Treba FFmpeg 5.0 ili noviji, i na [uređaju](devices.md) koji renderuje.

## Rez bez gubitaka <a id="lossless-cut"></a>

- Ono posle isečenog dela može da počne samo na ključnom frejmu, zato se deo završava na onom pre, lista pokazuje gde. Pri puštanju se i dalje preskače ceo.
- Ako nema ključnog frejma na kom bi se završio, prekratak je i ostaje u renderu. Opet radi kad isključite Rez bez gubitaka.
