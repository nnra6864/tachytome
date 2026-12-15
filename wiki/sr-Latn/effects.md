# Efekti

Fejdovi, zamućenja i sve ostalo što ffmpeg ume, primenjeno na izlaz.<br>
`e` u meniju otvara listu Efekti, `effects_presets` bira one izabrane na početku, npr. `fade,blur_fade`.

- Primenjuju se dok su Efekti uključeni, `effects_enabled`, što ostaje i za sledeće datoteke.
- Isključeni su uz Rez bez gubitaka, uključivanje jednog isključuje drugo.
- Rade posle [Rezolucije](resolution.md).

## Lista Efekti <a id="effects-list"></a>

| Taster        | Radi                                                   |
|---------------|--------------------------------------------------------|
| `Tab`/`Enter` | Bira ili poništava izbor efekta, ili uključuje Efekte. |
| `e`           | Menja efekat za ovu sesiju.                            |
| `m`           | Otvara [Upravljanje presetima](preset-manager.md).     |
| `Esc`         | Zatvara, zadržavajući izmene.                          |

Svaka `.eff` datoteka je svoj odeljak:
```
tachytome/effects
  fade
  blur_fade
mine
  dissolve
```

`e` otvara [Uređivač efekata](preset-manager.md#effect-editor) na kopiji, datoteka ostaje kakva jeste.<br>
Esc vraća kopiju u listu, `s` je čuva kao nov efekat, poništavanje izbora je izbacuje.

## Pisanje efekata <a id="writing-effects"></a>

```
effect blur_fade
    label Blur Fade
    param in 0.5
    param_label in Fade In (s)
    param out 0.5
    param_label out Fade Out (s)
    param blur 200
    param curve ease_out_expo

    ramp {blur}@start {curve} 0@{in}   0@-{out} {curve} {blur}@end
    fade 0@start {curve} 1@{in}   1@-{out} {curve} 0@end
end
```

| Linija                                          | Radi                                                                |
|-------------------------------------------------|---------------------------------------------------------------------|
| `label <tekst>`                                 | Ime koje se prikazuje, bez njega ime efekta.                        |
| `param <ključ> <podrazumevano>`                 | Vrednost koju postavljate u listi, koristi se kao `{ključ}`.        |
| `param_label <ključ> <tekst>`                   | Ime koje se prikazuje za parametar.                                 |
| `fade <ključni frejmovi>`                       | Fejd videa i zvuka, `0` crno i tiho, `1` netaknuto.                 |
| `vfade`, `afade <ključni frejmovi>`             | Fejd samo videa ili samo zvuka.                                     |
| `ramp <ključni frejmovi> [ugao]`                | Usmereno zamućenje te jačine, ugao `0` je x, `90` je y.             |
| `blur <jačina> [ugao]`                          | Statično usmereno zamućenje.                                        |
| `tmix <frejmovi>`                               | Zamućenje pokreta, stapa frejmove.                                  |
| `vanimate <filter> <opcija> <ključni frejmovi>` | Animira opciju video filtera koja prima komande, npr. `gblur@soft`. |
| `aanimate <filter> <opcija> <ključni frejmovi>` | Isto za zvuk.                                                       |
| `video`, `audio <filter>`                       | Sirov ffmpeg filter, koliko god hoćete.                             |
| `tracks "Mic", 2`                               | Zvuk samo na ovim izlaznim trakama, bez toga svaka traka.           |

- Brojčana podrazumevana vrednost pravi brojčani parametar, ublažavanje kao podrazumevana vrednost se proverava kao ublažavanje.
- `label @ključ <tekst>` i `param_label <ključ> @ključ <tekst>` se [prevode](translations.md), `<tekst>` je rezerva.
- Efekat sa zvukom pri izmeni prikazuje red `tracks`, sve trake dok se ne postavi.

### Ključni frejmovi <a id="keyframes"></a>

`vrednost@vreme`, sa ublažavanjem između dva da oblikuje promenu, npr. `0@start ease_out_expo 1@0.5`.

| Vreme          | Znači               |
|----------------|---------------------|
| `0.5`          | Sekunde od početka. |
| `-0.5`         | Sekunde pre kraja.  |
| `start`, `end` | Početak, kraj.      |
| `50%`          | Na pola.            |
| `{in}`         | Parametar.          |

- Linearno bez ublažavanja, dva u isto vreme skaču.
- Vrednost se drži pre prvog i posle poslednjeg.
- U sirovim filterima `[ključni frejmovi]` animira opciju koju ffmpeg može da menja dok pušta, npr. `hue=s=[0@start 1@2]`.

### Promenljive <a id="vars"></a>

| Promenljiva   | Je                                      |
|---------------|-----------------------------------------|
| `{param}`     | Vrednost tog parametra.                 |
| `{duration}`  | Dužina reza.                            |
| `{d}`, `{st}` | Trajanje i početak starog stila, ispod. |

### Ublažavanja <a id="easings"></a>

Svako sa [easings.net](https://easings.net) u snake_case, npr. `ease_out_expo`, ili vaše `bezier(x1, y1, x2, y2)`.

### Stari stil <a id="old-style"></a>

Starije linije i dalje rade: `anchor <start|end>` i `duration <sekunde>` postavljaju `fade [ublažavanje]`, `ramp <od> <do> [ugao] [ublažavanje]`, `vanimate <filter> <opcija> <od> <do> [ublažavanje]` i `blur` na početak ili kraj, sa `{st}` i `{d}` kao njihovim početkom i trajanjem.

## Datoteke <a id="files"></a>

Efekti žive u `.eff` datotekama, vidi [Upravljanje presetima](preset-manager.md#preset-files) za to gde, `disabled`, `datoteka/ime` i opise.<br>
`disabled effect grain` isključuje jedan, `effects_presets` upozorava kad bira isključen.

[`tachytome` paket](packs.md) dolazi sa [`fade` i `blur_fade`](../../packs/tachytome/effects.eff), plus isključenim `drop_in`, `color_in`, `grain` i `duck_out` za uključivanje.
