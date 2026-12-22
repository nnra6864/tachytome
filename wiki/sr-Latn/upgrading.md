# Ažuriranje

## Ažuriranje <a id="update"></a>

`u` u [Podešavanjima](settings.md) ažurira Tachytome na opciju `version`, posle restartujte mpv.

| `version` | Instalira                                                            |
|-----------|----------------------------------------------------------------------|
| `latest`  | Izdanje označeno kao Latest, ili najveći tag verzije. Podrazumevano. |
| `master`  | Tu granu, radi svako ime grane.                                      |
| `3`       | Najnoviji 3.x.x.                                                     |
| `2.1`     | Najnoviji 2.1.x.                                                     |
| `1.2.5`   | Tačno 1.2.5.                                                         |

- Tagovi izgledaju kao `v1.2.5` ili `1.2.5`, ostali kao `v2.0-rc1` se preskaču.
- `v` u Podešavanjima navodi `master`, `latest`, ostale grane i svako izdanje, npr. `2  najnoviji 2.x.x, sada 2.0.0`, `/` pretražuje.
- Izbor druge verzije tu odmah nudi ažuriranje, Uređivač konfiguracije je samo postavlja.
- Ažuriranja koja prelaze glavnu verziju, npr. `2.4.1 -> 3.0.0`, to kažu pre instaliranja, starije verzije upozore da nisu podržane.
- [Paketi](packs.md) sa ažuriranjima se navode u istoj potvrdi i ažuriraju posle Tachytome-a.
- [Daemon](devices.md) se ažurira u istoj potvrdi ako je instaliran za vas, onaj za sve ažurira instaler ili [`tachytome update`](#the-daemon). Pokrenut se menja kad se restartuje.
- `update_check=yes` proverava u pozadini kad se meni prvi put otvori, i daemon instaliran za vas, javi jednom po verziji i prikaže je pored Ažuriraj.

### Odakle se ažurira <a id="where-it-updates-from"></a>

| Instalacija                          | Ažurira se iz                                                                      |
|--------------------------------------|------------------------------------------------------------------------------------|
| Git klon                             | Svog remote-a, `origin` kad je odvojen na izdanju, prelazeći na granu ili izdanje. |
| Unutar drugog repoa, npr. dotfajlova | Servera sa kog je instaliran, GitHub-a ako nije poznat.                            |
| Bez git-a                            | Servera sa kog je instaliran, GitHub-a ako nije poznat.                            |

- Latest izdanje se traži od GitHub-a, GitLab-a i Forgejo/Gitea servera, ostali padaju na najveći tag.
- Nekomitovane izmene ili lokalni komiti koje bi ažuriranje odbacilo se prvo navode.
- Bez git-a se prvo navode fajlovi koje ste menjali, oni koje ste dodali ostaju, a neuspelo ažuriranje vraća staru verziju.<br>
  Instalirano pre 3.0.0? Prvo ažuriranje ne zna šta ste menjali i to kaže.

### Daemon <a id="the-daemon"></a>

`tachytome update` u terminalu ažurira samo [daemon](devices.md), za računare bez mpv-a.

- Instalira najnovije izdanje iste glavne verzije, pošto pita i proveri ga sa `SHA256SUMS`.
- Pamti odakle je preuzet, to koristi i `u`. `tachytome update https://example.com/me/tachytome-cli` prelazi na drugi server.
- Ako je instaliran za sve, traži vašu `sudo` lozinku. Na Windowsu ga pokrenite kao admin.
- Pokrenut ostaje stari dok se ne restartuje, Ctrl+C pa `tachytome`, ili `systemctl --user restart tachytome` ako se pokreće pri prijavi.

## Prenos konfiguracije <a id="migrations"></a>

Kad nova verzija promeni format konfiguracije, prvo pokretanje posle ažuriranja pokazuje šta se menja i pita:

| Izbor                         | Radi                                                                |
|-------------------------------|---------------------------------------------------------------------|
| **Prenesi**                   | Pretvara vašu konfiguraciju, stare datoteke ostaju kao `.bak`.      |
| **Preskoči, kreni ispočetka** | Koristi nove podrazumevane, stare datoteke ostaju kao `.bak`.       |
| **Kasnije**                   | Pita ponovo pri sledećem pokretanju, do tada koristi podrazumevane. |

Ako se mpv ugasi ili se disk napuni na pola, sve se vraća kako je bilo i pita ponovo pri sledećem pokretanju.<br>
Verzija koja je poslednja radila se čuva u [folderu stanja](recovery.md#state-dir).

### 2.0.0 -> 3.0.0 <a id="200---300"></a>

Opcije:
- `user.conf` menja `tachytome.conf` i `default.conf` za opcije, podrazumevane dolaze iz samog Tachytome-a, vidi [Konfiguracija](config.md).
- Ostale linije iz `tachytome.conf` i one koje ste otkomentarisali u `default.conf` idu u `user.conf`, `default.conf` se briše.
- `tachytome.conf` zadržava samo `configs=`, sa `user` gde su bile vaše opcije, npr. `configs=work,user`.<br>
  Opcije i iznad i ispod njega? Navodi ih i pita da li se `user.conf` učitava prvi ili poslednji.
- `default` izlazi iz `configs=`, njegove linije se učitavaju pre konfiguracija kad je bio prvi, inače posle njih, zakomentarisane kad je bio isključen.
- `combine_audio`, `combined_audio_only`, `combined_audio_name`, `audio_tracks` i `video_tracks` postaju jedan lanac [`tracks`](tracks.md).<br>
  Npr. `audio_tracks=1,3` sa `combine_audio=yes` postaje `tracks=keep 1,3 mix "Combined" at 1`.<br>
  Miks zadržava staro ime, `Combined` kad nije postavljeno, Samo spojeni postaje `keep @mixes`.<br>
  Kad su podeljene u više konfiguracija, svaka dobija lanac koji su do nje zajedno pravile.
- `language=sr` postaje `sr-Latn`, `sr` je sada ćirilica.
- Prekinuti redovi renderovanja se takođe pretvaraju.
- Stare [statistike](stats.md) ostaju u zbiru, nove broje izvor jednom, kad ode u smeće.
- Preskakanje čuva `tachytome.conf` i `default.conf` kao `.bak`, počinje sa praznim `user.conf` i ostavlja stare opcije traka, zanemarene uz upozorenje.

Meniji:
- Meniji izlaze iz konfiguracija u [`.menu` datoteke](menus.md), `menu mine { ... }` postaje `mine.menu`, imena koja Tachytome već koristi dobijaju `old_`.
- Prevezivanja kao `menu R render` idu u nov `user.menu` koji gradi na vašem izabranom meniju, i on postaje izabran.
- Akcija `configs` je sada `config_manager`.
- `simple` je `default` koji prikazuje samo ono što treba za sečenje, ostali tasteri i dalje rade. Njegovih starih tastera više nema, npr. Enkoder je `v-e`, ne `e`.
- Podešavanja se otvaraju pravo sa `s-s`, meniji koji su menjali njihov stari podmeni dobijaju nazad stavke iz 2.0.0 pa ostaju isti.

Preseti i efekti:
- `default.eff`, `default.res` i `default.trk` se brišu, sada dolaze kao [`tachytome` paket](packs.md).
- Oni koje ste dodali ili promenili idu u `user.eff`, `user.res` ili `user.trk`, oni koje ste uključili ili isključili ostaju takvi u paketu.
- `effects_presets=blur_fade`, staro podrazumevano, ide u `user.conf` ako ga nikad niste postavili.
- Preskakanje ih čuva kao `.bak`.
- Paket se instalira u oba slučaja, `d` u [Upravljanju paketima](packs.md#pack-manager) ga briše, Enter ga tamo vraća.

Daemon:
- Jednom pita da li da instalira [tachytome daemon](devices.md), posle Ne ponovo pitaju Uređaji.

### 1.0.0 -> 2.0.0 <a id="100---200"></a>

- `mpv/script-opts/tachytome.conf` postaje `mpv/script-opts/tachytome/user.conf`, zadržavaju se samo opcije koje ste promenili.<br>
  Linije koje su već u `user.conf`, npr. od instalera, ostaju i pobeđuju stare.
- `combine_audio`, `first_audio_only` i `combined_audio_name` postaju lanac [`tracks`](tracks.md), opcije kojih više nema se izbacuju.
- Svi prelaze na nov `default` meni, `selected_keymap` se izbacuje.
- Vaše keymape postaju meniji, `keymap mine ... end` postaje `menu mine { ... }`.<br>
  `ignore` postaje `none`, `base builtin`/`base default` postaju `base simple`, `base nested` postaje `base default`.<br>
  Keymape nazvane kao ugrađeni meni dobijaju `old_`, ravna prevezivanja kao `keymap r render` postaju `menu r render`.
- `tachytome-effects.conf` postaje `.eff` datoteke, efekti koje ste dodali ili promenili idu u `custom.eff`.
- `effects_presets=blur_fade`, staro podrazumevano, ide u `user.conf` ako ga nikad niste postavili.
- Istorija putanja, statistike i redovi se premeštaju iz `~/.local/share/tachytome` u `~/.local/state/tachytome` na Linuxu.
- Git instalacija koju je updater iz 1.0.0 ostavio na `master` prelazi na najnovije izdanje kad je to isti komit.
