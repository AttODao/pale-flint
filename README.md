# pale-flint

A unified, touch-first Wayland desktop shell and `greetd` login greeter built on **Quickshell >= 0.3.2** (Qt 6 / QML), designed for tablets, laptops, and multi-monitor desktops.

## Design System — Architectural Mineral

`pale-flint` uses the **Architectural Mineral** dark-only design language: solid matte Flint surfaces (`#1E2125` base / `#25292E` plate / `#141619` recessed well), crisp 45° chamfered plates rendered via `QtQuick.Shapes`, Pale Chalk active inlays (`#E6E5E0` with `#181A1D` ink), single-pixel hairlines, and surgical Warm Spark Amber focus/status notches (`#E0A35C`). Original colored app icons are preserved inside chamfered frames; legacy `monochrome` / `monochrome-indigo` and `everforest` presets remain selectable via Nix or JSON configuration.

- **Adaptive profiles**: `tablet`, `laptop`, and `desktop`, with hardware keyboard/pointer convergence auto-switching.
- **Touch-first**: ≥48 logical px touch targets on tablet, scrim/swipe/timer overlay dismissal (never hover auto-hide), maximized-by-default tablet windows, and toggleable 52 px exclusive 3-button navigation bar.
- **Standalone OSK fallback**: built-in QML `TouchKeyboard` handles `GreeterView`, `LockScreen`, and session shell text inputs (`Launcher`, `WifiDrawer`, `QuickNotePanel`, `SettingsView`, `ClipboardPanel`, `PolkitDialog`) automatically when `futaba` is not loaded (`tablet.osk.backend = "auto"`).
- **EN / JA localization**: `shell.locale = "auto" | "en" | "ja"` (`auto` inspects `LC_ALL` / `LC_MESSAGES` / `LANG`, defaulting to English) with an in-Settings switcher.
- **Clean Nix/runtime separation**: declarative `~/.config/pale-flint/config.json` is never mutated; UI toggles write to `~/.local/state/pale-flint/state.json` with per-key diffing and reset-to-Nix controls.
- **Built-in Cheat-Sheet**: press `SUPER + /` (`pale-flint-ctl panel toggle help`) to view active keybinds, gestures, and launcher prefixes.

---

## Quickstarts

### 1. Minimal Desktop Quickstart (NixOS + Home Manager)

```nix
# flake.nix inputs:
#   pale-flint.url = "github:<org>/pale-flint";
{ inputs, ... }:
{
  imports = [ inputs.pale-flint.nixosModules.default ];

  services.pale-flint = {
    enable = true;
    session.enable = true; # Registers "Hyprland (pale-flint)" in displayManager.sessionPackages
  };
}
```

```nix
# Home Manager module:
{ inputs, ... }:
{
  imports = [ inputs.pale-flint.homeManagerModules.default ];

  programs.pale-flint = {
    enable = true;
    profile = "desktop";
    hyprland = {
      enable = true;
      format = "both";   # "conf" | "lua" | "both" (default: "both")
      autoWire = false;  # Set true with format = "conf" or "both" to auto-source in HM Hyprland
    };
  };
}
```

### 2. Tablet Quickstart (Standalone — no external OSK required)

Works out-of-the-box on `x86_64-linux` and `aarch64-linux` tablets without compiling C++ plugins or installing `fcitx5`.

```nix
{ inputs, ... }:
{
  imports = [ inputs.pale-flint.homeManagerModules.default ];

  programs.pale-flint = {
    enable = true;
    profile = "tablet";
    theme.blur = false; # Recommended on mobile/Turnip GPUs

    tablet = {
      defaultWindowMode = "maximized";
      navBarMode = "gestures"; # "gestures" | "buttons"
      osk.backend = "auto";    # Uses built-in TouchKeyboard when futaba is absent
    };

    hyprland.enable = true;
  };
}
```

### 3. Tablet Quickstart with `futaba` (One-Toggle Companion Integration)

Add `futaba` as an optional flake input to get pinch-resizable split thumb typing, compositor-level `text-input-v3` `auto_show`, and live Architectural Mineral theme synchronization (`~/.config/futaba/colors.conf`, written automatically when `theme.syncFutaba = "auto"`):

```nix
# flake.nix inputs:
#   pale-flint.url = "github:<org>/pale-flint";
#   futaba.url = "github:<org>/futaba";
{ inputs, pkgs, ... }:
{
  imports = [ inputs.pale-flint.homeManagerModules.default ];

  programs.pale-flint = {
    enable = true;
    profile = "tablet";
    theme = {
      palette = "architectural-mineral";
      syncFutaba = "auto"; # bool or "auto" (writes only when futaba is loaded/configured or ~/.config/futaba exists)
    };

    tablet.osk = {
      backend = "auto"; # or "futaba"
      futabaPackage = inputs.futaba.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };

    hyprland = {
      enable = true;
      format = "both"; # Emits plugin load + blur=false, opacity=1.0, corner_style="chamfer", show_on_lock=false, edge_margin=36
    };
  };
}
```

