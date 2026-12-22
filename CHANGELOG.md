# Changelog

All notable changes to `pale-flint` are documented in this file.

## [Unreleased]

### Added
- **EN / JA Localization Catalog**: Keyed `{ en, ja }` catalog in `shell/core/Strings.js` with `Strings.t(key, locale)` fallback to `"en"`, `shell.locale = "auto" | "en" | "ja"` option, and in-Settings language selector.
- **In-Shell Cheat-Sheet Overlay**: `CheatSheetOverlay.qml` (`pale-flint-ctl panel toggle help` / `SUPER + SLASH`) rendered dynamically from active gestures, hot corners, launcher prefixes, and Hyprland binds.
- **Packaging & Developer Ergonomics**: `overlays.default` in `flake.nix`, Quickshell `>= 0.3.2` compatibility assertion, non-Nix `Makefile` (`install`/`uninstall` with `PREFIX=/usr/local`), hermetic `devenv.nix` test sandbox, and resilient instance discovery in `pale-flint-ctl`.

### Fixed
- **Typography & Environment Isolation**: Bundled `nerd-fonts.inconsolata` alongside `nerd-fonts.symbols-only`, added `<dir prefix="xdg">fonts</dir>` to `pale-flint-fonts.conf`, and restored/unset `FONTCONFIG_FILE` when spawning external user applications.
- **Configuration Diagnostics & State Hygiene**: Distinguished missing vs. malformed `config.json` (surfacing a warning banner in `SettingsWindow`), accepted `theme.palette` as a fallback alias for `theme.preset`, removed dead legacy `home.pageOrder`, and preserved `dock.pinned` across `clearAllSettingOverrides()`.
- **Public-Release Hardening**: Greeter user discovery/picker, PAM service module, hardened helper scripts, neutral defaults, dual-mode Hyprland `.conf`/`.lua` IPC & config generation, layout-aware Split View, and SPDX `GPL-3.0-or-later` headers.

## [0.0.1] - 2026-12-19

Initial release of `pale-flint`, an adaptive, touch-first Wayland desktop shell and `greetd` login greeter built on Quickshell `0.3.2`, licensed under `GPL-3.0-or-later`.

### Added
- **Adaptive Shell & Design System**: **Architectural Mineral** dark-only design language (`#1E2125` Flint plates, `#141619` recessed wells, `#E6E5E0` Pale Chalk active inlays, `#E0A35C` Warm Spark Amber notches, and 45° chamfered geometry via `QtQuick.Shapes`) across `desktop`, `laptop`, and `tablet` profiles, bundled Nerd Fonts Symbols & Inconsolata, plus optional legacy presets (`monochrome`, `everforest`).
- **`greetd` Greeter & Wayland Session**: Hyprland-hosted `pale-flint-greeter` / `pale-flint-greeter-ui` login screen and `pale-flint-session` Wayland session desktop entry.
- **Tablet & Touch-First Workspace**:
  - Fullscreen/maximized default window mode and toggleable windowed workspace mode, 2-split tiling, freeform floating, and Slide Over panel.
  - Optional 3-button navigation bar (`exclusiveZone = 52`) with clean bottom-surface inset across HomeScreen, Dock, Dock Peek, Recents, OSK, and Greeter.
  - Game Mode, IIO auto-rotation, external-display convergence mode, and Droidloom Android app integration.
- **Noctalia Parity (N1 / N2 / N3 / N5)**:
  - Modular status bar with live workspace indicators and configurable modules.
  - Zero-dependency `/proc` + `/sys` system monitor (`SysmonService`) and bar indicators.
  - Smart Dock auto-hide (desktop/laptop) and running-window badges.
  - User avatar resolution and lock screen wallpaper blur.
- **iPadOS Polish (I1 / I2)**:
  - Lock screen MPRIS media card and privacy-aware notification stack.
  - UPower peripheral battery indicators (Bluetooth audio, styluses, keyboards, mice).
- **Micro-UX Polish (U1–U9)**:
  - **U1**: Live Wi-Fi/Bluetooth bar icons and PC scroll/middle/right-click shortcuts (volume, mute, MPRIS transport, DND).
  - **U2**: Clipboard panel keyboard navigation and persistent pinned entries.
  - **U3**: Notification toast PC hover-pause, horizontal right-swipe dismiss, and tap-to-focus / default action.
  - **U4**: Notification history per-app grouping, 60s relative timestamps, and individual swipe dismiss.
  - **U5**: Launcher inline implicit calculator, `/` slash command completion, and keyboard/quick-layout ergonomics.
  - **U6**: Click-through OSD with smooth progress animation and over-100% boost tint.
  - **U7**: Calendar midnight auto-refresh, wheel/swipe month stepping, and arrow-key day navigation.
  - **U8**: Dock PC hover tooltip, press micro-bounce, and PC right-click context menu.
  - **U9**: Window switcher direct close (`Q` / `Delete` / middle-click) and special-workspace filtering.
- **Nix Packaging & Modules**:
  - Wrapped packages `.#default` (`pale-flint`, `pale-flint-ctl`, `pale-flint-greeter-ui`, helper daemons), `.#greeter`, and `.#session` for `x86_64-linux` and `aarch64-linux`.
  - Typed Home Manager (`programs.pale-flint`) and NixOS (`services.pale-flint`, `services.pale-flint-greeter`) modules with separate config (`~/.config/pale-flint/config.json`) and runtime state (`~/.local/state/pale-flint/state.json`).
