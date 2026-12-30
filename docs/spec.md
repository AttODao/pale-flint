# pale-flint — Product Specification

- **License**: `GPL-3.0-or-later`
- **Target Stack**: `quickshell` >= 0.3.2 (Qt 6 / QML / Wayland layer-shell), `pale-flintd` (Go 1.26 companion daemon), `pale-flint-apps` (C++20 / Qt 6 Quick standalone app host), `pale-flint-ctl` (POSIX C Unix-socket IPC client)
- **Supported Architectures**: `x86_64-linux`, `aarch64-linux`

## 1. Product Scope & Device Profiles

`pale-flint` is a single Wayland desktop shell (`pale-flint`), isolated lock screen (`pale-flint-lock`), `greetd` login greeter (`pale-flint-greeter`), companion Go daemon (`pale-flintd`), and native Qt 6 Quick standalone app suite (`pale-flint-apps`) serving three device profiles:

| Profile | Typical Form Factor | Interaction | Blur | Default Window Mode |
|---|---|---|---|---|
| `tablet` | High-DPI touch tablet (landscape & portrait) | Touch-first (`>= 48 px` targets, no hover auto-hide) | Off | `maximized` in `fullscreen` mode (`tiled` in `windowed` mode; dialogs/PiP float) |
| `laptop` | Portable notebook | Pointer + touchpad | Off in `architectural-mineral` (on in legacy presets unless disabled) | Tiled / compositor default |
| `desktop` | Multi-monitor workstation | Pointer + keyboard | Off in `architectural-mineral` (on in legacy presets unless disabled) | Tiled / compositor default |

- **Tablet Display Modes & Convergence**: `tablet` supports `fullscreen` (default: maximized single/split apps, persistent Home Screen, edge gestures) and `windowed` (multi-workspace tiled desktop layout). Convergence auto-switch (`convergence.autoSwitch = true` by default on `tablet`) responds to attaching a physical keyboard/pointer by switching to `windowed` (or `laptop` profile when `convergence.tabletTargetMode = "laptop"`) while preserving tablet gestures (`convergence.keepTabletGestures = true`), with manual overrides in Quick Settings and via `pale-flint-ctl profile set` or `pale-flint-ctl tablet mode`.
- **Localization**: Bilingual English (`en`) and Japanese (`ja`) UI catalog in `shell/core/Strings.js`, selected via `shell.locale` (`"auto"` | `"en"` | `"ja"`).

## 2. Core User Experience & Security Guarantees

1. **Tablet Navigation, Bottom Clearance & Non-Interactive Overlays**:
   - Gesture navigation is the default (`tablet.navBarMode = "gestures"`).
   - Optional 3-button navigation bar (`tablet.navBarMode = "buttons"`) reserves an exclusive bottom inset of `navBarHeight = 52` logical px (`exclusiveZone = 52`).
   - All bottom-anchored surfaces (HomeScreen, Dock, Dock Peek, Recents, OSK, Greeter power bar) offset above `navBarHeight` with zero overlap.
   - Touch-safe overlay dismissal never relies on pointer `Hover`/`Leave` to auto-hide docks or panels; overlays dismiss via outside scrim tap (`PopupScrim`), swipe gesture, app launch, or explicit timeout.
   - **Non-interactive overlay input pass-through**: All non-interactive `PanelWindow` overlays (`OsdOverlay`, `ExtraDimOverlay`, `SnapPreviewOverlay`, and `Dock` `tooltipWindow` / `dragGhostWindow`) set both `mask: Region {}` and `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None` so touch and pointer input pass through unobstructed, while interactive notification/screenshot toasts remain clickable.

