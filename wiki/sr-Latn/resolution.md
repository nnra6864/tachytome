# Rezolucija

Skalira, iseca i dopunjuje izlaz.<br>
`v-r` u meniju otvara listu Rezolucija, lanac sa kojim počinjete je opcija `resolution`.

- Primenjuje se dok je Rezolucija uključena, `resolution_enabled`, što ostaje i za sledeće datoteke.
- Isključena je uz Rez bez gubitaka, uključivanje jednog isključuje drugo.
- Radi pre [efekata](effects.md).

## Lista Rezolucija <a id="resolution-list"></a>

| Taster                           | Radi                                                                  |
|----------------------------------|-----------------------------------------------------------------------|
| `Tab`                            | Uključuje ili isključuje Rezoluciju.                                  |
| `Enter`                          | Upisuje lanac, otvara Presete ili menja sloj.                         |
| `a`                              | Dodaje slojeve posle izabranog, ili na kraj.                          |
| `p`                              | Otvara [Presete](#presets).                                           |
| `s`                              | [Čuva](preset-manager.md#saving) lanac kao preset.                    |
| `m`                              | Bira režim sloja, Podrazumevano prati `resolution_mode`.              |
| `S`                              | Bira skaliranje sloja, Podrazumevano prati `scaler_down`/`scaler_up`. |
| `d`                              | Briše sloj.                                                           |
| `x`                              | Raspakuje preset u njegove slojeve.                                   |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera sloj.                                                          |

- Naslov pokazuje veličinu izvora i izlaza.
- Prelazak preko sloja ga pregleda, npr. `Posle 0.5x: 1920x1080 -> 960x540`.<br>
  `layer_preview=no` umesto toga prikazuje odakle i dokle svakog sloja pored njega.
- Režimi i skaliranja postavljeni na sloju su istaknuti, `-` znači da se ne primenjuju.
- Red Lanac je ceo lanac u jednoj liniji.
- Unosi pokazuju veličinu dok kucate, primaju više slojeva odjednom, npr. `5:4 crop 0.5x`, i pamte istoriju.
- Postavljanje lanca ili preseta uključuje Rezoluciju.

## Lanac <a id="chain"></a>

Slojevi se primenjuju redom, svaka veličina počinje nov, režim ili skaliranje posle nje važi za nju.

| Sloj          | Radi                                                      |
|---------------|-----------------------------------------------------------|
| `0.5x`, `50%` | Množi, zadržava odnos.                                    |
| `1920x1080`   | Okvir, režim odlučuje kako frejm ulazi.                   |
| `1280w`       | Širina, zadržava odnos.                                   |
| `720h`        | Visina, zadržava odnos.                                   |
| `720p`        | Kraća strana, zadržava odnos, pa radi i vertikalno.       |
| `4:3`         | Odnos, režim odlučuje okvir.                              |
| `auto`        | Iseca crne trake, vidi [Automatsko isecanje](#auto-crop). |
| `halfres`     | [Preset](#presets), njegovi slojevi rade na tom mestu.    |

| Režim     | Radi                                                           |
|-----------|----------------------------------------------------------------|
| `fit`     | Staje unutra, ostatak dopunjuje sa `pad_color`. Podrazumevano. |
| `cover`   | Prekriva ga, višak iseca iz sredine.                           |
| `stretch` | Tačna veličina, zanemaruje odnos.                              |
| `crop`    | Iseca sredinu bez skaliranja, ne može biti veći od frejma.     |

- Režimi su bitni samo za okvire i odnose, slojevi bez njega koriste `resolution_mode`.
- Odnos je najveći okvir unutar frejma za `cover` i `crop`, najmanji oko njega za `fit`, a za `stretch` zadržava visinu.
- Skaliranja: `lanczos`, `spline`, `bicubic`, `area`, `bilinear`, `neighbor`, `fast_bilinear`, `bicublin`, `gauss`, `sinc`.<br>
  Slojevi bez njega koriste `scaler_down` pri smanjivanju i `scaler_up` pri povećavanju, oba `lanczos`.
- Veličine se zaokružuju na parne brojeve, `av1` i `nv_h264` zadržavaju neparne.

## Primeri <a id="examples"></a>

| Lanac             | Izvor 1920x1080 postaje                                                    |
|-------------------|----------------------------------------------------------------------------|
| `0.5x`            | 960x540                                                                    |
| `720p`            | 1280x720                                                                   |
| `1080x1920 cover` | Vertikalno 1080x1920, strane odsečene.                                     |
| `1080x1920`       | Vertikalno 1080x1920, ceo frejm sa trakama.                                |
| `4:3 stretch`     | 1440x1080, stisnuto.                                                       |
| `200% neighbor`   | 3840x2160, oštre ivice piksela.                                            |
| `5:4 crop 0.5x`   | Bočne trake odsečene sa razvučene 5:4 igre, prepolovljeno, 675x540 sa av1. |
| `auto 720p`       | Bez crnih traka, pa 720p.                                                  |

> [!TIP]
> Snimili ste igru 1280x1024 razvučenu na 2560x1440?<br>
> `1280x1024 stretch` vraća izvorni frejm, `1024p` ga ostavlja kako je izgledao na ekranu.<br>
> `auto` ne pomaže, traka nema, igra prekriva ceo frejm.

## Automatsko isecanje <a id="auto-crop"></a>

`auto` nalazi crne trake ffmpeg-ovim `cropdetect` i odseca ih, npr. 4:3 igra sa bočnim trakama ili film sa trakama gore i dole.

- Uzima 8 tačaka kroz rez i zadržava okvir koji odgovara svima, tamna scena ne može da useče u sliku.
- Zanemaruje potpuno crne trenutke, kao fejdove, i trake ispod 0.5% frejma.
- Traži čim je Rezolucija uključena, sloj pokazuje `traženje...`, pa veličinu ili `bez traka`.
- Rezultati se pamte po datoteci i rezu, pomeranje oznake traži ponovo, kao i isključivanje i uključivanje Rezolucije.
- Renderi čekaju traženje koje je u toku.
- Stavite ga prvog, meri izvor, režimi i skaliranja ne važe za njega.

## Preseti <a id="presets"></a>

Imenovani lanci u `.res` datotekama, jedan po liniji:
```
fhd      = 1080p
vertical = 1080x1920 cover
cs       = 1280x1024 stretch
disabled 4k = 2160p
```

- Koristite ih bilo gde u lancu, npr. `cs 0.5x`, mogu da koriste druge presete.
- Režim ili skaliranje posle preseta važi za sve njegove slojeve, npr. `vertical fit`.
- Imena ne mogu da sadrže razmake, `=` ili `/`, niti da budu veličina, režim ili skaliranje.
- `p` u listi ih prikazuje sa veličinom koju svaki daje, Enter dodaje jedan posle izabranog sloja.
- Datoteke, `disabled`, `datoteka/ime` i opisi rade kao kod svakog drugog preseta, vidi [Upravljanje presetima](preset-manager.md#preset-files).

[`tachytome` paket](packs.md) dolazi sa `autocrop`, `midres` i `halfres`, plus isključenim `hd` do `8k`, `vertical` i `cs` za uključivanje.
