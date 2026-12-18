# pale-flint

A unified, touch-first Wayland desktop shell and `greetd` login greeter built on **Quickshell 0.3.2** (Qt 6 / QML), designed for tablets, laptops, and multi-monitor desktops.

## Design System

`pale-flint` pairs **pure neutral monochrome surfaces** (`#0E0E10` / `#18181B` / `#222226` dark; `#ECECF0` / `#FAFAFC` / `#EDEDF1` light) with a deep indigo accent (**`#211E55`**), drawing visual grammar from GNOME 48 (Adwaita), Android 15 Material 3 / Pixel Tablet, and iPadOS / macOS.

- **Adaptive profiles**: `tablet`, `laptop`, and `desktop`, with hardware keyboard/pointer convergence auto-switch.
- **Touch-first**: ≥48 logical px touch targets on tablet, scrim/swipe/timer overlay dismissal (never pointer-hover auto-hide), maximized-by-default tablet windows, and toggleable 52 px exclusive 3-button navigation bar.
- **Compositor abstraction**: `CompositorAdapter` (`HyprlandAdapter` + deterministic `MockAdapter` for offscreen tests).
- **Full Nix configurability**: Typed Home Manager (`programs.pale-flint`) and NixOS (`services.pale-flint`, `services.pale-flint-greeter`) modules.

## Architecture

```text
shell/
├── shell.qml          # User session ShellRoot
├── core/              # Config, Profile, Theme, ThemePalettes.js, FutabaSync, Geometry.js, IpcRouter
├── compositor/        # CompositorAdapter, HyprlandAdapter, MockAdapter
└── components/        # Surface, IconButton, PillSlider, ToggleTile, PopupScrim, AppIcon
bin/
└── pale-flint-ctl     # CLI wrapper forwarding IPC commands to `qs -c pale-flint ipc call`
nix/
├── package.nix        # Wrapped quickshell + QML tree + pale-flint-ctl
├── hm-module.nix      # Home Manager module (programs.pale-flint)
├── nixos-module.nix   # NixOS session module (services.pale-flint)
└── greeter-module.nix # NixOS greetd greeter module (services.pale-flint-greeter)
tests/
├── fixtures/          # Deterministic compositor/state fixtures
├── qml/               # Qt Quick unit tests (qmltestrunner)
└── headless/          # Headless Hyprland (Aquamarine) screenshot capture harness
```

## Development

Using `devenv`:

```bash
devenv shell
fmt-check   # nixfmt --check
lint        # qmllint across shell/
test        # QT_QPA_PLATFORM=offscreen qmltestrunner
check       # fmt-check + lint + test
```

Using Nix flakes directly:

```bash
nix flake check
nix build .#default
./result/bin/pale-flint-ctl --help
```

## Documentation

- [Product Specification](docs/spec.md)
- [Architecture & Design System](docs/design.md)
- [Approved Interactive UI Mock (v2)](docs/mock/pale-flint-v2.html)

## License

`pale-flint` is licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [LICENSE](LICENSE) for the full text.