2. **Tablet Windowing, Split View, Game Mode & True Fullscreen**:
   - In Tablet Fullscreen mode (`tablet.displayMode = "fullscreen"`), `TabletWindowService` defaults regular windows to maximized (`fullscreenState(1, 0)`) while exempting dialogs, modals, portals, PiP, and `tablet.floatingClassPatterns`.
   - Supports 2-pane Split View (horizontal in landscape, vertical in portrait, layout-aware for Hyprland `scrolling`, `dwindle`, and `master` layouts with `0.33 / 0.5 / 0.67` ratio presets, split partner picker, and pane swap), floating 4-corner snap/stash (`special:pf-stash`), and Slide Over.
   - **Game Mode & `fullscreenState(2, 2)`**: Activates manually (`tablet.gameModeManual`) or automatically when the active window reports Wayland `contentType == "game"` (numeric `3`), matches `tablet.gameMode.autoAppPatterns`, or (when enabled) enters fullscreen. Client-only fullscreen (`fullscreen: 0|1, fullscreenClient: 2`) is not treated as `trueFullscreen`, ensuring game windows upgrade to compositor+client true fullscreen via `fullscreenState(2, 2, address)` while non-game maximized windows remain `(1, 0)`. Active Game Mode hard-blocks multi-finger fullscreen gestures (`gesture:swipe-h`, `gesture:home-3f`, `mru:switch`), suppresses non-critical toasts and Dock/touch overlays, and gates escape actions (`home:show`, `recents:toggle`) behind double-swipe confirmation (`doubleSwipeWindowMs = 2500`).
   - **Hyprland Dual IPC & Non-Clobbering Decoration Snapshot**: `HyprlandAdapter` auto-detects Hyprland 0.55+/0.57+ Lua IPC (`hyprctl eval`, `hl.dsp.*`, `hl.config`, `hl.monitor`) vs classic Hyprlang dispatch (`hyprctl dispatch` / `keyword`). Entering gapless Tablet Fullscreen snapshots `general:gaps_in`, `general:gaps_out`, `general:border_size`, and `decoration:rounding` and restores the user's original values when leaving gapless mode. Home Manager generates `hyprland.conf` and/or `hyprland.lua` (`hyprland.format = "both"` default).

3. **Configuration, Runtime Overrides & State Separation**:
   - Declarative configuration lives at `~/.config/pale-flint/config.json` (generated by Home Manager or edited manually) and is never mutated by runtime UI toggles.
   - Ephemeral UI toggles and Settings overrides persist atomically to `~/.local/state/pale-flint/state.json` (debounced write). `ConfigOverrideModel` tracks overrides against declarative defaults and supports per-page and global reset in Settings.
   - Both paths honor environment overrides (`PALE_FLINT_CONFIG`, `PALE_FLINT_STATE`) for hermetic testing.

4. **OSK Backends & `futaba` Contract**:
   - `tablet.osk.backend` supports `"auto"` (default: `futaba` when the Hyprland `futaba` plugin is loaded, otherwise built-in `SessionTouchKeyboard`), `"futaba"`, `"builtin"`, `"wvkbd"`, and `"squeekboard"`.
   - `futaba` contract: runtime probe via Hyprland plugin list; dispatches `hl.plugin.futaba.<action>()` (Lua) or `futaba:<action>` (legacy); synchronizes `plugin:futaba:auto_show` from `OskAutoService.nativeFutabaAutoShowDesired` (honoring `autoShow` and `hideOnPhysicalKeyboard`); tracks `futaba>>visible,<0|1>` and `futaba>>split,<0|1>` socket2 events and exposes `oskVisible`.
   - When `futaba` is unavailable or `backend = "builtin"`, `SessionTouchKeyboard` (`WlrKeyboardFocus.None`) provides a built-in session OSK overlay injecting input directly into focused shell text fields (`Launcher`, `WifiDrawer`, `QuickNotePanel`, `SettingsView`, `PolkitDialog`).
   - When `theme.syncFutaba` is `true` or `"auto"` (default: `"auto"`, syncing when `futaba` is detected/configured, `~/.config/futaba` exists, or `PALE_FLINT_FUTABA_COLORS` is set), `FutabaSync` atomically writes `~/.config/futaba/colors.conf` (`background`, `key`, `key_special`, `text`, `text_special`, `accent`).

