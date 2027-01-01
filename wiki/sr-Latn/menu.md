# Meni

`t` ga otvara.<br>
`s-i` znači `s` pa `i`, Esc izlazi iz napola otkucanog tastera ili podmenija.

Uz Tachytome dolaze dva menija:
- `default`, sve, sa Video i Audio kao podmenijima, retko korišćene stavke su skrivene.
- `simple`, samo ono što treba za sečenje, skriveni tasteri i dalje rade.

Menjate ga sa `selected_menu=simple`, u [Podešavanjima](settings.md) ili [instalerom](installation.md).<br>
Hoćete svoj? Vidi [Meniji](menus.md).

## Glavni <a id="main"></a>

| Taster  | Stavka                | Radi                                                                                  |
|---------|-----------------------|---------------------------------------------------------------------------------------|
| `g`     | Idi na                | Skače na vreme, vidi [Idi na](go-to.md).                                              |
| `i`     | Označi početak        | Označava početak.                                                                     |
| `o`     | Označi kraj           | Označava kraj.                                                                        |
| `s-i`   | Postavi početak       | Upisuje početak, isti unos kao Idi na.                                                |
| `s-o`   | Postavi kraj          | Upisuje kraj.                                                                         |
| `x`     | Iseci deo             | Iseca ono između oznaka, vidi [Iseci deo](cut-out.md).                                |
| `X`     | Isečeni delovi        | Lista isečenih delova, za vraćanje.                                                   |
| `v`     | Video                 | Podmeni [Video](#video).                                                              |
| `a`     | Audio                 | Podmeni [Audio](#audio).                                                              |
| `T`     | Trake                 | Trake koje ostaju u izlazu, vidi [Trake](tracks.md).                                  |
| `e`     | Efekti                | Efekti na izlazu, vidi [Efekti](effects.md).                                          |
| `P`     | Preseti               | Slaže opcije preseta preko vaših, vidi [Preseti](presets.md).                         |
| `p`     | Putanja               | Putanja izlaza, vidi [Putanja](path.md).                                              |
| `_`     | Zamena razmaka        | Znak u koji se pretvaraju razmaci u imenima. Skriveno.                                |
| `t`     | Izvor u smeće         | Baca izvor u smeće kad se njegov poslednji render završi i pređete na drugu datoteku. |
| `Enter` | Renderuj              | Renderuje, ili ga stavlja u red iza trenutnog.                                        |
| `r-q`   | Red renderovanja      | Vidi [Red renderovanja](render-queue.md).                                             |
| `r-p`   | Pauziraj renderovanje | Pauzira render i red, na Windowsu samo red ako nema [daemona](devices.md).            |
| `y`     | Snimak ekrana         | Kopira frejm, meni ostaje otvoren, vidi [Snimak ekrana](screenshot.md).               |
| `d`     | Odmah u smeće         | Baca izvor u smeće i ide dalje, ili kad se njegovi renderi završe.                    |
| `J`     | Spoji                 | Spaja klipove, bez dela koji se preklapa, vidi [Spoji](join.md).                      |
| `s-s`   | Podešavanja           | Konfiguracije, meniji, paketi i ažuriranja, vidi [Podešavanja](settings.md).          |
| `S`     | Statistike            | Uključuje prikaz statistika, vidi [Statistike](stats.md). Skriveno.                   |
| `?`     | Pomoć                 | Pa taster, prikazuje njegovu dokumentaciju, vidi [Pomoć](interface.md#help).          |
| `Esc`   | Zatvori               | Zatvara meni.                                                                         |

## Video <a id="video"></a>

| Taster | Stavka           | Radi                                                                        |
|--------|------------------|-----------------------------------------------------------------------------|
| `e`    | Enkoder          | Video enkoder, izbor postavlja njegov preporučeni Kvalitet i Preset.        |
| `q`    | Kvalitet         | Kvalitet enkodera, savet pokazuje opseg i preporučenu vrednost.             |
| `f`    | FPS              | FPS rendera, prazno koristi izvorni, ostaje i za sledeću datoteku.          |
| `k`    | Ključni frejmovi | Razmak ključnih frejmova, npr. `120` frejmova ili `2s`, prazno prati izvor. |
| `p`    | Preset           | Preset enkodera, od najvećeg do najmanjeg truda, preporučeni je označen.    |
| `r`    | Rezolucija       | Vidi [Rezolucija](resolution.md).                                           |
| `l`    | Rez bez gubitaka | Seče bez ponovnog enkodiranja.                                              |
| `a`    | Precizan rez     | Seče tačno na frejmu.                                                       |

Sve je objašnjeno u [Video i audio](video-audio.md).

## Audio <a id="audio"></a>

| Taster | Stavka        | Radi                                                               |
|--------|---------------|--------------------------------------------------------------------|
| `e`    | Audio enkoder | Audio enkoder, `copy` zadržava izvorni zvuk.                       |
| `b`    | Audio protok  | npr. `128k`, prikazuje izvorni ili `Najbolji`, prazno ga resetuje. |
| `c`    | Spoji audio   | Miksuje zadržane trake u prvu traku, `mix "Combined" at 1`.        |
| `o`    | Samo spojeni  | Zadržava samo miks, `keep @mixes`, uključuje i Spoji audio.        |

## Globalni tasteri <a id="global-keys"></a>

Rade bez otvaranja menija, podrazumevano je vezan samo `t`.

| Vezivanje    | Radi                                 |
|--------------|--------------------------------------|
| `menu`       | Otvara meni.                         |
| `goto`       | Otvara Idi na.                       |
| `trash`      | Baca trenutnu datoteku u smeće.      |
| `screenshot` | Kopira frejm, radi na svakom ekranu. |

Vežite ih u `mpv/input.conf`:
```
t script-binding tachytome/menu
g script-binding tachytome/goto
d script-binding tachytome/trash
s script-binding tachytome/screenshot
```

- `s` ovde menja mpv-ov snimak ekrana.
- Idi na i smeće sakrivaju meni dok su otvoreni i vraćaju ga posle.
- Ne rade ništa dok je otvorena druga lista, unos ili dijalog.
- Meni i liste nikad ne završe na snimku ekrana.
