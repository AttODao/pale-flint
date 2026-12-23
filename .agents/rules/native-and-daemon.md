---
trigger: glob
globs: "apps/**, cmd/**, daemon/**"
---

# Native Apps, IPC CLI & Daemon Rules (`apps/**`, `cmd/**`, `daemon/**`)

- **Standalone Qt 6 app host (`apps/`)**:
  - Built with CMake >= 3.22, C++20 (`CMAKE_CXX_EXTENSIONS OFF`), Qt 6 (`Core`, `Gui`, `Quick`, `QuickControls2`, `Network`, optional `Test`), `-Wall -Wextra`, and `QTP0004 NEW`.
  - Exposes static QML module `PaleFlint.Native` (`RESOURCE_PREFIX /qt/qml`) hosting `FilesMain`, `SysmonMain`, and `SettingsMain` inside `pale-flint-apps` (`--app files|sysmon|settings`).
  - Keep `PALE_FLINT_DEFAULT_SHELL_DIR` / `PALE_FLINT_SHELL_DIR` resolution working for both Nix-wrapped installs and `Makefile` installs.
  - Tests live in `apps/tests/tst_pale_flint_native.cpp`; `nix/checks.nix` (`native-apps-tests`) configures `-DBUILD_TESTING=ON`, compiles `chamfer.frag.qsb`, sets `QT_QPA_PLATFORM=offscreen`, `PALE_FLINT_CHAMFER_FALLBACK=1`, and `PALE_FLINT_SHELL_DIR`, then runs `ctest --output-on-failure`.
- **POSIX C IPC client (`cmd/pale-flint-ctl/main.c`)**:
  - Keep `_POSIX_C_SOURCE 200809L` compliance and clean builds under `-O2 -Wall -Wextra -Werror` (no compiler warnings).
  - Respect bounded buffer limits (`MAX_PAYLOAD`, `MAX_RESP_CAP`, `MAX_ARGS`) and support `PALE_FLINT_DEFAULT_QS_PATH` / `PALE_FLINT_DEFAULT_QS_BIN` compile-time defaults.
  - When changing CLI verbs or IPC behavior, keep `bin/pale-flint-ctl` (Bash fallback for `Makefile` when `$(CC)` is absent) and `tests/test_pale_flint_ctl.py` aligned.
  - Verified by `nix/checks.nix` `wave-p2-daemon-ctl` running `python3 tests/test_pale_flint_ctl.py <path-to-pale-flint-ctl>`.
- **Go daemon (`daemon/`)**:
  - Module `git.attodao.cc/AttODao/pale-flint/daemon` (Go 1.26.0) with vendored dependencies under `daemon/vendor/`.
  - Keep `vendor/` in sync whenever `go.mod` / `go.sum` changes; `nix/package.nix` builds with `buildGoModule`, `vendorHash = null`, `env.CGO_ENABLED = 0`, `ldflags = [ "-s" "-w" ]`, and `doCheck = false`.
  - `Makefile` builds with `(cd daemon && CGO_ENABLED=0 go build -mod=vendor -ldflags='-s -w' -o ... ./cmd/pale-flintd)`.
  - Uses NDJSON request/response/event framing over Unix socket (`PALE_FLINTD_SOCK` or `$XDG_RUNTIME_DIR/pale-flintd.sock`) in `daemon/internal/server/server.go`, and preserves the `pale-flintd files-sync [--once] ...` CLI entrypoint.
  - Systemd user unit settings asserted in `nix/checks.nix` (`wave-p2-daemon-ctl`, `wave-f2-files-remote-sync`): `PartOf = graphical-session.target`, `Before = pale-flint.service`, `After = network-online.target`, `GOMEMLIMIT=32MiB`, `GOGC=150`, `Restart = on-failure`.
  - Package unit tests (`*_test.go`) reside alongside code under `daemon/internal/*/`.
