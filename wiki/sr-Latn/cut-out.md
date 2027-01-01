# Iseci deo

Izostavlja delove iz rendera, koliko god hoćete.<br>
Označite deo sa `i` i `o`, pa pritisnite `x` u meniju. Oznake se vraćaju na ceo video, zato prvo isecite, pa onda označite šta se renderuje.

`X` otvara listu, sa kursorom na isečenom delu najbližem mestu na kom ste, pa ga `X`, `Enter` vraća.

| Taster                | Radi                                                       |
|-----------------------|------------------------------------------------------------|
| `Enter`/`Tab`/`0`-`9` | Uključuje ili isključuje, isključen deo je opet u renderu. |
| `d`                   | Briše ga.                                                  |
| `Esc`                 | Vraća nazad.                                               |

- Pri puštanju se preskaču, premotajte u neki da vidite šta je u njemu.
- Svaki je poglavlje, pa mpv tasteri za poglavlja skaču na njih.
- Delovi koji se dodiruju ili preklapaju postaju jedan.
- Sve trake se seku na istim mestima, poglavlja i titlovi se pomeraju s njima.
- Vremena efekata se računaju bez isečenih delova.
- Resetuju se s oznakama kad se učita druga datoteka, renderi u redu zadržavaju svoje.
- Treba FFmpeg 5.0 ili noviji.

## Rez bez gubitaka <a id="lossless-cut"></a>

- Ono posle isečenog dela može da počne samo na ključnom frejmu, zato se deo završava na onom pre, lista pokazuje gde. Pri puštanju se i dalje preskače ceo.
- Ako nema ključnog frejma na kom bi se završio, prekratak je i ostaje u renderu. Opet radi kad isključite Rez bez gubitaka.
