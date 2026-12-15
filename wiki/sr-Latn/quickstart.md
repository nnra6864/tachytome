# Brzi početak

Otvorite video, prvi put piše koji taster otvara Tachytome. Pa:

| Taster    | Radi                                             |
|-----------|--------------------------------------------------|
| `t`       | Otvara Tachytome meni.                           |
| `g` `10`  | Ide na 10. sekundu, Enter potvrđuje.             |
| `i`       | Označava početak.                                |
| `g` `90%` | Ide na 90% videa.                                |
| `o`       | Označava kraj.                                   |
| `g` `i`   | Ide na početak da ga proverite, `g` `o` na kraj. |
| `p`       | Imenuje izlaz, npr. `smesan_klip`.               |
| `Enter`   | Renderuje ga.                                    |
| `r-q`     | Prikazuje red renderovanja.                      |

To je to, klip je u `~/Videos/tachytome/smesan_klip.mkv`.

> [!NOTE]
> `trash_source=yes` je podrazumevano, izvor ide u smeće kad se njegovi renderi završe i pređete na drugu datoteku, ili ugasite mpv.<br>
> Tako ja prolazim kroz 1TB klipova, isključite to u podešavanjima ili u meniju sa `t` ako to niste vi.

## Kako meni radi <a id="how-the-menu-works"></a>

- Svaki taster živi u Tachytome meniju, pa se ništa ne sudara sa mpv-ovim tasterima.
- `s-i` znači `s` pa `i`, Esc izlazi iz napola otkucanog tastera ili podmenija.
- Naslov pokazuje gde ste, npr. `< Tac/Video >`.
- Svaki ekran na dnu navodi svoje tastere.
- Izmene iz menija, kao kvalitet ili enkoder, traju samo do kraja sesije.<br>
  Učitaj trenutno u [Uređivaču konfiguracije](settings.md#config-editor) ih čuva.

Sledeće: ceo [Meni](menu.md), [Idi na](go-to.md) i [Putanja](path.md).
