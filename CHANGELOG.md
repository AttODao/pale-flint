# Changelog

All notable changes to `pale-flint` are documented in this file.

## [0.0.1] - 2026-12-19

Initial release of `pale-flint`, an adaptive, touch-first Wayland desktop shell and `greetd` login greeter built on Quickshell `0.3.2`, licensed under `GPL-3.0-or-later`.

### Added
- **Adaptive Shell & Design System**: Pure neutral monochrome dark/light surfaces with `#211E55` deep indigo accent across `desktop`, `laptop`, and `tablet` profiles, bundled Nerd Fonts Symbols, and zero-AI-slop visual styling.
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
