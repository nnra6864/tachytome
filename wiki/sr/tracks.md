# Trake

Bira, miksuje, preimenuje i preraspoređuje trake izlaza.<br>
`T` u meniju otvara listu Trake, lanac sa kojim svaka datoteka počinje je opcija `tracks`, prazno zadržava sve trake.

Računaju se samo trake same datoteke, spoljni zvuk učitan u mpv se ne renderuje.

## Lista Trake <a id="tracks-list"></a>

| Taster                           | Radi                                                                                   |
|----------------------------------|----------------------------------------------------------------------------------------|
| `Tab`/`0`-`9`                    | Zadržava ili izbacuje traku.                                                           |
| `Enter`                          | Otvara [birač](#pickers) sloja, upisuje lanac ili otvara Presete.                      |
| `a`                              | Dodaje sloj, `mix`, `keep`, `drop`, `move` ili Upiši..., njegov birač se odmah otvara. |
| `e`                              | Upisuje sloj, menjajući ga.                                                            |
| `r`                              | Preimenuje traku ili miks, prazno vraća njeno ime.                                     |
| `o`                              | Pomera traku na poziciju, ili postavlja poziciju miksa.                                |
| `p`                              | Otvara [Presete](#presets).                                                            |
| `s`                              | [Čuva](preset-manager.md#saving) lanac kao preset.                                     |
| `d`                              | Briše sloj.                                                                            |
| `x`                              | Raspakuje preset u njegove slojeve.                                                    |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera sloj ili traku.                                                                 |
| `v`                              | Prikazuje video trake, `a` vraća na audio.                                             |

Ima dva dela:
- **Trake**, ono što ostaje pre repa Spoji audio, uključivanje jedne upisuje `drop` na kraju, pa Spoji audio miksuje one koje su uključene.
- **Slojevi**, vaš lanac, `!` označava onaj koji ne uspeva.

- Naslov broji trake na ulazu i izlazu, npr. `3 ulaz > 1 izlaz`.
- Trake pokazuju naslov, kodek, kanale i jezik, miksevi od čega su miksovani.
- Brojevi su pozicije, one koje lanac koristi, pa je posle `drop 2` treća traka datoteke 2.
- Prelazak preko sloja pokazuje trake posle njega i odakle je svaka, npr. `izvor 1` ili `mix Desktop+Mic`.<br>
  `layer_preview=no` zadržava Trake i umesto toga prikazuje rezultat svakog sloja pored njega.
- `o` i `Shift+Up/Down` na traci upisuju `move` sloj pre repa, prebrojavajući slojeve posle njega da zadrže iste trake.
- `r` na traci upisuje `rename` sloj pre repa, na miksu preimenuje miks i sve što koristi njegovo ime.
- Imena i lanci koje ste upisali se pamte u istoriji, `Up`/`Down` u unosu.
- `tracks_type=video` otvara na videu.

### Birači <a id="pickers"></a>

Enter na sloju otvara njegov birač, sa trakama koje postoje u tom sloju, `Tab`/`0`-`9` uključuje jednu.

| Sloj   | Uključeno znači | Upisuje                                                                                                            |
|--------|-----------------|--------------------------------------------------------------------------------------------------------------------|
| `keep` | Zadržana        | Uključene, npr. `keep 1,3`, `keep all` kad su sve.                                                                 |
| `drop` | Zadržana        | Isključene, npr. `drop 2`, pa radi i na datotekama sa više traka.                                                  |
| `mix`  | Miksovana       | Uključene, `m` prebacuje na Sve osim, upisujući isključene, npr. `mix -2`. `r` preimenuje, `o` postavlja poziciju. |

- Svi miksevi i Svi izvori biraju celu grupu, `@mixes` ili `@sources`.
- `a` upisuje trake za izbor, npr. `1,2,5`, `Voice`, `@mixes` ili `-2`, čak i one koje datoteka nema, prikazane kao `nije u fajlu`.
- `Enter` zadržava izbor, `Esc` ga otkazuje, i sloj takođe kad ga je `a` upravo dodao.
- Sloj `move` otvara birač pomeranja, `o` pomera traku na poziciju, prazno je vraća, `Shift+Up/Down` je pomera za jedno mesto.

## Lanac <a id="chain"></a>

Svaki sloj radi sa onim što su prethodni ostavili.

| Sloj                         | Radi                                                                               |
|------------------------------|------------------------------------------------------------------------------------|
| `keep <lista>`               | Zadržava samo ove.                                                                 |
| `drop <lista>`               | Izbacuje ove.                                                                      |
| `mix [lista] ["ime"] [at N]` | Dodaje miks liste, ili svih zadržanih traka, na poziciju N, podrazumevano na kraj. |
| `rename <traka> "ime" ...`   | Postavlja naslove, npr. `rename 1 "Game" 3 "Mic"`.                                 |
| `move <traka> at N ...`      | Pomera trake na poziciju N.                                                        |
| `video <lista>`              | Zadržane video trake, `video none` renderuje samo zvuk.                            |
| `combined`                   | [Preset](#presets), njegovi slojevi rade na tom mestu.                             |

### Liste <a id="lists"></a>

| Lista                | Znači                                                   |
|----------------------|---------------------------------------------------------|
| `1,3`                | Trake 1 i 3.                                            |
| `Voice,4`            | Traka po imenu Voice i traka 4.                         |
| `all`, `none`        | Sve, ništa.                                             |
| `@mixes`             | Svi miksevi do sada.                                    |
| `@sources`           | Svaka traka datoteke koja je još tu.                    |
| `-2,-5`, `all -2,-5` | Sve osim 2 i 5, radi i na datotekama sa više traka.     |
| `-2,5`               | Isto kao `-2,-5`, `-` na početku isključuje celu listu. |

- Brojevi su pozicije u onome što je ostalo, od 1, pa je u `drop 1 keep 2` ta 2 treća traka datoteke.
- Imena se ne pomeraju kao brojevi, preimenovane trake se koriste po novom imenu, npr. `rename 1 "Game" mix Game,3`.
- Imenima trebaju navodnici kad imaju razmake ili liče na nešto drugo, npr. `drop "Mix"`, `keep "Mix 2",1`.
- `move` pročita sve svoje brojeve pre pomeranja, `move 3 at 1 1 at 4` pomera treću i prvu kakve su bile.

### Miksevi <a id="mixes"></a>

- Miksevi bez imena su `Mix`, `Mix 2`..., imena su jedinstvena, ne mogu da sadrže `"`, `,` ili `#` niti da počnu sa `@`.
- Miks jedne trake je ta traka preimenovana, kopirana kakva jeste.
- Miks ničega se preskače, kao i brojevi koje datoteka nema, pa lanac radi na svakoj datoteci.
- `all` kasnije uključuje ranije mikseve, `mix mix all` ponovo miksuje izvore sa prvim miksom, glasnije.
- Prvi miks je podrazumevana traka.
- Miksevi koriste Audio enkoder, ili kodek svoje prve trake uz `copy`.

### Spoji audio <a id="combine-audio"></a>

Spoji audio i Samo spojeni u podmeniju [Audio](menu.md#audio) dodaju ili uklanjaju `mix "Combined" at 1` i `keep @mixes` na kraju.

- Računa se svaki miks na kraju bez liste, kako god da se zove.
- Vide i unutar preseta na kraju, pa su Uključeni za `combined_only`, menjanje jednog ispisuje njegove slojeve.

## Primeri <a id="examples"></a>

| Lanac                         | Desktop, Discord i Mic postaju                    |
|-------------------------------|---------------------------------------------------|
| `mix keep @mixes`             | Jedna traka, sve 3 miksovane.                     |
| `rename 1 "Game" drop 2`      | Desktop sa naslovom Game, i Mic.                  |
| `mix -2 "Voice" at 1`         | Voice, Desktop i Mic miksovani, prvi, pa 3 trake. |
| `keep 1,3 mix`                | Desktop, Mic i njih 2 miksovani.                  |
| `mix 1,3 "Voice" mix Voice,2` | 3 trake, Voice, pa Voice i Discord miksovani.     |
| `drop 2 video none`           | Desktop i Mic, bez videa.                         |

## Preseti <a id="presets"></a>

Imenovani lanci u `.trk` datotekama, jedan po liniji:
```
combined      = mix "Combined" at 1
combined_only = mix "Combined" keep @mixes
voice_mix     = mix 2,3 "Voices" at 1
disabled audio_only = video none
```

- Koristite ih gde god sloj može da počne, npr. `drop 2 combined`, mogu da koriste druge presete.
- Preset može da sadrži i `video`, važi osim ako ga kasniji `video` ne zameni.
- Brojevi u presetu su pozicije u onome što je bilo pre njega, kao i svuda.
- Imena ne mogu da sadrže razmake, `=`, `/`, `"`, `,` ili `#`, da budu reč operacije, `all`, `none`, `at` ili broj, niti da počnu sa `-` ili `@`.
- Trakama koje se zovu kao preset trebaju navodnici, npr. `keep "combined"`, osim ako je preset isključen.
- U listi je preset jedan sloj, Enter ili `e` ga upisuje.
- Datoteke, `disabled`, `datoteka/ime` i opisi rade kao kod svakog drugog preseta, vidi [Upravljanje presetima](preset-manager.md#preset-files).

[`tachytome` paket](packs.md) dolazi sa `first_only`, `audio_only`, `combined` i `combined_only`, plus isključenim `voice_mix` za uključivanje.