5. **Power, Sleep, USB Gadget Guard & Isolated Lock Screen**:
   - **AC/Battery & USB gadget preservation**: `PowerService.onBattery` and `acOnline` derive from `UPower.onBattery` so 500 mA USB SDP and charge-limit states remain AC-online. `IdleService` routes idle suspend through `pale-flint-power-toggle --idle-suspend` (passing `--no-suspend-on-ac` when `idle.suspendOnAc = false`). Across `--release`, `--lid-close`, and `--idle-suspend`, `helpers/power-toggle` locks and turns DPMS off, then skips `systemctl suspend` when `is_usb_gadget_configured()` detects an active UDC (`configured` / `addressed`) or `usb0` carrier (`1`) so USB gadget/networking sessions are preserved.
   - **Dark resume, notification peek & unlock wake**: `helpers/power-toggle` handles DPMS-first power button short/long-press, suspend-abort detection, WoWLAN/RTC dark resume (`--on-resume --dark`), and `--user-wake` (`pale-flint-user-wake-ts`). Unlocking in isolated `shell/lock.qml` runs `pale-flint-power-toggle --user-wake` (bounded by a 1000 ms `unlockQuitTimer`, strictly shorter than `shell.qml`'s 2000 ms `isolatedLockStopTimer`) and `shell/shell.qml` `lockScreen.onLockReleased` calls `idleSvc.cancelNotificationPeek(true)` / `idleSvc.markUserWake()` to cancel stale dark leases and refresh user-wake timestamps.
   - **Isolated Lock Screen (`pale-flint-lock.service`)**: By default (`lockScreen.isolatedProcess = true`), `shell/shell.qml` delegates `ext-session-lock-v1` to the on-demand user unit `pale-flint-lock.service` (`shell/lock.qml`, ordered before `graphical-session-pre.target` and `wayland-session-shutdown.target`, `Conflicts=wayland-session-shutdown.target`) so shell restarts cannot drop an active lock and reboot/shutdown tears down cleanly. Programmatic unlock sends `lock.unlockNotify`; unexpected exit while Hyprland reports locked re-arms up to 3 times in 10 s before falling back in-process. `LockScreen` guards duplicate reboot/poweroff requests with `pendingPowerAction` (15 s auto-clear) and a centered non-interactive `lockPendingPowerOverlay`.
   - **Auth & PAM Hardening (`LockScreen`, `GreeterView`, `PolkitDialog`)**: PIN pad defaults are neutral and safe against accidental `pam_faillock` lockouts (`enablePinPad = false`, `autoSubmitPin = false`, `maxPinLength = 6`, `keypadMode = "auto"` defaulting to password unless `enablePinPad = true` on tablet). `GreeterView` adds a discovered multi-user chip picker plus `OTHER` username editor, persists last user/session under `/var/lib/pale-flint-greeter`, supports idle DPMS/suspend (`screenOffAfterSec`, `suspendAfterSec`, `suspendOnAc`), and keeps `systemd.services.greetd.restartIfChanged = false`. `PolkitDialog` supports PIN pad and password input with one-tap mode switching.

6. **Connectivity, Wi-Fi Scanner Lease & Hardware Controls**:
   - **Wi-Fi scanner lease**: `NetworkService` bounds `wifiDevice.scannerEnabled` with a 25 s `scanLeaseTimer` (`scanLeaseMs = 25000`), gates `scan()` when Wi-Fi is disabled, clears scanner state on device swap/destruction, and exposes `setScanning(active)` / `stopScan()`. `ControlCenter` (`active && activeTab === "main" && activeSubView === "wifi"`) and `QuickSettingsShade` (`active && activeSubView === "wifi"`) reactively guard scanning strictly to the open Wi-Fi drawer.
   - **Nightlight, Display & Battery**: `NightlightService` uses bundled `hyprsunset` (preferred) or `wlsunset`, supports local day/night schedules, continuous `force` mode, fine `dayTemp`/`nightTemp` control, and HDR monitor auto-skip (`disableOnHdr = true`). `DisplayModeService` supports `battery60Hz` auto-switching and persisted `refreshRate`; `PowerService` persists `powerProfile`; `ChargeLimitService` (`pale-flint-charge-limit`) persists and restores battery charge limits on boot.

7. **Android Container (Waydroid) & Shutdown Inhibitors**:
   - Android integration is **Waydroid-native** via `tablet.android.*` (the legacy `tablet.droidloom.*` options are removed): `enable` (default `false`), `provider` (enum `["waydroid"]`, default `"waydroid"`), `multiWindows` (default `true`), `displayPreset` (`"native"` | `"balanced"` | `"performance"`, default `"native"`), `displayWidth` / `displayHeight` (`nullOr ints.positive`, default `null` — derived from the panel when unset), `autoStartOnLaunch` (default `true`), `unitName` (default `waydroid-container.service`), `desktopDir`, `showAndroidBadge` (default `true`), and `notificationAppPatterns`.
   - `pale-flint-android-ctl` is the single control-plane helper: it starts/stops the Waydroid session and `waydroid-container.service`, applies the display preset (or explicit `displayWidth` × `displayHeight`) and `multiWindows` through Waydroid persist properties, lists installed Android packages, and uninstalls them via `waydroid app remove <pkg>`. `tablet.android.autoStartOnLaunch = true` starts the session on demand when an Android app is launched.
   - Exported desktop entries (`~/.local/share/applications/waydroid.*.desktop`, `X-WayDroid-App`) are discovered as Android apps; Android notifications are badged and routed, and the Android badge is gated by `tablet.android.showAndroidBadge` and `tablet.android.enable` across Home Screen, Dock, Launcher, App Launch Overlay, Notification Shade, and Lock Screen.
   - **Waydroid hidden-app audio muting**: `BackgroundAudioService` mutes Android PipeWire streams while no Android app window is visible and unmutes them as soon as a matching Android window becomes visible, mirroring `tablet.muteHiddenApps` for native apps. Both per-app Waydroid windows (`waydroid.<pkg>`) and the full-UI fallback window (`Waydroid`) are recognized as visible Android windows, so Android audio stays unmuted while either is visible. Waydroid streams are tracked per PipeWire node ID within the current shell session: when an Android window becomes visible and a ready Waydroid PipeWire stream is already muted before that stream ID has been observed visible in this session (for example a stale mute surviving a shell restart or crash), the service unmutes it on its first visible evaluation. Explicit user mutes applied to that stream while an Android window is visible remain respected for the current shell session, including across `muteHiddenApps` or tablet-profile toggles. Hyprland `futaba` OSK key-click feedback audio is excluded from hidden-app muting.
   - **Greeter session fix**: the Home Manager greeter module prepends `services.displayManager.sessionData.desktops/share/wayland-sessions` to the scanned session directories so the packaged `pale-flint.desktop` (`Name=Hyprland (pale-flint)`) takes priority over a distro `hyprland.desktop`, `greeter.defaultSession` defaults to `"Hyprland (pale-flint)"`, and `SessionDiscovery` drops `Hidden=true` / `NoDisplay=true` entries before de-duplicating by `Name=` so masked overrides cannot steal the default session.
   - `AttosJobsService` / `AttosJobsPanel` monitors `/run/attos-jobs/status.json` when `integrations.attosJobs.enabled = true`, and otherwise falls back to read-only `systemd-logind` `ListInhibitors` (`integrations.inhibitors.enabled = true` default, via `pale-flintd` `inhibitors.list` / `inhibitors` events or `busctl` / `systemd-inhibit`), hiding `attos-jobs`-only control buttons (Pause/Resume/Stop) in read-only inhibitor mode.

## 3. Companion Daemon (`pale-flintd`) & Standalone Applications (`pale-flint-apps`)

- **Companion Daemon (`pale-flintd`)**: Single Go 1.26 user service (`systemd.user.services.pale-flintd`, `GOMEMLIMIT=32MiB`, `GOGC=150`) serving NDJSON RPC + topic pub/sub over `$XDG_RUNTIME_DIR/pale-flintd.sock` (`PALE_FLINTD_SOCK`). Provides `logind` sleep/inhibitors, OSK IME focus watcher, orientation sensor (`iio-sensor-proxy` / `steinerctl`), hardware convergence netlink watcher, Tailscale status, systemd unit monitoring, `/proc`+`/sys` sysmon snapshots, clipboard history, pure-Go local Files/Archive/SFTP/SMB2/WebDAV/OpenCloud sync (plus `pale-flintd files-sync` CLI), and offline-first Clock & Calendar services.
- **Standalone App Host (`pale-flint-apps`)**: Compiled C++20 / Qt 6 Quick single-instance host (`PaleFlint.Native`) wrapped as `pale-flint-files`, `pale-flint-sysmon`, `pale-flint-settings`, `pale-flint-clock`, and `pale-flint-calendar`:
  - **Files (`cc.attodao.PaleFlint.Files`)**: Tabbed local file manager, archive inspector/extractor/creator, SFTP/SMB2/WebDAV remote shares, OpenCloud spaces/sync/sharing, dual-pane Split View (`F3`) with empty-space tap pane focus and active-pane indicators, and modal file picker mode (`pale-flint-files --pick-file [--filter <image|all>] [--start-dir <dir>] [--title <text>]`).
  - **System Monitor (`cc.attodao.PaleFlint.SystemMonitor`)**: 5-tab responsive telemetry and storage cleanup app (`overview`, `resources`, `processes`, `storage`, `cleanup`) with Nix generation/store GC (`7d`, `14d`, `keep3`), booted-generation protection, and `pkexec`-assisted cleanup reporting `freedBytes`.
  - **Settings (`cc.attodao.PaleFlint.Settings`)**: 7-category responsive Settings app (`display`, `audio`, `network`, `appearance`, `shell`, `tablet`, `system`) with live search, Nix override filter/reset, wallpaper gallery/native picker, and reorderable Quick Settings tile editor. Routes to the live shell `SettingsWindow` by default when the shell socket is running (falling back to standalone `pale-flint-settings`, or forced standalone with `PALE_FLINT_SETTINGS_EXTERNAL=1`).
  - **Clock & Calendar (`cc.attodao.PaleFlint.ClockCalendar`)**: Unified desktop app (`MimeType=text/calendar;`, CLI deep-links via `pale-flint-clock` and `pale-flint-calendar`) with 5 workspaces (`calendar`, `world`, `alarms`, `timers`, `stopwatch`), Focus Pomodoro (with optional auto-DND and Focus calendar logging), and Bedside StandBy. Backed by `pale-flintd` with offline-first RFC 5545 / CalDAV / Webcal sync, keyring credential storage (`keyring:caldav:<id>`), Japanese national holidays (with alarm auto-skip), DST-aware world cities, monotonic/boottime timer persistence, logind sleep/lid inhibitor when charging/armed/StandBy, synthesized WAV alert tones (`mineral-pulse.wav`, `mineral-chime.wav`, `timer-done.wav`), and shell integrations (StatusBar timer/imminent-event chips, CalendarPopover, HomeScreen, LockScreen HUD respecting `hideNotificationContent`, and critical ringing notification toasts).

## 4. IPC Contract (`pale-flint-ctl`)

`pale-flint-ctl` (`cmd/pale-flint-ctl/main.c`, Bash fallback `bin/pale-flint-ctl`) sends NDJSON commands directly over Unix sockets (`$XDG_RUNTIME_DIR/pale-flint.sock` via `PALE_FLINT_SOCK`, standalone app sockets `PALE_FLINT_{FILES,SYSMON,SETTINGS,CLOCK}_SOCK`, and `PALE_FLINTD_SOCK` for direct daemon RPCs), falling back to `qs ipc call --` only when the shell socket is unavailable (unless `PALE_FLINT_NO_FALLBACK=1`).

| Command | Behavior |
|---|---|
| `pale-flint-ctl panel toggle\|open\|close <name> [tab]` | Controls `launcher`, `control-center` (`main`, `calendar`, `system`, `wifi`/`network`, `bluetooth`, `audio`, `tailscale`), `calendar`, `notifications`, `quick-settings`, `clipboard`, `recents`, `switcher`, `session`, `settings`, `attos-jobs`, `tailscale`, `quick-note`, `multitask`, `help` (`cheatsheet`), `droidloom` (toggle), or `all` (close). |
| `pale-flint-ctl settings open\|toggle\|close [page]` | Controls Settings (prefers live shell `SettingsWindow`; falls back to standalone `pale-flint-settings`). |
| `pale-flint-ctl sysmon open\|toggle\|close [tab]` | Controls System Monitor (`overview`, `resources`, `processes`, `storage`, `cleanup`). |
| `pale-flint-ctl files open\|toggle\|close [path]` | Controls Files (local path, URI, or archive). |
| `pale-flint-ctl clock open\|toggle\|close [tab]` | Controls Clock & Calendar (`world`, `alarms`, `timers`, `stopwatch`, `standby`). |
| `pale-flint-ctl clock timer start <dur> [--label <name>]` | Creates and starts a daemon timer (`clock.timer.create`). |
| `pale-flint-ctl clock alarm dismiss [id]` | Dismisses a ringing alarm (`clock.alarm.respond`). |
| `pale-flint-ctl calendar open\|toggle\|close [view] [--date YYYY-MM-DD] [--new]` | Controls Calendar (`month`, `week`, `day`, `agenda`) or imports `.ics` (`calendar ics <path>`). |
| `pale-flint-ctl calendar quick-add "<text>"` / `sync [--source <id>]` | Quick-adds an event (`calendar.event.quickAdd`) or triggers CalDAV/Webcal sync (`calendar.source.syncNow`). |
| `pale-flint-ctl launcher open [apps\|emoji\|svc\|calc]` | Opens launcher in the specified mode (`snip` also supported via `/snip`). |
| `pale-flint-ctl dock peek\|show\|hide\|toggle` | Controls overlay dock (`exclusiveZone = 0`, touch-safe auto-hide). |
| `pale-flint-ctl bar peek\|hide\|toggle` | Controls tablet StatusBar peek overlay. |
| `pale-flint-ctl home show` | Reveals persistent Home Screen on tablet profile. |
| `pale-flint-ctl session lock\|logout\|menu` | Engages session lock, triggers logout, or opens session menu. |
| `pale-flint-ctl monitors on\|off\|toggle` | DPMS control via `CompositorAdapter`. |
| `pale-flint-ctl audio up\|down\|mute\|mic-mute` | PipeWire default sink/source volume/mute + OSD. |
| `pale-flint-ctl brightness up\|down` | Backlight adjustment + OSD. |
| `pale-flint-ctl media toggle\|next\|prev` | MPRIS playback control + OSD. |
| `pale-flint-ctl recorder toggle` | Screen recorder start/stop. |
| `pale-flint-ctl screenshot region\|annotate\|fullscreen\|preview-dismiss` | Screenshot capture or preview toast dismissal. |
| `pale-flint-ctl switcher hold\|next\|prev\|confirm\|mru-next\|mru-prev` | MRU window switcher (PC) / Recents (tablet). |
| `pale-flint-ctl osk toggle\|show\|hide\|split` | Controls active OSK backend (`futaba`, `builtin`, `wvkbd`, or `squeekboard`). |
| `pale-flint-ctl profile set tablet\|desktop\|laptop\|auto` | Runtime profile / convergence override. |
| `pale-flint-ctl theme toggle\|dark\|light` | Runtime theme mode toggle (effective on presets with a light variant). |
| `pale-flint-ctl window float\|maximize\|split\|split-ratio\|split-swap\|snap-corner\|stash\|unstash\|preview` | Tablet/window management, Split View ratio/swap, 4-corner snap/stash, and snap preview zones. |
| `pale-flint-ctl slideover toggle\|show\|hide\|attach\|detach\|next\|prev\|edge\|edge-swipe` | Controls tablet Slide Over window stack (`slide-over` alias accepted). |
| `pale-flint-ctl gesture swipe-h <next\|prev>` / `home-3f` | Dispatches mode-aware 3-finger horizontal or home gestures. |
| `pale-flint-ctl note toggle\|open\|close\|append <text>` | Controls Quick Note panel or appends a note line. |
| `pale-flint-ctl display hz <rate\|cycle>` / `extra-dim <on\|off\|toggle\|set <0.10-0.75>>` | Controls monitor refresh rate and click-through Extra Dim overlay. |
| `pale-flint-ctl power charge-limit <on\|off\|toggle\|set <pct>>` | Controls battery charge limit / conservation mode. |
| `pale-flint-ctl lock peek [seconds]` / `sleep user-wake` | Triggers lock notification peek (`lock-peek` alias) or user-wake refresh (`wake` alias). |
| `pale-flint-ctl tablet mode <fullscreen\|windowed\|toggle>` / `game-mode <on\|off\|toggle>` | Switches tablet display mode or manual Game Mode. |
| `pale-flint-ctl workspace focus <id>\|next\|prev` | Focuses or steps Hyprland workspaces. |
| `pale-flint-ctl debug state\|layout` | Returns JSON shell state or layout geometry snapshot (requires `PALE_FLINT_TEST_IPC=1`). |

## 5. Packaging & System Integration

- **Nix Flake**: Exposes packages `.#default` (`pale-flint`, `pale-flintd`, `pale-flint-apps`, `pale-flint-ctl`, `pale-flint-lock`, `pale-flint-greeter-ui`, app wrappers, desktop entries, icons, sounds, and 20 `pale-flint-*` helpers), `.#greeter` (`pale-flint-greeter` Hyprland launcher supporting `.lua` and `.conf`), and `.#session` (`Hyprland (pale-flint)` Wayland session desktop entry).
- **Nix Modules**: Home Manager `programs.pale-flint` (`nix/hm-module.nix` + `nix/hm/{options-core,options-surfaces,hyprland}.nix`) generates `config.json`, `hyprland.conf`/`hyprland.lua`, and systemd user units (`pale-flintd`, `pale-flint`, `pale-flint-lock`); NixOS `services.pale-flint` (`nix/nixos-module.nix`) wires PAM, session package, optional GSR/IIO/udev rules; NixOS `services.pale-flint-greeter` (`nix/greeter-module.nix`) configures `greetd` and `/etc/pale-flint/greeter.json`.
- **Non-Nix Install**: `Makefile` provides `make install PREFIX=/usr/local` / `make uninstall` (building `chamfer.frag.qsb`, C `pale-flint-ctl` with Bash fallback, Go `pale-flintd`, C++ `pale-flint-apps`, wrappers, helpers, icons, sounds, and desktop entries).
