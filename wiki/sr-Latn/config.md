# Konfiguracija

Sve živi u `mpv/script-opts/tachytome/`:

| Datoteka                  | Sadrži                                                   |
|---------------------------|----------------------------------------------------------|
| `user.conf`               | Vaše opcije, prazan pri prvom pokretanju.                |
| `*.conf`                  | Još [konfiguracija](#configs), npr. `work.conf`.         |
| `tachytome.conf`          | Interne opcije kao redosled učitavanja konfiguracija.    |
| `*.res`, `*.trk`, `*.eff` | Vaši [preseti i efekti](preset-manager.md#preset-files). |
| `*.menu`                  | Vaši [meniji](menus.md).                                 |
| `packs/`                  | [Paketi](packs.md).                                      |
| `lang/`                   | Vaši [prevodi](translations.md).                         |

U `user.conf` stavite samo ono što hoćete da promenite, ostalo dolazi iz [ugrađene konfiguracije](../../tachytome.conf):
```
quality=40
container=mp4
output_dir=~/Clips
```

Lakši način je [Uređivač konfiguracije](settings.md#config-editor), `s-s` u meniju pa Enter na konfiguraciji, opisuje svaku opciju i odmah prikazuje izmene.<br>
Svaka opcija je i u [Opcijama](options.md).<br>
Linkovane datoteke, npr. iz dotfiles repoa, ostaju linkovi kad ih Tachytome sačuva, osim na Windowsu.

## Greške <a id="mistakes"></a>

Greške u bilo kojoj konfiguraciji, meniju ili datoteci preseta, kao nepoznata opcija ili loša vrednost, su navedene ispod menija sa datotekom i linijom dok ih ne ispravite.<br>
Loša vrednost zadržava prethodnu, Uređivač konfiguracije je odbija i kaže zašto.

Otvaranje menija nudi da ukloni one u konfiguracijama, prvo navede svaku liniju.<br>
Zadrži pita ponovo u sledećem mpv-u, Ne pitaj više tek kad ima novih, ili kad obrišete `config_warnings` u [folderu stanja](recovery.md#state-dir).

## Konfiguracije <a id="configs"></a>

Dodatne `.conf` datoteke se učitavaju redosledom iz `configs` u `tachytome.conf`:
```
configs=work,user,!old,stream
```

- Kasnije pobeđuju.
- `!ime` isključuje jednu, zadržavajući joj mesto.
- `user` se uvek učitava, poslednji kad nije naveden.
- Datoteke koje nisu navedene se prikazuju kao isključene.
- `default` i `tachytome` su zauzeti, imena ne mogu da sadrže razmake, `/`, `\`, `,`, `!`, `#` ili `=`, niti da počnu sa `.`.
- Linija `configs` unutar konfiguracije se zanemaruje uz upozorenje.
- [Podešavanja](settings.md) njima upravljaju i ponovo ih učitavaju.<br>
  To resetuje opcije koje ste promenili iz menija, prvo ih sačuvajte sa Učitaj trenutno.
- [Akcije](menus.md#actions) `menu_preset`, `language` i `version` čuvaju ono na šta prebace u `user.conf`.

## Izmene u sesiji <a id="session-changes"></a>

Sve promenjeno iz menija, ili [Presetima](presets.md), traje dok se mpv ne zatvori.<br>
Učitaj trenutno u [Uređivaču konfiguracije](settings.md#config-editor) to upisuje u konfiguraciju.

## Tasteri <a id="binds"></a>

Tachytome-ovi tasteri su u [Meniju](menu.md), mpv-ovom `input.conf` trebaju samo [globalni](menu.md#global-keys).
