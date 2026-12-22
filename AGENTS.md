# AGENTS.md

Rules for any coding agent working on Tachytome. Read all of it before you start, every rule here came from a real mistake.

## What Tachytome is

A keyboard driven video cutter that runs inside mpv, written in Lua (LuaJIT, mpv's Lua 5.1 API).
You mark in and out, press Enter, and ffmpeg renders the cut in the background through a render queue.

- Every key lives in the Tachytome menu, opened with `t`, defined by `.menu` files.
- Options come from the builtin `tachytome.conf`, then the user's configs in `mpv/script-opts/tachytome/`, in the order of `configs=` in its `tachytome.conf`, `user.conf` last unless listed.
- UI strings are in `lang/<code>.lua`, option descriptions in `wiki/<code>/options.md`.
- Docs are the wiki in `wiki/<code>/`, the README is only a landing page.
- It must keep working as a plain `git clone` or release archive: no build step, no required internet, the only generated files are the Cyrillic `sr` ones, committed.

## Repo map

| Path                                             | What                                                                                    |
|--------------------------------------------------|-----------------------------------------------------------------------------------------|
| `main.lua`                                       | Entry point, global key bindings, lazy loads `src/`.                                    |
| `src/*.lua`                                      | Logic modules, one concern each, e.g. `tracks.lua`, `ffmpeg.lua`.                       |
| `src/ui_*.lua`                                   | Screens: lists, editors, dialogs.                                                       |
| `src/migrations/`                                | Config migrations per release, e.g. `3_0_0.lua`.                                        |
| `src/docs.lua`                                   | Reads option descriptions from `wiki/<code>/options.md`.                                |
| `src/help.lua`                                   | `?` help mode, which wiki page each screen and action opens.                            |
| `tachytome.conf`                                 | Builtin config, every option and its default, grouped by `## ` headers.                 |
| `lang/en.lua`, `lang/sr-Latn.lua`, `lang/ru.lua` | UI strings, English is the fallback, `lang/sr.lua` is generated.                        |
| `menus/`                                         | Builtin menus, `default` and `simple`.                                                  |
| `packs/tachytome/`                               | Effects and presets that ship with Tachytome, installed as a pack.                      |
| `presets/`                                       | Builtin `P` presets, e.g. `sharing.conf`.                                               |
| `wiki/en/`, `wiki/sr-Latn/`, `wiki/ru/`          | The docs, `index.md` first, headings keep the English anchors, `wiki/sr/` is generated. |
| `tools/transliterate.sh`                         | Writes Cyrillic `sr` from `sr-Latn`, run it after changing Serbian.                     |
| `tests/`                                         | `test_*.lua` against a stubbed `mp`, `snapshots/` for screens.                          |
| `script-opts/tachytome/`                         | The maintainer's own config, tracked on purpose. Don't touch it.                        |
| `install.sh`, `install.ps1`                      | The installers.                                                                         |
| `TODO.md`                                        | What to do next, in order.                                                              |

## Workflow

1. **One TODO item at a time.** Do exactly one item from `TODO.md`, then stop and report. Don't start the next one, even a small one, unless told to.
2. **Ask instead of guessing.** If the request is unclear, has a trade-off, or you'd need to add something nobody asked for (a menu item, an option, a fallback, a prompt), stop and ask. Say what you'd do and why.
3. **Read before you write.** Read the files you change and their neighbors first, and copy how they do things.
4. **Look things up.** Don't guess mpv, ffmpeg or Lua APIs, check the docs for the version in use.
5. **Commit each working step** on `master`. Never push.
6. **Run the tests before every commit**, they must all pass.
7. **Finish with the checklist below.**

### Commits

`<type>: <what the user gets, in one plain sentence>`, types are `feat`, `fix`, `docs`, `test`, `refactor`, `style`.

```
feat: the installer offers wl-clipboard or xclip on Linux when neither is there
fix: ESC closes the main menu again
```

Describe behavior, not code, lowercase after the colon. End with the co-author line your tool requires, if any.

### Before you say you're done

- [ ] `luajit tests/run.lua` passes, new pure logic has tests.
- [ ] New UI strings are in **every** `lang/*.lua`, `en.lua`, `sr-Latn.lua` and `ru.lua`, then `tools/transliterate.sh`.
- [ ] New or changed options are in `tachytome.conf` and in **every** `wiki/*/options.md`.
- [ ] The wiki page for the feature in `wiki/en/` says what changed, in one short line or table row.
- [ ] A new action has a row in the Actions table of `wiki/en/menus.md`, a new screen its page in `screens` of `src/help.lua`.
- [ ] The README only changes if its features list or quickstart is now wrong.
- [ ] Anything that changes behavior shipped in 2.0.0 is handled in `src/migrations/3_0_0.lua`.
- [ ] Committed, not pushed.

## Code style

- 4 spaces, never tabs.
- Align `=` in every block of consecutive assignments and in table constructors, re-align the whole block when you add a longer key:
  ```lua
  local lang     = require 'src.lang'
  local docs     = require 'src.docs'
  local encoders = require 'src.encoders'
  ```
- Modules are `local M = {}`, `function M.fn()` for public, `local function fn()` for private, `return M` at the end.
- `snake_case`, double quotes, `require 'x'` without parentheses.
- No comments in code.
- Keep functions small, reuse existing helpers before writing new ones, e.g. `fmt.text_len` for UTF-8 length, `notify.show`, `ui_choice.show`.

## UI rules

| Rule                            | Do                                                                                                                                                                              | Don't                                                                           |
|---------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------|
| Keys follow a convention        | Use vim, readline or a clear mnemonic: `d` delete, `e` edit, `j`/`k` move, `Ctrl+u` clear. Name the convention when you report.                                                 | Pick a key because it's free.                                                   |
| Enter acts on the row           | Enter edits or toggles the row under the cursor. It only confirms in inputs, dialogs and pickers.                                                                               | Make Enter close a list or send you back.                                       |
| Esc is labeled                  | Esc may keep changes in lists and cancel in editors, the key hints must say which.                                                                                              | Leave Esc's meaning unclear.                                                    |
| Confirm, no undo                | Destructive actions ask first.                                                                                                                                                  | Add timed undo windows.                                                         |
| Dialogs                         | Choices right under the question, then one detail per line, scrollable, choices are numbered, `y`/Enter pick the first, `n`/Esc the cancel one (`ui_choice.show` with `lines`). | Join details into one long line or cut them off with "and N more".              |
| Lossy changes                   | Anything dropped or re-encoded to fit a container is listed in **one** dialog before queueing.                                                                                  | Do it silently or ask several times.                                            |
| No silent no-ops                | A key with nothing to do says so on the OSD: `notify.show(msg, true)`.                                                                                                          | Return silently. `notify.show(msg)` without `true` only prints to the terminal. |
| Lean menus                      | New settings are options in `tachytome.conf`, edited in the Config Editor.                                                                                                      | Add root menu items, Settings submenus or duplicate keys without asking.        |
| Main menu shows no config state | Changed, unsaved and overridden markers only in Settings and the Config Editor.                                                                                                 | Mark changed values in the main menu.                                           |
| Editors stay out of the way     | Add things with defaults and save right away, optional fields are rows you pick.                                                                                                | Chain prompts, e.g. name, then file, then description.                          |
| Lists match lists               | A list "like X" copies X's keys: toggles, reordering, reversible changes.                                                                                                       | Build a simpler apply-once version.                                             |
| Temporary modes                 | A mode you turn on for a while is a session toggle row in Settings, like Translation Mode.                                                                                      | Make it an option.                                                              |
| Key hints                       | Short, other screens on their own hint line.                                                                                                                                    | Cram more keys into one line.                                                   |

## Writing rules

- **UI text** (hints, tips, messages, config comments): as short as possible, obvious at a glance, little to translate. Keep facts that change what you'd pick, move the rest to the wiki.
- **Option names** follow the key: `resolution_enabled` is "Resolution Enabled", dropping a prefix the group already says is fine, `screenshot_jpeg_quality` is "JPEG Quality". Booleans show `on_text`/`off_text`, never a translated yes/no.
- **Option descriptions** are rows in `wiki/<code>/options.md`: ``| `key` | Description | Type | Default |``. `<br>` starts a new line, `` `value` text `` lines become an aligned value list, a code block tagged with the key (```` ```resolution ````) goes under its first line. The Config Editor shows exactly this, so keep it short.
- **Wiki pages** look like the Hyprland wiki: a line or two on what it is and which key opens it, then key tables, then syntax. Tables aligned, short lines, no marketing words ("powerful", "seamless"). Never remove the ☦ dedication at the bottom of `wiki/en/index.md` and the README.
- **README** is user facing only, never implementation details. One short line per thing.
- **Serbian** is written in Latin (`sr-Latn.lua`, `wiki/sr-Latn/`), never edit the generated Cyrillic `sr`. It uses the words Serbs actually say, e.g. "klipbord", not "međuspremnik". Check `sr-Latn.lua` for the established term first.

## Decisions not to revisit

- Defaults favor quality and saving space: AV1 preset 4, `trash_source=yes`, high audio bitrate. Don't propose trading them for speed or "safety".
- Only generic mpv mechanisms: `http-header-fields`, user agent, referrer, `appending://`, `force-media-title`, `script-opts`. Apps embedding mpv (e.g. the maintainer's zeux) get no special cases, app-side fixes are reported, not built.
- Headers mpv sends are never saved, only a request to the daemon holds them until it's read, in a folder only the user can open.
- No code generation, no build step, docs work offline. Cyrillic Serbian is converted by `tools/transliterate.sh` and committed.
- The next release is 3.0.0. Only behavior from the 2.0.0 release needs migrating, things added since on `master` change freely, pure look changes need no migration.
- Menus stay "menus" in `.menu` files, builtin menus are copied, never edited by users.
- Deleting the last preset of a file deletes the file, comments included. That's on the user.
- No new renders from a file a queued render is going to overwrite, their marks would be for the old one.

## Testing

```sh
luajit tests/run.lua          # all tests
luajit tests/run.lua tracks   # files matching "tracks"
UPDATE=1 luajit tests/run.lua # rewrite tests/snapshots after an intended screen change
```

Check a snapshot diff before updating it, an unexpected one is a bug.

### Live mpv tests

Only when tests can't show it.
- Never run `mpv --no-config` from the repo root, `~~` then writes into the repo.
- Use a scratch `--config-dir` with the scripts symlinked, and `XDG_STATE_HOME=<scratch>` so stats and queues stay out of the real state dir.
- Give test renders a scratch output path and delete them after, the maintainer's `output_dir` still loads.
- `--vo=null --ao=null` unless you need to see the OSD, `--mute=yes` always.
- On the maintainer's Hyprland machine, windows go to workspace 9: `hyprctl eval "hl.exec_cmd('<cmd>', { workspace = '9 silent' })"`. mpv may stall there after a stats screen, that's the hidden workspace, not a bug.
- Wait for ffmpeg with `pgrep -x ffmpeg`, `pgrep -f` matches your own shell.

## Environment

- The working directory is the repo root, don't `cd` in commands.
- Temporary files go in your scratch dir, not the repo.
