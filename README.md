# pale-flint

A unified, touch-first Wayland desktop shell and `greetd` login greeter built on **Quickshell 0.3.2** (Qt 6 / QML), designed for tablets, laptops, and multi-monitor desktops.

## Design System

`pale-flint` uses the **Architectural Mineral** dark-only design language: solid matte Flint surfaces (`#1E2125` base / `#25292E` plate / `#141619` recessed well), crisp 45° chamfered plates rendered via `QtQuick.Shapes`, Pale Chalk active inlays (`#E6E5E0` with `#181A1D` ink), single-pixel hairlines, and surgical Warm Spark Amber focus/status notches (`#E0A35C`). Original colored app icons are preserved inside chamfered frames, `futaba` OSK colors sync automatically, and light-mode UI toggles are omitted (`architectural-mineral` is dark-only; legacy `monochrome` / `monochrome-indigo` and `everforest` presets remain available via Nix/JSON configuration).

- **Adaptive profiles**: `tablet`, `laptop`, and `desktop`, with hardware keyboard/pointer convergence auto-switch.
- **Touch-first**: ≥48 logical px touch targets on tablet, scrim/swipe/timer overlay dismissal (never pointer-hover auto-hide), maximized-by-default tablet windows, and toggleable 52 px exclusive 3-button navigation bar.
- **Compositor abstraction**: `CompositorAdapter` (`HyprlandAdapter` + deterministic `MockAdapter` for offscreen tests).
- **Full Nix configurability**: Typed Home Manager (`programs.pale-flint`) and NixOS (`services.pale-flint`, `services.pale-flint-greeter`) modules.

## Packages & Flake Outputs

| Output | Description |
|---|---|
| `packages.<sys>.default` | Wrapped `pale-flint` shell, `pale-flint-ctl`, and all Nix-wrapped runtime helpers (`caldav-fetch`, `clipboard-daemon`, `droidloom-uninstall`, `recorder-run`, `screenshot-run`, `sensor-watch`, etc.). |
| `packages.<sys>.greeter` | Minimal Hyprland-hosted `pale-flint-greeter` launcher for `greetd` with multi-monitor output selection, scale, cursor, touch, and clean exit on `Greetd.launch()`. |
| `packages.<sys>.session` | Wayland session entry `share/wayland-sessions/pale-flint.desktop` (`Name=Hyprland (pale-flint)`) with `passthru.providedSessions = [ "pale-flint" ]`. |
| `homeManagerModules.default` | Full typed `programs.pale-flint` module generating `~/.config/pale-flint/config.json`, custom palettes, systemd user unit, and optional `~/.config/pale-flint/hyprland.lua`. |
| `nixosModules.default` | `services.pale-flint` system module registering the Wayland session, optional `gpu-screen-recorder`, and IIO accelerometer sensors. |
| `nixosModules.greeter` | `services.pale-flint-greeter` module configuring `services.greetd` (`restartIfChanged = false`), `/etc/pale-flint/greeter.json`, and persistent greeter state. |

## NixOS Configuration Example

```nix
{ inputs, pkgs, ... }:
{
  imports = [
    inputs.pale-flint.nixosModules.default
    inputs.pale-flint.nixosModules.greeter
  ];

  services.pale-flint = {
    enable = true;
    session.enable = true;            # Registers "Hyprland (pale-flint)" in displayManager.sessionPackages
    screenRecorder.enableGsr = true;  # Optional: enables programs.gpu-screen-recorder
    sensors.enable = false;           # Set true on tablet for IIO auto-rotation
  };

  services.pale-flint-greeter = {
    enable = true;
    profile = "desktop";              # "tablet" | "desktop" | "laptop"
    output = "DP-1";                  # Primary monitor for greeter card (null = first output)
    defaultUser = "alice";
    defaultSession = "Hyprland (pale-flint)";
    theme = {
      palette = "architectural-mineral"; # Default dark-only palette (monochrome-indigo / everforest also supported)
      mode = "dark";
    };
    cursor = {
      theme = "Adwaita";
      size = 24;
    };
  };
}
```

## Home Manager Configuration Example (Tablet + Maximized Windows)

