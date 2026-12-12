# Contributing

If you are interested in contributing, feel free to just open a PR.<br>
The only thing I ask you to do is follow the [commit naming convention](https://www.conventionalcommits.org/en/v1.0.0/).<br>
AI is allowed as long as you fully review, understand and, most importantly, test the code.

Releases bump the version in [`src/version.lua`](../src/version.lua).<br>
A release that breaks old configs or files adds a handler to [`src/migrations`](../src/migrations), named after the version, e.g. `3_0_0.lua`, and listed in [`src/migrate.lua`](../src/migrate.lua).<br>
A handler has `detect` for installs without a version file, `prepare` for silent moves on start, and `plan`, `apply` and `skip` for changes the user decides on.<br>
Keep a copy of the previous version's builtin files in `src/migrations/<version>/` when the handler needs to tell user changes from defaults.
