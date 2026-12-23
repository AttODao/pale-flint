---
trigger: glob
globs: "helpers/**, nix/**, flake.nix"
---

# Helpers & Nix Packaging Rules (`helpers/**`, `nix/**`, `flake.nix`)

- **Runtime helpers (`helpers/`)**: Keep scripts executable (`0755`) and installed as `pale-flint-<name>`. Bash helpers use `#!/usr/bin/env bash`; Python helpers (`caldav-fetch`, `droidloom-uninstall`, `files-*`, `pick-wallpaper`, `sysmon-*`) use `#!/usr/bin/env python3` and stay stdlib-only.
- **Secrets & transport**: Never store tokens or passwords in config/state JSON or `/nix/store`. `helpers/caldav-fetch` enforces HTTPS for non-loopback URLs and reads `passwordFile` at runtime; `helpers/files-sync` reads credentials via `secret-tool`, writes state atomically with mode `0600`, and refuses `http://` unless explicitly allowed.
- **No silent fake success**: Helpers that talk to optional external daemons must fail loudly with non-zero exit when the socket/protocol fails (e.g., `helpers/droidloom-uninstall`), except intentional graceful skips like `helpers/osk-focus-watch` exiting `0` when neither `fcitx5` nor `ibus` is present.
- **`pale-flint-files-sync` packaging split**: `nix/package.nix` installs `pale-flint-files-sync` as a thin wrapper around `pale-flintd files-sync "$@"`, while `helpers/files-sync` remains in the tree for `Makefile` / compatibility. Keep CLI flags and state schema aligned across both.
- **Packaging invariants (`nix/package.nix`)**:
  - Assert `quickshell >= 0.3.2` (or `0-unstable`).
  - Keep `src` filter updated if adding top-level runtime directories (currently `shell`, `bin`, `cmd`, `helpers`, `LICENSE`, `README.md`; `daemon/` and `apps/` have separate `lib.cleanSource` derivations).
  - Wrap Quickshell and app host launchers with `QML_XHR_ALLOW_FILE_READ=1`, `QML_XHR_ALLOW_FILE_WRITE=1`, bundled `fonts.conf`, and `PALE_FLINT_ORIG_FONTCONFIG_*` preservation.
  - Add every external binary used by a helper to its `mkHelper` `path` list (or `extraWrapArgs` / `suffixOutBin`) and keep `Makefile` install/uninstall targets aligned when adding helpers, desktop entries, or icons.
- **Modules & greeter**:
  - `nix/hm/hyprland.nix` emits both `hyprland.conf` and `hyprland.lua` (`hyprland.format` defaults to `"both"`); keep `nix/greeter-package.nix` Lua/conf output in sync too.
  - `nix/greeter-module.nix` keeps `systemd.services.greetd.restartIfChanged = false`, writes `/etc/pale-flint/greeter.json`, and exports `PALE_FLINT_GREETER_*` env vars.
- **Verification**: Format with `nixfmt` (`flake.nix` `checks.format` checks all `*.nix` files, whereas `devenv.nix` `fmt-check` uses `-maxdepth 3`). Add/update assertions in `nix/checks.nix` and run `nix flake check -L --option max-jobs 1 --option cores 2` plus `nix eval --raw .#packages.aarch64-linux.{default,greeter,session}.drvPath`. Run helper Python suites directly via `python3 tests/python/test_*.py -v` when iterating.
