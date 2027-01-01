# Contributing

If you are interested in contributing, feel free to just open a PR.<br>
The only thing I ask you to do is follow the [commit naming convention](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI is allowed as long as you fully review, understand and, most importantly, test the code.

## Tests

```sh
luajit tests/run.lua                      # everything
luajit tests/run.lua tracks               # files matching tracks
UPDATE=1 luajit tests/run.lua             # rewrites the snapshots
FFMPEG=1 luajit tests/run.lua ffmpeg_live # renders generated clips with your ffmpeg
```

They run against a stubbed `mp` in a temp dir, no mpv needed.<br>
mpv builds use LuaJIT, Lua 5.1 or 5.2, the code has to run on all of them.<br>
The [daemon](devices.md) has [its own repo](https://github.com/nnra6864/tachytome-cli).

## Translations

See [Translation Mode](translations.md#translation-mode), export and send it over, or open a PR with the `lang/` file.<br>
Option descriptions live in `wiki/<code>/options.md`, the Config Editor reads the Description column, `<br>` starts a line, and a code block tagged with an option, e.g. ```` ```resolution ````, goes under its first line.<br>
The rest of the wiki is in `wiki/<code>/`, headings keep the English anchor, e.g. `## Lista Trake <a id="tracks-list"></a>`, so links and `?` work.<br>
Serbian is written in Latin, `lang/sr-Latn.lua` and `wiki/sr-Latn/`, then `tools/transliterate.sh` writes the Cyrillic `sr`, a test fails until you run it.

## Dev Mode

`Ctrl+h` on any screen, or Dev Mode in [Settings](settings.md), shows everything that's hidden, until you press it again or close mpv:

- Encoders no device has.
- Menu rows hidden with [`hide`](menus.md).

For something new that hides, check `enabled` of [`src/dev.lua`](../../src/dev.lua).

## Releases

- Bump the version in [`src/version.lua`](../../src/version.lua).
- Breaking old configs or files? Add a handler to [`src/migrations`](../../src/migrations), named after the version, e.g. `3_0_0.lua`, and list it in [`src/migrate.lua`](../../src/migrate.lua).

| Handler   | Runs                                        |
|-----------|---------------------------------------------|
| `detect`  | For installs without a version file.        |
| `prepare` | Silent moves on start.                      |
| `plan`    | Lists what changes, for the user to decide. |
| `apply`   | Migrate.                                    |
| `skip`    | Skip, start fresh.                          |

`apply` and `skip` write through [`transaction.lua`](../../src/migrations/transaction.lua), it keeps the `.bak` files and undoes a migration that didn't finish, `false` from them undoes it too.

Keep the previous version's builtin files in `src/migrations/<version>/` when the handler needs to tell your changes from the defaults.
