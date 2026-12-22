# Idi na

`g` u meniju, upišite vreme, Enter.<br>
Postavi početak i Postavi kraj, `s-i` i `s-o`, primaju isti unos.

| Taster  | Radi                        |
|---------|-----------------------------|
| `i`     | Ide na početak, bez Entera. |
| `o`     | Ide na kraj, bez Entera.    |
| `Enter` | Ide na upisano vreme.       |

Početak i kraj su navedeni ispod unosa.<br>
Prima samo ono što vreme može da sadrži, lepljenje zadržava samo te znakove.<br>
Oznaka upisana između dva frejma može da pomeri video do pola frejma u odnosu na kopiran zvuk, oznake postavljene tokom gledanja su na frejmu.

## Primeri <a id="examples"></a>

| Unos    | Ide na                  |
|---------|-------------------------|
| `30`    | 30 sekundi              |
| `1:13`  | 1 minut 13 sekundi      |
| `1:2.5` | 1 minut 2.5 sekunde     |
| `3m`    | 3 minuta                |
| `50ms`  | 50 milisekundi          |
| `5%`    | 5% videa                |
| `+30`   | 30 sekundi napred       |
| `-60f`  | 60 frejmova nazad       |
| `[`     | Početak                 |
| `[+2s`  | 2 sekunde posle početka |
| `]-1m`  | 1 minut pre kraja       |

## Format <a id="format"></a>

`[prefiks][HH:MM:SS.MS ili broj][sufiks]`

| Prefiks | U odnosu na                                               |
|---------|-----------------------------------------------------------|
|         | Početak videa.                                            |
| `+`     | Sada, napred.                                             |
| `-`     | Sada, nazad.                                              |
| `[`     | Početak, `+` ili `-` posle njega ide posle ili pre njega. |
| `]`     | Kraj, isto.                                               |

| Sufiks | Jedinica    |
|--------|-------------|
| `ms`   | milisekunda |
| `s`    | sekunda     |
| `m`    | minut       |
| `h`    | sat         |
| `d`    | dan         |
| `f`    | frejm       |
| `%`    | procenat    |
