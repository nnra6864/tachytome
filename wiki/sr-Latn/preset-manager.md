# Upravljanje presetima

Upravlja [presetima rezolucije](resolution.md#presets), [presetima traka](tracks.md#presets) i [efektima](effects.md).<br>
`m` u njihovim listama Preseti ili u listi Efekti ga otvara.

| Taster        | Radi                                        |
|---------------|---------------------------------------------|
| `Tab`/`0`-`9` | Uključuje ili isključuje preset, i Enter.   |
| `e`           | [Menja](#editing) jedan od vaših.           |
| `n`           | Pravi nov.                                  |
| `d`           | Briše ga, prvo pita.                        |
| `R`           | Resetuje vaše datoteke te vrste, prvo pita. |
| `Esc`         | Nazad.                                      |

- Prikazuje svaki preset te vrste ispod njegove datoteke, i isključene, one iz [paketa](packs.md) ispod `paket/datoteka`.
- Svaka izmena se odmah upisuje u datoteku.
- Uključivanje dodaje ili uklanja `disabled` ispred, ostatak datoteke ostaje kakav jeste.
- Brisanje uklanja preset, ceo blok efekta, i njegov komentar kad ga ne deli sa drugima.
- Datoteka koja ostane bez preseta se briše.
- Resetovanje prazni `user.res`, `user.trk` ili `user.eff`, ili briše sve datoteke te vrste, paketi se ne diraju.
- Datoteka promenjena van Tachytome-a dok je otvorena se ponovo čita, vaša izmena se preskače uz upozorenje.
- Isključeni ili obrisani efekti se poništavaju, lanci koji koriste preset kog više nema to kažu kad se koriste.

## Datoteke preseta <a id="preset-files"></a>

| Vrsta              | Datoteke | Izgledaju kao                  |
|--------------------|----------|--------------------------------|
| Preseti rezolucije | `.res`   | `vertical = 1080x1920 cover`   |
| Preseti traka      | `.trk`   | `voice_mix = mix 2,3 "Voices"` |
| Efekti             | `.eff`   | `effect fade` ... `end`        |

- Žive u `mpv/script-opts/tachytome/` i u [paketima](packs.md), čita se svaka datoteka, abecednim redom, `#` počinje komentar.
- Imena ne razlikuju velika i mala slova, poslednje ime u datoteci pobeđuje uz upozorenje, dve datoteke mogu svaka da imaju svoje.
- `datoteka/ime` bira jedan iz datoteke, npr. `mine/vertical`, samo ime bira poslednju datoteku, pa vaši pobeđuju pakete.
- `disabled` ispred isključuje jedan, ne prikazuje se, a samo ime preskače na prethodnu datoteku koja ga ima.

### Opisi <a id="descriptions"></a>

`#` linije odmah iznad preseta su njegov opis, prikazan ispod liste dok je pod kursorom:
```
# Vertikalno 9:16 za Shorts, Reels i TikTok
#
#   odseca strane
vertical = 1080x1920 cover
```

- Svaka linija komentara do prve prazne, samo `#` je prazna linija, uvlačenje posle `# ` se zadržava.
- Preseti bez prazne linije između dele komentar iznad grupe, osim ako jedan ima svoj.
- Komentar sa praznom linijom ispod, kao zaglavlje datoteke, ne pripada ničemu.
- `# @ključ <tekst>` ga čita iz [jezičke datoteke](translations.md), `<tekst>` i linije ispod su rezerva.

## Čuvanje <a id="saving"></a>

`s` u listi Rezolucija ili Trake, ili u njihovim listama Preseti, čuva lanac koji imate kao preset.

- Pita samo za ime, proverava ga dok kucate.
- Ide na kraj datoteke u koju ste poslednje čuvali, na početku `user.res` ili `user.trk`.
- Preset tamo sa tim imenom se menja posle pitanja.
- Preseti u lancu se čuvaju po imenu, pa ih nov prati kad se promene.

## Izmena <a id="editing"></a>

`e` otvara preset rezolucije ili traka u listi Rezolucija ili Trake, `n` prazan, vaš lanac ostaje kakav je bio.

- Ime i Opis stoje na vrhu, za nov i Datoteka, menjaju se samo kad ih izaberete.
- Opisi primaju više linija sa `Shift+Enter`.
- `s` čuva, `Esc` pita da sačuva, odbaci ili nastavi izmenu kad je nešto promenjeno.
- Prepisuje se na mestu, zadržavajući `disabled`, komentare i mesto u datoteci.
- Preimenovanje pita da ažurira ono što ga koristi.

### Uređivač efekata <a id="effect-editor"></a>

Efekti se otvaraju ovde, sa istim redovima na vrhu i redom za svaku liniju [efekta](effects.md#writing-effects), crveni `!` označava liniju koja nije ispravna.

| Taster                           | Radi                                                               |
|----------------------------------|--------------------------------------------------------------------|
| `a`                              | Dodaje liniju posle kursora, sa njenim podrazumevanim vrednostima. |
| `Enter`                          | Bira vrednost linije za izmenu, ili Ime/Datoteku/Opis.             |
| `e`                              | Upisuje celu liniju, ili `#` komentar.                             |
| `d`                              | Briše liniju.                                                      |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera liniju.                                                     |
| `s`                              | Čuva, treba bar jedna linija efekta.                               |
| `Esc`                            | Zatvara, pita kad je nešto promenjeno.                             |

- Dodavanje pita samo za vrednosti bez podrazumevanih, kao filter za `video`, fejdovi i rampe dolaze sa ključnim frejmovima.
- Komentari i prazne linije se zadržavaju.

Enter na ključnim frejmovima ih prikazuje, sa krivom između svaka dva:

| Taster  | Radi                                                         |
|---------|--------------------------------------------------------------|
| `Enter` | Menja vrednost ili vreme, ili bira krivu, `e` upisuje jednu. |
| `a`     | Dodaje jedan posle kursora, kao `vrednost@vreme`.            |
| `d`     | Briše ga, ili vraća krivu na linearnu.                       |
| `Esc`   | Nazad u Uređivač efekata.                                    |
