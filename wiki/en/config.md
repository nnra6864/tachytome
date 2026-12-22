# Config

Everything lives in `mpv/script-opts/tachytome/`:

| File                      | Holds                                                       |
|---------------------------|-------------------------------------------------------------|
| `user.conf`               | Your options, made empty on the first start.                |
| `*.conf`                  | More [configs](#configs), e.g. `work.conf`.                 |
| `tachytome.conf`          | Internal options such as config load order.                 |
| `*.res`, `*.trk`, `*.eff` | Your [presets and effects](preset-manager.md#preset-files). |
| `*.menu`                  | Your [menus](menus.md).                                     |
| `packs/`                  | [Packs](packs.md).                                          |
| `lang/`                   | Your [translations](translations.md).                       |

Put only what you want to change in `user.conf`, the rest comes from the [builtin config](../../tachytome.conf):
```
quality=40
container=mp4
output_dir=~/Clips
```

The easy way is the [Config Editor](settings.md#config-editor), `s-s` in the menu then Enter on a config, it describes every option and shows changes live.<br>
Every option is also in [Options](options.md).<br>
Linked files, e.g. from a dotfiles repo, stay links when Tachytome saves them, except on Windows.

## Mistakes

Mistakes in any config, menu or preset file, like an unknown option or a bad value, are listed under the menu with the file and line until you fix them.<br>
A bad value keeps the previous one, the Config Editor refuses it and says why.

Opening the menu offers to remove the ones in configs, it lists every line first.<br>
Keep asks again in the next mpv, Don't ask again only when there are new ones, or after you delete `config_warnings` in the [state dir](recovery.md#state-dir).

## Configs

More `.conf` files load in the order of `configs` in `tachytome.conf`:
```
configs=work,user,!old,stream
```

- Later ones win.
- `!name` turns one off, keeping its spot.
- `user` is always loaded, last when it isn't listed.
- Files that aren't listed show up as off.
- `default` and `tachytome` are taken, names can't hold spaces, `/`, `\`, `,`, `!`, `#` or `=`, or start with `.`.
- A `configs` line inside a config is ignored with a warning.
- [Settings](settings.md) manages them and reloads.<br>
  That resets options you changed from the menu, save them with Load Current first.
- The `menu_preset`, `language` and `version` [actions](menus.md#actions) save what they switch to `user.conf`.

## Session changes

Anything changed from the menu, or with [Presets](presets.md), lasts until mpv closes.<br>
Load Current in the [Config Editor](settings.md#config-editor) writes it to a config.

## Binds

Tachytome's own keys are in the [Menu](menu.md), mpv's `input.conf` only needs the [global ones](menu.md#global-keys).
