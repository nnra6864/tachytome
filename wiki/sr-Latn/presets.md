# Preseti

Opcije koje uključujete i isključujete iz menija, npr. `sharing` za mp4 kvaliteta 50 koji možete poslati bilo gde.<br>
`P` u meniju prikazuje presete koji dolaze uz Tachytome, pa vaše [konfiguracije](config.md#configs), osim `user`.

| Taster                           | Radi                             |
|----------------------------------|----------------------------------|
| `Tab`/`Enter`/`0`-`9`            | Uključuje ili isključuje preset. |
| `Shift+Up`/`K`, `Shift+Down`/`J` | Pomera ga, niži pobeđuju.        |

- Prelazak preko jednog pokazuje šta postavlja.
- Uključivanje odmah postavlja njegove opcije, posle ih i dalje možete menjati iz menija.
- Isključivanje, ili pomeranje, vraća opcije koje dira na vaše konfiguracije i presete koji su još uključeni.
- Važe samo opcije Izlaza, Videa, Zvuka, Rezolucije, Traka, Efekata i Snimka ekrana.
- Traje do kraja sesije, Učitaj trenutno u [Uređivaču konfiguracije](settings.md#config-editor) ga čuva.

## Pravljenje <a id="making-one"></a>

Svaka konfiguracija je preset, npr. `share.conf`:
```
fps=60
quality=40
container=mp4
```

Vaš koji se zove kao neki koji dolazi uz Tachytome ga menja, oni su u [`presets`](../../presets).
