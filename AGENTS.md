# pale-flint

Touch-first Wayland desktop shell and `greetd` login greeter built on Quickshell >= 0.3.2 (Qt 6 / QML), paired with a Go daemon (`pale-flintd`), a C++20/Qt 6 standalone app host (`pale-flint-apps`), and a POSIX C IPC client (`pale-flint-ctl`). Targets `x86_64-linux` and `aarch64-linux` (`GPL-3.0-or-later`).

## Repository Map
- `shell/`: QML entrypoints (`shell.qml`, `greeter.qml`, `lock.qml`, `files.qml`, `sysmon.qml`), `core/` (pure-JS models, `Config`, `Profile`, `Theme`, `Strings.js`, `IpcRouter`), `compositor/` (`HyprlandAdapter`, `MockAdapter`), `components/`, `services/`, `surfaces/`, `data/`, `assets/`.
- `apps/`: C++20 / CMake / Qt 6 Quick standalone host (`pale-flint-apps`: Files, Sysmon, Settings, Clock & Calendar) and `apps/tests/tst_pale_flint_native.cpp`.
- `daemon/`: Go 1.26 `pale-flintd` (`cmd/pale-flintd`, `internal/*`, vendored deps in `daemon/vendor/`).
- `cmd/pale-flint-ctl/main.c`: POSIX C Unix-socket IPC client (`bin/pale-flint-ctl` is the Bash fallback used by `Makefile` when `$(CC)` is absent).
- `helpers/`: 20 Bash and Python 3 runtime helpers installed as `pale-flint-<name>`.
- `nix/`: `package.nix`, `greeter-package.nix`, `session-package.nix`, `hm-module.nix` (+ `hm/{options-core,options-surfaces,hyprland}.nix`), `nixos-module.nix`, `greeter-module.nix`, `checks.nix`.
- `tests/`: `qml/` (offscreen `tst_*.qml` + `stubs/Quickshell/`), `python/` (`test_files_fs_archive.py`, `test_files_remote_opencloud.py`, `test_sysmon_helpers.py`), `test_pale_flint_ctl.py`, `fixtures/`, `headless/` (`capture.sh`, `hyprland-smoke.sh`, `run-hyprland-suite.sh`, `visual-diff.sh`, `check-layout.py`).
- `docs/`: `spec.md`, `design.md`, `mock/pale-flint-v6.html` (approved visual reference; `pale-flint-v2.html` is historical).

## Verified Commands
- `devenv shell -- check`: runs `fmt-check` (`nixfmt --check` up to depth 3), `lint` (`qmllint`), and `test` (compiles `chamfer.frag.qsb`, runs `qmltestrunner`). Individual scripts in `devenv.nix`: `fmt`, `fmt-check`, `lint`, `shaders`, `test`, `shots`, `test-hyprland`, `test-visual`.
- `nix flake check -L --option max-jobs 1 --option cores 2`: CI gate (`.forgejo/workflows/ci.yml`); runs `format` (all `*.nix`), `qml-lint`, `qml-tests`, `module-eval-*`, helper Python tests, `wave-p2-daemon-ctl`, and `native-apps-tests`.
- `nix build .#default` / `.#greeter` / `.#session`: build packages (`nix eval --raw .#packages.aarch64-linux.{default,greeter,session}.drvPath` verifies `aarch64-linux` evaluation).
- `make install PREFIX=/usr/local` (optional `DESTDIR=...`) / `make uninstall PREFIX=/usr/local`: non-Nix install.
- Headless UI harnesses:
  - `bash tests/headless/capture.sh [output.png]` (headless `sway` + `PALE_FLINT_COMPOSITOR=mock`)
  - `bash tests/headless/hyprland-smoke.sh [output.png]` (real headless Hyprland IPC smoke test)
  - `bash tests/headless/run-hyprland-suite.sh [--strict-layout] [--skip-matrix] [--baseline <dir>] [--out-dir <dir>] [--pkg-dir <dir>]` — **must run on `attodesk`** (e.g., `offload run -- bash tests/headless/run-hyprland-suite.sh`).

## Repo-Wide Invariants
- Never mutate declarative `~/.config/pale-flint/config.json` from runtime UI code; ephemeral toggles persist only to `~/.local/state/pale-flint/state.json`. Entrypoints honor `PALE_FLINT_CONFIG` and `PALE_FLINT_STATE`.
- `shell/components/shaders/chamfer.frag.qsb` is generated and gitignored (`*.qsb`); do not commit it.
- Any feature or behavioral change in `shell/`, `helpers/`, `nix/`, `apps/`, `daemon/`, or `cmd/` MUST update `docs/spec.md` and `docs/design.md` in the same change so documentation stays synchronized with current implementation. Note that `README.md` predates `daemon/`, `apps/`, and the C `pale-flint-ctl`; trust source files and `nix/package.nix`.
- `services.pale-flint-greeter` sets `systemd.services.greetd.restartIfChanged = false`; greeter/session/PAM changes require logout/login or reboot to take effect.
- Scoped subsystem rules live in `.agents/rules/qml-shell.md`, `.agents/rules/helpers-and-nix.md`, and `.agents/rules/native-and-daemon.md`.