### 4. Optional `greetd` Login Greeter (NixOS)

```nix
{ inputs, ... }:
{
  imports = [ inputs.pale-flint.nixosModules.greeter ];

  services.pale-flint-greeter = {
    enable = true;
    profile = "desktop"; # "tablet" | "desktop" | "laptop"
    # defaultUser is optional: when unset, GreeterView provides a user picker and editable username field.
    defaultSession = "Hyprland (pale-flint)";
  };
}
```

> **Note:** `greetd` uses `restartIfChanged = false`, so verify greeter, session, or PAM changes by logging out/in or rebooting.

### 5. Non-Nix Installation (`Makefile`)

For Arch, Fedora, or other Linux distributions (no compilation required):

```bash
make install PREFIX=/usr/local         # optional: DESTDIR=/tmp/stage
# Uninstall:
make uninstall PREFIX=/usr/local
```

This installs:
- `$(PREFIX)/share/pale-flint/shell/` (QML shell and greeter sources)
- `$(PREFIX)/bin/pale-flint`, `pale-flint-greeter-ui`, `pale-flint-ctl`, and `pale-flint-*` helpers
- `$(PREFIX)/share/applications/cc.attodao.PaleFlint.Settings.desktop` and matching SVG icon

Run `pale-flint` inside Hyprland (for example via `exec-once = pale-flint` in `hyprland.conf`). Edit `~/.config/pale-flint/config.json` manually for declarative settings; malformed JSON surfaces an explicit warning banner inside Settings and logs to stderr.

#### Runtime Dependencies (Non-Nix)

| Tier | Component | Arch package | Fedora package | Purpose |
|---|---|---|---|---|
| **Core** | Quickshell >= 0.3.2 | `quickshell` | `quickshell` (COPR) | Shell & greeter runtime (Qt 6 / QML) |
| **Core** | Hyprland | `hyprland` | `hyprland` | Wayland compositor (`HyprlandAdapter`) |
| **Core** | Nerd Font mono + symbols | `ttf-inconsolata-nerd` / `ttf-nerd-fonts-symbols-mono` | `jetbrains-mono-fonts-all` / Nerd Fonts | Monospace telemetry & icon glyphs |
| **Core** | Standard CLI tools | `bash`, `jq`, `curl`, `python`, `procps-ng`, `systemd` | `bash`, `jq`, `curl`, `python3`, `procps-ng`, `systemd` | Helpers, IPC discovery, logind inhibitors |
| **Optional** | `wl-clipboard` | `wl-clipboard` | `wl-clipboard` | Clipboard history daemon (`0700` state + secret MIME filter) |
| **Optional** | `networkmanager` / `bluez` | `networkmanager`, `bluez-utils` | `NetworkManager`, `bluez` | Wi-Fi & Bluetooth drawers/pairing |
| **Optional** | `wireplumber` / `pipewire` | `wireplumber`, `pipewire` | `wireplumber`, `pipewire` | Audio mixer & background muting |
| **Optional** | `brightnessctl` | `brightnessctl` | `brightnessctl` | Backlight slider & OSD |
| **Optional** | `grim` / `slurp` / `satty` | `grim`, `slurp`, `satty` (or `swappy`) | `grim`, `slurp`, `satty` (or `swappy`) | Screenshot capture & annotation |
| **Optional** | `gpu-screen-recorder` | `gpu-screen-recorder` | `gpu-screen-recorder` | Hardware screen recording |
| **Optional** | `hyprsunset` / `wlsunset` | `hyprsunset` / `wlsunset` | `hyprsunset` / `wlsunset` | Night light color temperature |
| **Optional** | `iio-sensor-proxy` | `iio-sensor-proxy` | `iio-sensor-proxy` | Tablet auto-rotation |
| **Optional** | `tailscale` | `tailscale` | `tailscale` | Tailscale status & exit-node popup |
| **Optional** | `wvkbd` / `squeekboard` | `wvkbd` / `squeekboard` | `wvkbd` / `squeekboard` | External OSK backends (alternative to `futaba`) |
| **Optional** | `fcitx5` / `ibus` | `fcitx5` / `ibus` | `fcitx5` / `ibus` | External IME focus watch (skipped if `futaba` `auto_show` is enabled) |
| **Optional** | `waydroid` | `waydroid` | `waydroid` | Android container integration (`tablet.android.provider = "waydroid"`) |
| **Optional** | CJK font | `noto-fonts-cjk` | `google-noto-sans-cjk-jp-fonts` | Japanese / CJK glyphs in UI & `ja` locale |

---

## Compatibility & Optional Feature Matrix

