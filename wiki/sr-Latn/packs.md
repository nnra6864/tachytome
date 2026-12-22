# Paketi

Preseti, efekti, meniji i prevodi koje je neko spakovao, obično git repo.<br>
Žive u `mpv/script-opts/tachytome/packs/`, svaki u svom folderu:
```
packs/nnra/
  fades.eff
  vertical.res
  mine.menu
  lang/sr.lua
```

| Šta              | Ime                  | npr.                 |
|------------------|----------------------|----------------------|
| Preseti i efekti | `paket/datoteka/ime` | `nnra/fades/blur_in` |
| Meniji           | `paket/ime`          | `nnra/mine`          |

- Samo ime prvo bira vaše datoteke, pa pakete.
- Njegov `lang/` dopunjuje Tachytome-ove [prevode](translations.md), vaš `lang/` pobeđuje.
- Datoteke paketa slobodno menjajte, ništa ih ne vraća, ali ažuriranje pita pre nego što ih zameni.
- Efekti i preseti koji dolaze uz Tachytome su paket [`tachytome`](../../packs/tachytome), [instaler](installation.md#installer) ga nudi, a Upravljanje paketima ga dodaje kasnije.

## Upravljanje paketima <a id="pack-manager"></a>

`p` u [Podešavanjima](settings.md), prikazuje vaše pakete i odakle dolaze.

| Taster          | Radi                                              |
|-----------------|---------------------------------------------------|
| `Enter`/`0`-`9` | Ažurira paket, instalira `tachytome` kad ga nema. |
| `a`             | Instalira jedan sa linka repoa.                   |
| `d`             | Briše ga, prvo pita.                              |

- Instaliranje ga klonira git-om, ili preuzima njegovo najnovije izdanje, ili podrazumevanu granu kad izdanja nema, sa GitHub-a, GitLab-a ili Forgejo/Gitea, za cgit treba git.
- Ažuriranje radi pull za git paket, inače ponovo preuzima najnovije izdanje, `tachytome` se ažurira iz Tachytome-ove kopije.
- Datoteke koje ste promenili, a ažuriranje bi ih zamenilo, se prvo navode, Ne ga preskače.
- Paket koji ste ubacili bez git-a nema odakle da se ažurira.
- [Ažuriranje](upgrading.md#update) u Podešavanjima ažurira i pakete.

## Pravljenje <a id="making-one"></a>

Stavite datoteke u repo, to je to, ljudi ga dodaju sa `a`.<br>
`pack.conf` sa `min_version=3.0.0` preskače paket na starijem Tachytome-u, uz upozorenje.

Hoćete da ga dobiju ljudi na drugim jezicima? Koristite `@ključ` imena i opise, vidi [Opisi](preset-manager.md#descriptions), i dodajte `lang/`.