```nix
{ inputs, ... }:
{
  imports = [
    inputs.pale-flint.homeManagerModules.default
  ];

  programs.pale-flint = {
    enable = true;
    systemd.enable = true;
    profile = "tablet";

    convergence = {
      autoSwitch = true;
      keepTabletGestures = true;
    };

    theme = {
      palette = "architectural-mineral"; # Dark-only default; syncs futaba OSK colors
      mode = "dark";
      style = "soft-glass";
      blur = false;                   # Recommended on Turnip GPU tablets
      syncFutaba = true;
    };

    wallpaper.mode = "builtin";       # Use "external" to coexist with external wallpaper daemons

    tablet = {
      defaultWindowMode = "maximized";
      navBarMode = "gesture";         # "gesture" or "buttons" (52px exclusive 3-button nav bar)
      autoRotate = true;
      homeWidgets = [ "clock" "calendar" "mpris" ];
      homeGrid = {
        columnsLandscape = 6;
        columnsPortrait = 4;
      };
      droidloom = {
        enabled = true;
        unitName = "droidloom.service";
        showAndroidBadge = true;
      };
    };

    idle = {
      lockAfterSec = 600;
      screenOffAfterSec = 660;
      suspendAfterSec = null;
    };

    lockScreen = {
      pamService = "pale-flint"; # Registered by services.pale-flint; override to "login" for custom login-pin
      keypadMode = "auto";       # Defaults to password; set enablePinPad = true for tablet PIN pad
    };

    nightlight = {
      enabled = false;
      dayTemp = 6500;
      nightTemp = 4500;
      disableOnHdr = true;
    };

    integrations = {
      attosJobs = {
        enable = true;
        statusFile = "/run/attos-jobs/status.json";
        loginGraceSec = 20;
      };
      tailscale.enable = true;
      systemdUnits.enable = true;
      caldav.accounts.personal = {
        name = "Personal";
        color = "#211E55";
        serverUrl = "https://cal.example.com/user/";
        username = "user";
        calendars = [ "main" ];
        passwordFile = "/run/secrets/caldav-password"; # Runtime path only; never copied to /nix/store
      };
      screenRecorder = {
        enable = true;
        source = "focused";
        codec = "hevc";
      };
    };

    # Generates ~/.config/pale-flint/hyprland.lua with keybinds, hyprgrass gestures,
    # and the tablet default-maximized window rule.
    hyprland.enable = true;

    # Arbitrary extra settings deep-merged into ~/.config/pale-flint/config.json
    extraSettings = { };
  };
}
```

## Architecture

```text
shell/
├── shell.qml          # User session ShellRoot
├── greeter.qml        # Standalone greetd login greeter ShellRoot
├── core/              # Config, Profile, Theme, ThemePalettes.js, ThemeTokens.js, MotionTokens.js, ChamferGeometry.js, BarLayoutModel.js, DockReorderModel.js, HomeDrawerModel.js, FutabaSync, Geometry.js, IpcRouter, SessionDiscovery.js, ...
├── compositor/        # CompositorAdapter, HyprlandAdapter, MockAdapter
├── components/        # ChamferSurface, RecessedWell, InlayBadge, SparklineReadout, SegmentedMeter, ChannelSlider, MediaMiniCluster, Surface, IconButton, ToggleTile, PopupScrim, AppIcon, AuthScreenScaffold, ClockHero, PinKeypad, PowerActions, UserAvatar, TouchKeyboard
├── services/          # Audio, Brightness, Mpris, Power, Notifications, Polkit, Pam, Greetd, Idle, Nightlight, AttosJobs, CalDav, Tailscale, Recorder, Screenshot, Droidloom, DockController, ...
└── surfaces/          # StatusBar, Dock, NavBar, HomeScreen, Launcher, ControlCenter, CalendarPopover, Shades, Recents, WindowSwitcher, LockScreen, GreeterView, SettingsPanel, ...
bin/
└── pale-flint-ctl     # CLI wrapper forwarding IPC commands to `qs -c pale-flint ipc call`
helpers/
├── caldav-fetch       # Runtime CalDAV fetcher (reads passwordFile, zero secret logging)
├── clipboard-daemon   # Wayland clipboard history watcher
├── droidloom-uninstall # Unix socket uninstall helper for Droidloom apps (schema unverified on live daemon)
├── recorder-run       # gpu-screen-recorder wrapper
├── screenshot-run     # grim/slurp screenshot wrapper
└── sensor-watch       # steinerd / iio-sensor-proxy orientation watcher
nix/
├── package.nix        # Wrapped quickshell + QML tree + pale-flint-ctl + helpers
├── greeter-package.nix # Minimal Hyprland-hosted greetd greeter launcher
├── session-package.nix # Wayland session desktop entry (Hyprland (pale-flint))
├── hm-module.nix      # Home Manager module (programs.pale-flint)
├── nixos-module.nix   # NixOS session module (services.pale-flint)
├── greeter-module.nix # NixOS greetd greeter module (services.pale-flint-greeter)
└── checks.nix         # Synthetic tablet/desktop/laptop module evaluation checks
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
nix build .#greeter
nix build .#session
nix eval .#packages.aarch64-linux.default.drvPath
./result/bin/pale-flint-ctl --help
```

## Documentation

- [Product Specification](docs/spec.md)
- [Architecture & Design System](docs/design.md)
- [Approved Interactive UI Mock (v6)](docs/mock/pale-flint-v6.html)
- [Historical Interactive UI Mock (v2)](docs/mock/pale-flint-v2.html)

## License

`pale-flint` is licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [LICENSE](LICENSE) for the full text.