| Feature / Surface | Support | Notes |
|---|---|---|
| **Hyprland `< 0.57` (`hyprland.conf`)** | Full | `hyprland.format = "conf"` or `"both"` (default); optional `autoWire = true`. |
| **Hyprland `0.55+` / `0.57+` (`hyprland.lua`)** | Full | `hyprland.format = "lua"` or `"both"` (default); dual IPC auto-probed at startup. |
| **Layouts (`dwindle`, `master`, `scrolling`)** | Full | Split View commands adapt automatically to the active `general:layout`. |
| **User gaps / rounding / border** | Non-clobbering | Snapshots active decoration options before applying tablet gapless mode and restores on exit. |
| **Architectures** | `x86_64-linux`, `aarch64-linux` | Both packages and `aarch64-linux` derivations evaluated. |
| **OSK backends** | `auto`, `futaba`, `builtin`, `wvkbd`, `squeekboard` | `auto` selects `futaba` if loaded via `hyprctl plugins list -j`, otherwise built-in `TouchKeyboard` for shell inputs. |
| **`futaba` integration** | Optional companion | Native `futaba:*` dispatchers, `futaba>>visible,<0|1>` socket2 sync, `inotify` `colors.conf`, `show_on_lock = false`. |
| **`hyprgrass` touch gestures** | Optional plugin | Generated in both `.conf` and `.lua` when `tablet` profile is enabled. |
| **Android apps & badges** | Optional (Waydroid-native) | Set `tablet.android.enable = true`; `tablet.android.{multiWindows,displayPreset,displayWidth,displayHeight,autoStartOnLaunch,showAndroidBadge}` are applied through `pale-flint-android-ctl`. |
| **Shutdown hold indicators** | Generic `systemd-inhibit` / `attos-jobs` | Falls back to `org.freedesktop.login1.Manager.ListInhibitors` when `integrations.attosJobs.enable = false`. |
| **IME focus watcher** | `fcitx5`, `ibus`, or none | Skips D-Bus polling if `futaba` native `auto_show` is enabled; exits `0` cleanly when neither `fcitx5` nor `ibus` is present. |
| **CalDAV calendar** | Optional | HTTPS required for non-loopback URLs; reads `passwordFile` at runtime outside `/nix/store`. |

---

## Packages & Flake Outputs

| Output | Description |
|---|---|
| `overlays.default` | Exposes `pkgs.pale-flint`, `pkgs.pale-flint-greeter`, and `pkgs.pale-flint-session`. |
| `packages.<sys>.default` | Wrapped `pale-flint` shell, `pale-flint-ctl`, and all `pale-flint-*` runtime helpers. |
| `packages.<sys>.greeter` | Minimal Hyprland-hosted `pale-flint-greeter` launcher for `greetd`. |
| `packages.<sys>.session` | Wayland session entry `share/wayland-sessions/pale-flint.desktop` (`Name=Hyprland (pale-flint)`). |
| `homeManagerModules.default` | Typed `programs.pale-flint` module generating `config.json`, custom palettes, systemd unit, and `hyprland.{conf,lua}`. |
| `nixosModules.default` | `services.pale-flint` system module (Wayland session, optional `gpu-screen-recorder`, IIO sensors). |
| `nixosModules.greeter` | `services.pale-flint-greeter` module (`greetd`, `/etc/pale-flint/greeter.json`, persistent state). |

---

## Architecture

```text
shell/
├── shell.qml          # User session ShellRoot
├── greeter.qml        # Standalone greetd login greeter ShellRoot
├── core/              # Pure-JS models + Config, Profile, Theme, Strings (en/ja), FutabaSync, OskAutoPolicy, IpcRouter, ...
├── compositor/        # CompositorAdapter, HyprlandAdapter, HyprlandCompat, HyprlandLua, MockAdapter
├── components/        # ChamferSurface, RecessedWell, InlayBadge, TouchKeyboard, WifiDrawer, AuthScreenScaffold, ...
├── services/          # OskAutoService, DroidloomService (Waydroid), AttosJobsService (attos-jobs + logind), ...
└── surfaces/          # StatusBar, Dock, NavBar, SessionTouchKeyboard, CheatSheetOverlay, Launcher, SettingsWindow, LockScreen, GreeterView, ...
bin/
└── pale-flint-ctl     # CLI wrapper discovering live shell instance via `qs list -a -j`
helpers/
├── caldav-fetch       # Runtime CalDAV fetcher (HTTPS enforced, reads passwordFile, XML/size caps)
├── clipboard-daemon   # Wayland clipboard history watcher (0700 perms, secret MIME filter, size caps)
├── android-ctl        # Waydroid control plane (session, display preset, package uninstall)
├── osk-focus-watch    # IME focus watcher (futaba auto_show skip, fcitx5 primary, IBus fallback, clean exit 0)
└── ...                # bt-pair, charge-limit, notify-chime, power-toggle, recorder-run, screenshot-run, sensor-watch, sleep-watch
nix/
├── package.nix        # Wrapped quickshell (asserts >= 0.3.2), bundled fonts.conf, pale-flint-ctl + helpers
├── greeter-package.nix
├── session-package.nix
├── hm-module.nix      # Home Manager module (programs.pale-flint)
├── hm/                # options-core.nix, options-surfaces.nix, hyprland.nix
├── nixos-module.nix   # NixOS session module (services.pale-flint)
├── greeter-module.nix # NixOS greetd greeter module (services.pale-flint-greeter)
└── checks.nix         # Synthetic NixOS/HM evaluation checks, helper tests, and format checks
tests/
├── fixtures/          # Deterministic compositor/state fixtures
├── qml/               # Qt Quick unit tests (qmltestrunner, offscreen)
└── headless/
    ├── capture.sh         # Headless sway (WLR_BACKENDS=headless) + PALE_FLINT_COMPOSITOR=mock screenshot harness
    └── hyprland-smoke.sh  # Real headless Hyprland (AQ_BACKEND=headless AQ_NO_MODIFIERS=1) + PALE_FLINT_COMPOSITOR=hyprland IPC smoke test
```

