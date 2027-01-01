# Meniji

Ne sviđaju vam se ugrađeni meniji? Napravite svoj.<br>
Meniji su `.menu` datoteke, vaše idu u `mpv/script-opts/tachytome/`, npr. `mine.menu`.
Birate ga sa `selected_menu`.

- `default` i `simple` dolaze uz Tachytome, u [`menus`](../../menus), ažuriranja ih menjaju.
- Vaša datoteka koja se zove kao one se ne čita.
- Imena ne mogu da sadrže razmake, `/`, `\`, `=`, `#`, `"` ili zagrade, niti da počnu sa `.`.

## Upravljanje menijima <a id="menu-manager"></a>

`m` u [Podešavanjima](settings.md) prikazuje sve menije.
Izabrani je označen.

| Taster          | Radi                                                                    |
|-----------------|-------------------------------------------------------------------------|
| `0`-`9`/`Enter` | Koristi meni, čuva se u `user.conf`.                                    |
| `e`             | Otvara vaš meni u [Uređivaču menija](#menu-editor).                     |
| `n`             | Kopira meni u nov vaš i menja ga.                                       |
| `r`             | Preimenuje vaš, pita da ažurira menije i konfiguracije koje ga koriste. |
| `d`             | Briše vaš, prvo pita, `default` postaje izabran ako je on bio.          |

Oni koji dolaze uz Tachytome ne mogu da se menjaju, `n` ih kopira.

## Uređivač menija <a id="menu-editor"></a>

Prikazuje Osnovu datoteke i njene menije, `tachytome` prvi, Enter otvara jedan sa redom za svaku liniju.

| Taster                           | Radi                                                                                       |
|----------------------------------|--------------------------------------------------------------------------------------------|
| `a`                              | Dodaje stavku, podmeni, razdvajač ili `show` liniju, na slobodnom tasteru, na vrhu meni.   |
| `Enter`                          | Bira tastere, akciju, natpis ili skrivenost linije, otvara meni, ili menja osnovu ili ime. |
| `e`                              | Upisuje celu liniju, ili `#` komentar.                                                     |
| `d`                              | Briše liniju ili meni.                                                                     |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera liniju ili meni.                                                                    |
| `s`                              | Čuva i zatvara.                                                                            |
| `Esc`                            | Izlazi iz menija, ili zatvara, pita kad je nešto promenjeno.                               |

- Meniji osnove koje niste menjali su bledi, Enter na jednom počinje da ga menja.
- Crveni `!` označava liniju koja nije ispravna, npr. nepoznata akcija.
- Preimenovanje menija preimenuje linije koje ga otvaraju.
- Komentari i linije koje ne dirate ostaju kakve jesu.

## Pisanje menija <a id="writing-menus"></a>

```
tachytome {
    i   mark_in
    o   mark_out
    s-i set_mark_in Set In

    v   video
}

video {
    show quality fps
    e encoder
    q quality
}
```

`tachytome` je glavni meni, svaki drugi blok je meni koji neka linija otvara po imenu, pa jedan meni može biti na više mesta.

| Linija                        | Radi                                                                                    |
|-------------------------------|-----------------------------------------------------------------------------------------|
| `<ime> {` ... `}`             | Meni.                                                                                   |
| `<tasteri> <akcija>`          | Vezuje taster, `v-e` je `v` pa `e`.                                                     |
| `<tasteri> <akcija> <natpis>` | Isto, sa vašim natpisom.                                                                |
| `<tasteri> <meni>`            | Otvara drugi meni kao [podmeni](#submenus).                                             |
| `hide <tasteri> <akcija>`     | Vezuje bez prikazivanja, taster i dalje radi.                                           |
| `show <stavke>`               | Prikazuje te vrednosti na redovima koji otvaraju ovaj meni, npr. `Video > 35 · 60 fps`. |
| Prazna linija                 | Razdvajač.                                                                              |

- Natpisi koji počinju sa `@` su ključevi [prevoda](translations.md), npr. `@menu_set_mark_in Set In`, ostatak je rezerva, `@@` za pravo `@`.
- Taster vezan sam za sebe čini nedostižnim vezivanja koja počinju njime, ona se zanemaruju uz upozorenje.

### Podmeniji <a id="submenus"></a>

- Linija koja se završava sa `{` pravi jedan baš tu, npr. `x extras {`, ne može se otvoriti odnekud drugde.
- Natpis mu je `submenu_<ime>` iz jezičke datoteke, natpis posle imena ga menja, npr. `v video Klipovi`.
- Skriven, npr. `hide s-s settings`, se i dalje otvara, samo mu nema reda.
- Meni ne može da otvara sam sebe, niti da se zove kao akcija.
- Oni bez ijednog vezanog tastera se izbacuju.
- `show` radi sa stavkama menija ili bilo kojom opcijom, sam `show` ga briše.
- Naslov pokazuje putanju, npr. `< Tac/Opt/Extras >`, vidi `menu_path_*` u [Opcijama](options.md#menu).

### Osnova <a id="base"></a>

`base <datoteka>` gradi na drugom meniju, svaki meni u njoj menja istoimeni, nova imena dodaju menije:
```
base default

tachytome {
    s-i set_mark_in
    add x mark_in
    t none
    s-s hide
}

video {
    Q quality
}
```

| Linija                        | Radi                                                           |
|-------------------------------|----------------------------------------------------------------|
| `<tasteri> <akcija>`          | Prevezuje stavku, ona zadržava mesto, nove stavke idu na kraj. |
| `add <tasteri> <akcija>`      | Dodaje još jedan taster, prikazan kao `i,x -> Označi početak`. |
| `add hide <tasteri> <akcija>` | Dodaje taster i sakriva stavku.                                |
| `<tasteri> none`              | Odvezuje taster, radi i `ignore`.                              |
| `<tasteri> hide`              | Sakriva stavku, njeni tasteri i dalje rade.                    |

- Izmene nalaze akciju bilo gde u tom meniju, uključujući `{` podmenije.
- Akcija dva puta u meniju menja prvu, uz upozorenje.

## Akcije <a id="actions"></a>

Sve što linija menija može da veže:

| Akcija                                             | Radi                                       |
|----------------------------------------------------|--------------------------------------------|
| `goto`                                             | [Idi na](go-to.md).                        |
| `mark_in`, `mark_out`                              | Označava početak ili kraj.                 |
| `set_mark_in`, `set_mark_out`                      | Upisuje oznaku.                            |
| `cut_out`                                          | Iseca ono između oznaka.                   |
| `cut_outs`                                         | Lista [isečenih delova](cut-out.md).       |
| `encoder`, `quality`, `fps`, `keyframes`, `preset` | Podešavanja [videa](video-audio.md).       |
| `resolution`                                       | Lista [Rezolucija](resolution.md).         |
| `lossless_cut`, `accurate_cut`                     | Prekidači [reza](video-audio.md#cuts).     |
| `audio_encoder`, `audio_bitrate`                   | Podešavanja [zvuka](video-audio.md#audio). |
| `combine_audio`, `combined_audio_only`             | [Spoji audio](tracks.md#combine-audio).    |
| `tracks`                                           | Lista [Trake](tracks.md).                  |
| `effects`                                          | Lista [Efekti](effects.md).                |
| `presets`                                          | [Preseti](presets.md).                     |
| `path`, `space_replacement`                        | [Putanja](path.md).                        |
| `trash_source`, `trash_source_now`                 | Bacanje izvora u smeće.                    |
| `join`                                             | [Spoji](join.md) lista.                    |
| `screenshot`                                       | [Snimak ekrana](screenshot.md).            |
| `render`, `render_queue`, `render_pause`           | [Renderovanje](render-queue.md).           |
| `stats`                                            | Prikaz [statistika](stats.md).             |
| `config_manager`                                   | [Podešavanja](settings.md).                |
| `menu_preset`                                      | Menja meni, čuva se u `user.conf`.         |
| `language`                                         | Menja jezik, čuva se u `user.conf`.        |
| `version`                                          | Menja verziju, pa ažurira.                 |
| `update`                                           | [Ažurira](upgrading.md#update) Tachytome.  |
| `help`                                             | Režim [pomoći](interface.md#help).         |
| `close`                                            | Zatvara meni.                              |
| `video`                                            | Podmeni [Video](video-audio.md).           |
| `audio`                                            | Podmeni [Audio](video-audio.md#audio).     |
