# Prevodi

Tachytome govori engleski (`en`), srpski na ćirilici (`sr`) ili latinici (`sr-Latn`) i ruski (`ru`).<br>
`language=auto`, podrazumevano, prati sistem pri svakom pokretanju, sve ostalo nameće taj jezik.

| Sistem     | Čita                                                                       |
|------------|----------------------------------------------------------------------------|
| Linux, BSD | `LC_ALL`, `LC_MESSAGES`, `LANG`, tim redom.                                |
| macOS      | Isto iz terminala, inače `defaults read -g AppleLanguages`.                |
| Windows    | `(Get-UICulture).Name` iz PowerShell-a, interfejs se prebaci kad odgovori. |

- `sr_RS.UTF-8` proba `sr-RS`, pa `sr`, `sr_RS@latin` ili `sr-Latn-RS` stižu do `sr-Latn`.
- Ako ništa ne odgovara, ostaje engleski.
- Meni pokazuje šta je našao, npr. `auto (Српски)`.

## Režim prevođenja <a id="translation-mode"></a>

Lak način za prevođenje.<br>
Uključite ga u [Podešavanjima](settings.md), pa `Ctrl+t` na bilo kom ekranu prikazuje njegove tekstove, engleski levo, vaš desno.

| Taster  | Radi                                                            |
|---------|-----------------------------------------------------------------|
| `Enter` | Menja prevod, prazno ga uklanja.                                |
| `e`     | Izvozi ceo jezik u `lang/export/<kod>.lua`, da mi ga pošaljete. |

- Izmene idu u `language` koji ste postavili, u `mpv/script-opts/tachytome/lang/`, tekstovi paketa u `lang/` paketa.
- Prevod kome nedostaje `{placeholder}` iz engleskog je označen.
- Nov jezik? Prvo postavite `language` na njegov kod, npr. `e` u njegovoj listi upisuje `de`.

## Jezičke datoteke <a id="language-files"></a>

Ili ručno, kopirajte [`lang/en.lua`](../../lang/en.lua) u `mpv/script-opts/tachytome/lang/<kod>.lua`:
```lua
return {
    menu_mark_in     = "Označi početak",
    submenu_settings = "Podešavanja",
    value_set        = "{label}: {value}"
}
```

| Ključ                      | Je                                                                            |
|----------------------------|-------------------------------------------------------------------------------|
| `language_name`            | Ime jezika na samom jeziku, vidi se u listi Jezik, npr. `Srpski (latinica)`.  |
| `menu_<akcija>`            | Stavka menija, i naslov onoga što otvara i njegovih obaveštenja.              |
| `submenu_<ime>`            | Podmeni, bez njega njegovo ime sa velikim slovom, `my_stuff` je `My stuff`.   |
| `key_hint`, `key_<akcija>` | Tasteri na dnu, npr. `{keys} {action}`.                                       |
| `opt_<opcija>`             | `name` i `values` opcije, npr. `opt_font_size = { name = "Veličina fonta" }`. |
| `section_<grupa>`          | Grupa opcija, npr. `section_input_cursor`.                                    |

- Ključevi koji nedostaju se uzimaju iz engleskog, delimičan prevod je u redu.
- `{placeholder}`-e ostavite kakvi jesu, redosled može da im se menja.
- `values` menjaju samo prikaz, konfiguracije čuvaju englesku vrednost.
- Vaše datoteke dopunjuju i menjaju Tachytome-ove, ažuriranja ih ne diraju.
- Reči i imena iz lanaca se ne prevode, `mix`, `all`, `Mix`, `Combined`, pa lanci rade na svakom jeziku.
- Opisi opcija dolaze sa strane [Opcije](options.md) wikija vašeg jezika, `wiki/<kod>/options.md`, vidi [Doprinos](contributing.md#translations).
- Preseti, efekti i meniji se takođe prevode, sa `@ključ`, vidi [Opisi](preset-manager.md#descriptions) i [Meniji](menus.md#writing-menus).