---

## Development & Testing

Using `devenv`:

```bash
devenv shell
fmt-check   # nixfmt --check
lint        # qmllint across shell/
test        # sandboxed QT_QPA_PLATFORM=offscreen qmltestrunner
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

Running headless harnesses:

```bash
# Mock UI screenshot capture (headless sway + PALE_FLINT_COMPOSITOR=mock)
bash tests/headless/capture.sh /tmp/pale-flint.png

# Real headless Hyprland integration smoke test (AQ_BACKEND=headless AQ_NO_MODIFIERS=1)
bash tests/headless/hyprland-smoke.sh /tmp/pale-flint-hypr.png
```

---

## Troubleshooting & FAQ

- **Tablet has no on-screen keyboard inside Launcher / Wi-Fi / Settings**: Ensure `tablet.osk.backend` is `"auto"` (default) or `"builtin"`. When `futaba` is absent, `pale-flint` mounts `SessionTouchKeyboard` automatically for focused shell inputs. For external apps (browsers, terminals), install `futaba`, `wvkbd`, or `squeekboard`.
- **No `fcitx5` installed**: `helpers/osk-focus-watch` automatically falls back to IBus if present and otherwise exits `0` cleanly without spamming errors. If `futaba` has `auto_show = true`, D-Bus watching is skipped entirely.
- **Can't log in through `pale-flint-greeter` without `defaultUser`**: Starting with Wave PF-1, `GreeterView` exposes a user picker and editable username field when `defaultUser` is unset. Remember `greetd` sets `restartIfChanged = false`, so reboot or switch VT/restart login manager to see greeter changes.
- **`config.json` syntax typo or ignored edits**: Check stderr or open Settings — a diagnostic banner highlights malformed or non-object JSON in `~/.config/pale-flint/config.json`. Both `theme.preset` and `theme.palette` are accepted.
- **`pale-flint-ctl` stops talking after `home-manager switch`**: `pale-flint-ctl` discovers the running instance via `qs list -a -j` (ignoring `greeter.qml` and stale processes) to survive `/nix/store` hash changes.
- **Missing CJK glyphs on fresh systems**: `nix/package.nix` bundles `nerd-fonts.inconsolata` and `nerd-fonts.symbols-only` plus `<dir prefix="xdg">fonts</dir>` (and restores original `FONTCONFIG_FILE` for child apps). Install `noto-fonts-cjk-sans` (NixOS: `fonts.packages`) for Japanese/CJK text.
- **Hyprland `.conf` vs `.lua`**: `hyprland.format` defaults to `"both"`, writing both `~/.config/pale-flint/hyprland.conf` and `hyprland.lua`. Set `hyprland.autoWire = true` only with `format = "conf"` or `"both"` on classic Hyprlang configs.
- **Shutdown-hold indicator shows inhibitors without `attos-jobs`**: By default (`integrations.inhibitors.enable = true`), `AttosJobsService` reads `org.freedesktop.login1.Manager.ListInhibitors` when `attosJobs` is disabled. Set `integrations.inhibitors.enable = false` to disable that fallback.

---

## Documentation

- [Product Specification](docs/spec.md)
- [Architecture & Design System](docs/design.md)
- [Changelog](CHANGELOG.md)
- [Approved Interactive UI Mock (v6)](docs/mock/pale-flint-v6.html)
- [Historical Interactive UI Mock (v2)](docs/mock/pale-flint-v2.html)

## License

`pale-flint` is licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [LICENSE](LICENSE) for the full text.
