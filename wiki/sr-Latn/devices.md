# Uređaji

`s-s` u meniju, pa `D`.<br>
Računari koji renderuju za vas, redosledom kojim dobijaju sledeći render kad ih je više slobodno.<br>
Potreban je tachytome daemon na oba, bez njega renderuje samo ovaj računar, a otvaranje liste nudi da ga instalira za vašeg korisnika.<br>
Za računar bez mpv-a preuzmite ga sa njegovih [izdanja](https://github.com/nnra6864/tachytome-cli/releases), treba mu samo FFmpeg. Radi i na Androidu, u Termuxu.

| Taster                           | Radi                                                               |
|----------------------------------|--------------------------------------------------------------------|
| `Tab`                            | Uključuje ili isključuje uređaj, isključen završava ono što ima.   |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera ga.                                                         |
| `n`                              | Novi uređaj, po [adresi](#addresses).                              |
| `Enter`                          | Menja mu adresu.                                                   |
| `p`                              | Traži [uparivanje](#pairing), ili ponovo prikazuje otvoren zahtev. |
| `P`                              | Uparuje se unosom njegovog koda.                                   |
| `r`                              | Preimenuje ga, samo ovde, prazno vraća njegovo ime.                |
| `d`                              | Briše ga i prekida uparivanje, prvo pita.                          |
| `c`                              | Prikazuje kod za uparivanje ovog računara.                         |
| `R`                              | Uključuje ili isključuje [daljinski rad](#remote).                 |
| `/`                              | Pretražuje.                                                        |
| `Esc`                            | Nazad, sve se odmah čuva.                                          |

- `local` je ovaj računar, isključite ga da ostane slobodan, npr. za igru.
- Adresa izabranog uređaja i enkoderi koje može da koristi se vide ispod.

| Stanje      | Znači                                              |
|-------------|----------------------------------------------------|
| slobodan    | Ne radi ništa.                                     |
| zauzet      | Renderuje.                                         |
| pauziran    | [Pauziran](#pausing), ostali rade dalje.           |
| nedostupan  | Ne može da se dosegne ili tachytome nije pokrenut. |
| nije uparen | Treba ga upariti.                                  |

## Pauziranje <a id="pausing"></a>

Računar neko vreme ne renderuje, npr. zbog igre, ni za sebe ni za druge. Ostali uređaji rade dalje.

| U terminalu na njemu        | Radi                                                                                        |
|-----------------------------|---------------------------------------------------------------------------------------------|
| `tachytome pause`           | Staje odmah. Svoj render nastavlja kasnije, a render drugog računara ide sledećem uređaju.  |
| `tachytome pause-when-done` | Prvo završi render koji radi.                                                               |
| `tachytome resume`          | Nastavlja.                                                                                  |
| `p` u `tachytome`           | Isto što i `pause` i `resume`, prvo pita ako renderuje za drugi računar.                    |
| `tachytome pause-queue`     | Ne pokreće nove rendere ni na jednom uređaju do `resume-queue`, tekući se završe. I `P` tu. |

- Ostaje pauziran i posle ponovnog pokretanja.
- `P` u [redu renderovanja](render-queue.md) pauzira jedan render ili ceo red.

## Daljinski rad <a id="remote"></a>

Isključen je dok ga ne uključite sa `R`, ili sa `tachytome remote on` gde mpv nije otvoren. Svaki računar ima svoj prekidač, treba da bude uključen na oba.<br>
Dok je isključen ništa ne sluša i ne povezuje se, npr. na javnoj mreži, i renderuje samo ovaj računar.

- Uparivanja i lista ostaju.
- Renderi koje je uređaj imao se vraćaju u red.

## Uparivanje <a id="pairing"></a>

1. Uključite [daljinski rad](#remote) na oba.
2. Dodajte drugi računar sa `n`, odmah mu stiže zahtev, `p` ga šalje ponovo.
3. Oba prikazuju isti broj, prihvatite na oba u roku od 2 minuta.

- Pitanje se otvara gde god da ste u mpv-u, u svakom mpv prozoru, a ako kucate čeka da završite.
- Odbijte ako se brojevi razlikuju, neko je između.
- `p` ga ponovo otvara dok oba ne prihvate, odbijanje tada povlači vaš pristanak.
- Posle odbijanja tom računaru se ne može poslati zahtev 30 sekundi.
- Ako tamo nema mpv-a, pokrenite `tachytome` na njemu, `y` prihvata. U [kontejneru](#containers) je to `./attach.sh`.
- Brisanje uređaja prekida uparivanje.

Kodom, kad niko nije za drugim računarom:

1. Na njemu pokrenite `tachytome pair`, npr. preko SSH-a, ili pritisnite `c` ovde, prikazuje kod 2 minuta.
2. Na ovom pritisnite `P` i unesite kod.

U oba slučaja:

- Novi uređaj se zove po adresi dok se ne upari, onda po svom imenu u mreži, osim ako ste ga preimenovali.
- Ime koje je već upareno pita da ga preimenujete, zamenite ili otkažete.
- Uređaj koji ste ranije uparili zadržava ime, nova adresa mu se dodaje.
- Pogrešan kod zatvara uparivanje, `c` prikazuje novi.
- Neka `tachytome` ili mpv radi na njemu, inače je nedostupan. Autostart u [instaleru](installation.md#installer) ga pokreće pri prijavi.
- Mpv pokreće daemon ako je daljinski rad uključen, gasi se minut nakon što zatvorite mpv ako nema šta da radi.
- `tachytome` u terminalu ga pokreće i otvara njegov [panel](#panel), i posle toga ostaje upaljen. Na Windowsu ima svoj prozor.
- `tachytome update` ga ažurira, `tachytome version` ispisuje verziju, vidi [Ažuriranje](upgrading.md#the-daemon).
- Računari ne moraju da imaju istu verziju, Uređaji javljaju ako su dve previše različite i koju treba ažurirati.
- Pauziran render zadržava svoju memoriju, na uređaju koji je nema dovoljno ga radije otkažite.

## Panel <a id="panel"></a>

`tachytome` u terminalu prikazuje uređaje, rendere, podešavanja i log, za računare bez mpv-a.

| Taster           | Šta radi                                                                              |
|------------------|---------------------------------------------------------------------------------------|
| `j`/`k`, Up/Down | Pomeranje.                                                                            |
| Enter, Tab       | Pali ili gasi uređaj, menja podešavanje, pauzira render ili ponovo pokušava neuspeli. |
| `d`              | Uklanja uređaj ili otkazuje render, prvo pita.                                        |
| `a`              | Dodaje uređaj preko adrese i [koda](#pairing).                                        |
| `c`              | Prikazuje kod za uparivanje.                                                          |
| `y`/`n`          | Prihvata ili odbija računar koji traži uparivanje.                                    |
| `p`              | [Pauzira](#pausing) ovaj računar.                                                     |
| `P`              | Pauzira red.                                                                          |
| `l`              | Prikazuje samo log.                                                                   |
| `q`              | Izlazi, on nastavlja da radi.                                                         |
| Ctrl+C           | Gasi ga, dvaput ako renderuje.                                                        |

Renderi drugih računara se samo prikazuju, pauzirajte ih ili otkažite tamo odakle su došli.

## Šta se šalje <a id="what-gets-sent"></a>

- Svaki slobodan uređaj renderuje po jedan, [farma](#render-farm) više njih, u redu i gore desno se vidi šta je gde.
- Renderi koji koriste [isti fajl](render-queue.md#same-file) kao neki pre njih ga čekaju.
- Šalje se samo isečak, kopira se iz izvora pored izlazne datoteke kad uređaj uzme render, a posle se briše.
- Cela datoteka se šalje ako ne može tačno da se iseče, npr. neki snimci sa telefona i sve osim mkv, mp4 i mov, ili ako nijedan mpv nije otvoren.
- URL-ovi se šalju kakvi jesu, uređaj ih sam preuzima.
- [Izmenite](render-queue.md#editing) render u redu da mu izaberete uređaj.
- Isečak koji nijedan uređaj sa liste ne može ne ide u red, piše šta nedostaje.
- Onaj koji može samo nedostupan ili isključen uređaj čeka u redu, tamo piše koji.

## Farma za renderovanje <a id="render-farm"></a>

Jedan računar prima vaše rendere i deli ih drugima, samo njega dodajete u listu. U terminalu na njemu:

```sh
tachytome remote on
tachytome farm on
tachytome add 192.168.1.21 123456
tachytome
```

- `add` traži adresu računara koji renderuje i kod koji na njemu prikaže `tachytome pair`.
- Zauzeto ime dobija broj, `tachytome add 192.168.1.21 123456 nas` ga zove `nas`.
- `tachytome devices` ih prikazuje, `tachytome remove` sa imenom uklanja jedan.
- Ako na njemu ima mpv, farma koristi njegovu listu Uređaja.
- Samo prosleđuje rendere, uz `tachytome set farm-renders on` renderuje i sam.
- Dobija onoliko rendera odjednom koliko ima slobodnih računara. Renderi iz mpv-a na samoj farmi idu pre onih koje je dobila.
- I računar na kom sečete može da bude u farmi. Svoj render dobija nazad samo ako su ostali zauzeti.
- Farma može da ima druge farme kao uređaje.
- Posle ponovnog pokretanja nastavlja ono što ima, a uz `tachytome set on-restart give-back` to vraća računaru od kog je stiglo.
- Fajlovi idu preko njega, pa mu treba prostor i dobra veza.

## Kontejneri <a id="containers"></a>

Za računar koji stalno radi, uz `podman` ili `docker`, FFmpeg je uključen. `docker compose` radi isto:

```sh
git clone https://git.nnstdios.com/nnra6864/tachytome-cli
cd tachytome-cli/container
podman compose up -d device
./attach.sh pair
```

- `farm` umesto `device` od njega pravi [farmu](#render-farm), a `./attach.sh add 192.168.1.21 123456` joj dodaje uređaje.
- `./attach.sh` je `tachytome` u kontejneru, sam otvara [panel](#panel), a uz komandu je pokreće.
- `TACHYTOME_NAME=nas` u fajlu `.env` pored `compose.yaml` mu daje ime, `TACHYTOME_PORT` menja port.
- Koristi mrežu samog računara, pa rade i imena npr. iz VPN-a, a [fajervol](#firewall) mora da ga propusti.
- Za hardverske enkodere uklonite komentar sa `devices` u `compose.yaml`.
- `git pull` i `podman compose up -d --build device` ga ažuriraju, bez `--build` i dalje radi stari.

## Adrese <a id="addresses"></a>

IP ili ime u mreži, sa portom ako nije 23800, npr. `192.168.1.20`, `desktop.lan:23801` ili `[fd00::5]:23801`.<br>
Stavite zarez između više njih, npr. LAN i VPN, `192.168.1.20, 100.64.0.5`, koristi se prva koja odgovori.

## Fajervol <a id="firewall"></a>

Računar koji renderuje za druge mora da pusti TCP port 23800, onom koji šalje rendere ne treba ništa.<br>
Na ruteru se ne otvara ništa, van svoje mreže koristite VPN, npr. `NetBird`.

Kad uključite [daljinski rad](#remote), nudi da doda pravilo ako je uključen `ufw` ili `firewalld`, isto i Uređaji dok je uključen, a u terminalu `tachytome remote on` i `tachytome pair`. Deinstalacija ga uklanja.<br>
Posle Ne pitaj više, obrišite `firewall` u [folderu stanja](recovery.md#state-dir) da ponovo pita.<br>
Port je otvoren svima koji mogu da dođu do ovog računara, ali dalje prolaze samo upareni.<br>
Promenili ste port preko `TACHYTOME_PORT`? Njega propustite ručno, pravilo ostaje na starom.

Ručno, za `ufw`:
```sh
printf '%s\n' '[tachytome]' 'title=Tachytome' 'description=Renders for paired machines' 'ports=23800/tcp' | sudo tee /etc/ufw/applications.d/tachytome
sudo ufw allow tachytome
```

Samo za vašu mrežu, odbijte i dodajte ovo, sami ga uklanjate:
```sh
sudo ufw allow from 192.168.1.0/24 to any port 23800 proto tcp
```

`firewalld`:
```sh
sudo firewall-cmd --permanent --add-port=23800/tcp && sudo firewall-cmd --reload
```

Windows pita kad tachytome prvi put počne da sluša, dozvolite na privatnim mrežama, ili u `PowerShell` kao administrator:
```powershell
New-NetFirewallRule -DisplayName Tachytome -Direction Inbound -Protocol TCP -LocalPort 23800 -Action Allow
```

I macOS pita ako mu je fajervol uključen.

## Opcije <a id="options"></a>

Lista, uparivanja i daljinski rad važe samo za taj računar, čuvaju se u [folderu stanja](recovery.md#state-dir), ne u vašoj konfiguraciji.<br>
Daemon tu piše i svoj zapis, `daemon/daemon.log`.

`device_grace` i `device_unreachable` određuju šta se dešava kad neki nestane, vidi [Opcije](options.md#devices).<br>
Da uređaj nije dostupan javlja samo kad je potreban nekom renderu.
