# pale-flint — Architecture & Design System (Architectural Mineral v2)

- **Approved Visual Reference**: [docs/mock/pale-flint-v6.html](mock/pale-flint-v6.html)
- **Historical Reference (v1)**: [docs/mock/pale-flint-v2.html](mock/pale-flint-v2.html)
- **License**: `GPL-3.0-or-later`

## 1. Visual Language (Architectural Mineral — Dark-Only)

`pale-flint` uses the **Architectural Mineral** dark-only design language: solid matte Flint plates, sunken mineral wells, crisp 45° chamfered geometry rendered via a single-quad GPU SDF shader (with `QtQuick.Shapes` fallback), Pale Chalk inverted active inlays, single-pixel hairlines, and surgical Warm Spark Amber focus/status notches.

Core rules:
- **Dark-only default (`architectural-mineral`)**: Light/Dark theme toggles are omitted from UI surfaces (`SettingsView`, `IpadosControlCenterGrid`, `QuickSettingsTileGrid`). Legacy `monochrome` / `monochrome-indigo` and `everforest` presets remain supported in `ThemePalettes.js` and Nix module normalization for compatibility.
- **Matte plates, zero blur**: Primary surfaces use solid matte colors with no backdrop blur or glassmorphism. Only the Home app drawer (`drawerFill`: `rgba(30, 33, 37, 0.72)`), inactive folder tabs (`tabIdleFill`: `rgba(20, 22, 25, 0.84)`), and modal dim scrims (`scrim`: `rgba(12, 14, 16, 0.48)`) are semi-transparent — strictly without blur so the wallpaper remains visible underneath.
- **45° chamfered geometry**: No full-pill (`radius: height / 2`) hacks on bars, badges, sliders, dock chassis, buttons, or auth keypads.
- **Colored app icons in chamfered frames**: Original colored Papirus / Android icons are preserved untouched inside chamfered `AppIcon` frames (no monochrome/grayscale filters).
- **Tabular monospace telemetry**: Numeric readouts, clocks, percentages, workspace indices, and counters enforce `font.features: ({ "tnum": 1 })` using `Config.theme.fonts.mono` (`"Inconsolata Nerd Font Mono"` default). UI sans preserves `Config.theme.fonts.sans` (`"Noto Sans CJK JP"` default). All `font.pixelSize` literals are integers.
- **No emoji glyphs as UI icons**: UI chrome uses monochrome Nerd Font / stroke glyphs or uppercase monospace labels.
- **Bilingual EN/JA catalog**: All user-facing microcopy lives in `shell/core/Strings.js` (`en` and `ja`, zero Quickshell imports), switched via `Config.locale`.

### Color Tokens (`architectural-mineral`, `shell/core/ThemePalettes.js`)

| Token | Value | Role |
|---|---|---|
| `flintBase` | `#1E2125` | StatusBar shell, Dock chassis, primary dark plates, auth cards |
| `flintPlate` | `#25292E` | Elevated clusters, inactive buttons, keypad digits, dark widgets |
| `flintWell` | `#141619` | Recessed trays: workspace slots, telemetry wells, slider channels, inputs, auth backdrop well, unfocused Files split pane |
| `drawerFill` | `#b81e2125` | `rgba(30, 33, 37, 0.72)` — Home app drawer body & active tab (zero blur) |
| `tabIdleFill` | `#d6141619` | `rgba(20, 22, 25, 0.84)` — Inactive Home drawer folder tabs (zero blur) |
| `chalkSurface` | `#E6E5E0` | Active inlaid badges/tiles, pressed keycaps, inverted primary highlights |
| `chalkText` | `#EAE9E4` | Primary text and icons on Flint |
| `flintTextMuted` | `#9AA2AE` | Secondary labels, inactive workspace numbers, dates, ticks |
| `inkFaint` | `#9AA2AE` | Subtle accessible labels (matched to `flintTextMuted` for WCAG AA contrast on `flintBase` / `flintWell`) |
| `inkOnChalk` | `#181A1D` | Text and icons inside Pale Chalk and Spark Amber inlays |
| `hairlineOuter` | `#383E47` | 1px architectural outer stroke |
| `hairlineInner` | `#2D323A` | 1px inner inset bevel hairline and rules |
| `controlBorder` | `#6B7380` | High-contrast 1px control outline on `flintBase` |
| `controlBorderOnPlate` | `#78818F` | High-contrast 1px control outline on `flintPlate` |
| `wellBorder` | `#0C0E10` | Top/left recessed edge shadow for wells |
| `wellCatchlight` | `#2B3038` | Bottom/right catchlight edge for recessed wells |
| `sparkAmber` | `#E0A35C` | Focus edges, active corner notches, sparklines, charging bolt, progress accents |
| `sparkDim` | `#5A462F` | Subtle amber track/grid tint |
| `dangerOxide` | `#E68373` | Destructive text/icon foreground, critical battery, errors |
| `dangerFill` | `#9E3B2E` | Solid destructive button/badge fill |
| `dangerFg` | `#EAE9E4` | Text and icons inside solid `dangerFill` surfaces |
| `scrim` | `#7a0c0e10` | `rgba(12, 14, 16, 0.48)` — Solid dim scrim (NO blur) |

Standalone apps (`Files`, `Clock & Calendar`) supplement these with two muted Mineral category accents: `steelBlue` (`#8FB1D4` / dim `#33485E`, OpenCloud & primary calendar source) and `safeChalk` (`#9EC4A6` / dim `#2E4635`, network shares & secondary calendar source).

### `futaba` OSK Sync & Session Fallback

`FutabaSync` (`shell/core/FutabaSync.qml`) supports `theme.syncFutaba` values `"auto"` (default: syncs when `futaba` is detected/configured, `~/.config/futaba` exists, or `PALE_FLINT_FUTABA_COLORS` is overridden), `true`, and `false`, atomically writing `~/.config/futaba/colors.conf`. Both the lock/greeter `TouchKeyboard` and the session fallback `SessionTouchKeyboard` (`shell/surfaces/SessionTouchKeyboard.qml`) mirror the same palette:

```ini
background = #1e2125
key = #25292e
key_special = #e6e5e0
text = #eae9e4
text_special = #181a1d
accent = #e0a35c
```

### Geometry, Density & Motion Tokens

From `shell/core/ThemeTokens.js` and `shell/core/MotionTokens.js`:
- **Chamfers**: `chamferLg: 10`, `chamferMd: 6`, `chamferSm: 4`, `innerInset: 3`, `borderWidth: 1`, `sparkLineWidth: 2`.
- **Bar & Island**: Desktop bar `34px` (`islandDrop: 5`), Tablet bar `44px` (`BAR_HEIGHT_TABLET = 44`, `islandDrop: 6`) unified across Windowed, Home, Fullscreen Peek, and Fullscreen Always-Visible modes.
- **Touch targets**: `touchTargetMin` `26px` (desktop) / `44px` (tablet); interactive buttons respect `Profile.minTouchTarget` (`32px` PC / `48px` tablet).
- **Motion**: `snapFastMs: 80` (`Easing.OutCubic`), `panelTransitionMs: 130` (`Easing.OutQuart`), `sliderJumpMs: 90`, `motionEmphasized: 180`, elastic overscroll `DEFAULT_ELASTIC_REBOUND_MS = 320`, `FLICK_DECELERATION = 1800`, `FLICK_MAX_VELOCITY = 3600` (animations drop to `0` under `reducedMotion`).

## 2. Chamfer Primitive Library & Rendering (`shell/components/`)

Pure geometry helpers live in `shell/core/ChamferGeometry.js` (zero Quickshell imports, unit-tested in `tests/qml/tst_chamfer_geometry.qml`), exporting `clampChamfer`, `chamferPoints`, `insetPoints`, `cornerNotchPoints`, `openBorderSegments`, `pointsToSvgPath`, `segmentsToSvgPath`, `sparklinePoints`, and `segmentRects`.

Core primitives & overlay infrastructure:
- `ChamferSurface`: Single-quad GPU SDF `ShaderEffect` plate (`shell/components/shaders/chamfer.frag.qsb`, compiled from `chamfer.frag` with `qsb`, gitignored) with automatic `QtQuick.Shapes` fallback when `.qsb` is unavailable or `PALE_FLINT_CHAMFER_FALLBACK=1` (`Config.chamferForceFallback`). Supports per-corner 45° chamfers (`chamferTL/TR/BL/BR`), `insetHairline`, `topSparkActive` bar, top-right `cornerNotch`, `openBottom` (joined folder tabs), and `topGapStart`/`topGapEnd` (joined drawer frame cutout).
- `RecessedWell`: sunken `flintWell` tray with `wellBorder` top/left edge and `wellCatchlight` bottom/right catchlight (optional chamfered corners).
- `InlayBadge`: compact chamfered badge/chip with tabular uppercase mono text; supports Pale Chalk active inlay, `sparkAmber` corner notch, click handling, and `maxWidth` truncation.
- `SparklineReadout`: live telemetry sparkline rendered via `ChamferGeometry.sparklinePoints`.
- `SegmentedMeter`: discrete chamfered/flat segmented level meter via `ChamferGeometry.segmentRects`.
- `ChannelSlider`: matte `flintWell` recessed slider channel with chamfered `chalkSurface` fill and `sparkAmber` indicator edge (replacing pill sliders).
- `MediaMiniCluster`: compact mineral media readout/transport cluster for the Stepped Center Island.
- `OverlayPanelWindow`: shared layer-shell overlay window base handling `PopupScrim`, dismissal, and keyboard focus. Heavy overlays in `shell/shell.qml` are instantiated on demand via `LazyLoader`.
- **Non-Interactive Overlay Input Pass-Through**: `OsdOverlay`, `ExtraDimOverlay`, `SnapPreviewOverlay`, and `Dock` (`tooltipWindow`, `dragGhostWindow`) set both `mask: Region {}` and `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None` so input always passes through, while interactive overlays (`NotificationToasts`, `ScreenshotPreviewToast`) remain clickable.
- Wrappers/components: `Surface` (delegates to `ChamferSurface`), `IconButton` (chamfered with `tonal`/`accent`/`ghost`/`danger`), `ToggleTile`, `PillSlider` / `VerticalPillSlider`, `SegmentedChoiceRow`, `PopupScrim`, `AppIcon`, `AuthScreenScaffold`, `ClockHero`, `PinKeypad`, `PowerActions`, `UserAvatar`, `TouchKeyboard`, `PeripheralBatteryStrip`, `ConnectivityDrawers`, `ConnectivitySubView`, `ShadeFooterBar`, `WifiDrawer`, `BluetoothDrawer`, `TailscaleDrawer`.

## 3. Key Surface Architecture

### StatusBar & Stepped Center Island (`shell/surfaces/StatusBar.qml`, `shell/core/BarLayoutModel.js`)
- 3-zone Architectural Mineral layout with an overhanging Stepped Center Island (`computeIslandDrop`, `computeIslandWidth`, `computeOverhangMaskRect`) embedding `MediaMiniCluster` when no separate center `mpris` module is configured, plus live Clock & Calendar active-timer and imminent-event chips.
- Sparkline visibility collapses gracefully on narrow viewports/portrait (`shouldShowSparklines`).
- Unifies Tablet Home, Fullscreen Peek, Fullscreen Always-Visible, and Windowed modes onto the same 44px `flintBase` strip + `1px` `hairlineOuter` border + `SteppedCenterIsland` (`hideClockOnHome` defaults to `false`; `[•••]` embeds inside the island during Peek / Always-Visible Fullscreen apps; `HOME`/`FULL`/`WINDOWED` badge toggles display mode).
- Preserves tablet auto-hide (`tabletAlwaysVisible = false`) with `StatusBarPeekTrigger` pull-down peek overlay and floating `[•••]` trigger; `tabletAlwaysVisible = true` keeps the unified 44px bar visible outside Game Mode / true fullscreen (`tabletSlimHeight` / `tabletHorizontalMargin` retained in Nix schema for compatibility).

### Dock Customization, Reorder & Drag-to-Split (`shell/surfaces/Dock.qml`, `shell/services/DockController.qml`, `shell/core/DockReorderModel.js`)
- Pinned apps persist in `stateData.dock.pinned` (seeded from `Config.dock.pinnedApps`) and can be pinned/unpinned from the Home drawer or Dock context menu.
- Gesture classification (`classifyDockGesture`) separates long-press (`REORDER_HOLD_MS = 320`) horizontal slide reordering (`REORDER_MIN_DX_PX = 10`) from upward drag-to-split (`REORDER_CANCEL_UP_PX = 24`).
- `Dock` force-hides in Game Mode, reactively tracks `activeWorkspaceId`, and keeps `tooltipWindow` and `dragGhostWindow` input-transparent (`mask: Region {}`, `WlrKeyboardFocus.None`).

### Home Folder Tabs, Semi-Transparent Drawer & Long-Press Menu (`shell/surfaces/HomeScreenContent.qml`, `shell/core/HomeDrawerModel.js`)
- Preserves the upper widget band (`1.15fr 1fr 1fr` landscape; 2-col + compact full-width media portrait) with Clock, Calendar (backed by `ClockCalendarService`), and MPRIS widgets.
- Physically joined folder tabs (`ALL`, `DEV`, `NET`, `MEDIA`, `GAMES`, `ANDROID`) sit atop a semi-transparent (`drawerFill`, zero blur), vertically scrollable, lexicographically sorted (A→Z) app grid. Active tab uses `openBottom` aligned with the drawer body's `topGapStart`/`topGapEnd` cutout so active tab and drawer form one continuous mineral plate.
- **Looping horizontal swipe**: `classifyDrawerSwipe` (`SWIPE_MIN_DX = 56`, `SWIPE_RATIO = 1.35`) + `stepTabLoop` cycle visible tabs seamlessly.
- **Long-press context menu** (`drawerContextMenuItems`, localized EN/JA via `Strings.js`): Open in Split View, Open in Slide Over, Open Floating, Pin/Unpin Dock, and for Android container apps (`isAndroid`, Waydroid or Droidloom): Uninstall (styled in `dangerOxide`).

### Secondary Surfaces, Connectivity & Session Overlays
- `ControlCenter` (`IpadosControlCenterGrid`), `QuickSettingsShade`, `QuickSettingsTileGrid`, `QuickSlidersAndMixer`, `ConnectivityDrawers`, `WifiDrawer`, `BluetoothDrawer`, `TailscaleDrawer`, `NotificationShade`, `NotificationToasts`, `CalendarPopover`, `TailscalePopup`, `AttosJobsPanel`, `Launcher`, `RecentsOverview`, `WindowSwitcher`, `ClipboardPanel`, `QuickNotePanel`, `SessionMenu`, `PolkitDialog`, `CheatSheetOverlay` (`help`), `SessionTouchKeyboard`, `SplitPartnerPicker`, `SplitDivider`, `SlideOverBar`, `MultitaskMenu`, `OsdOverlay`, `ScreenshotPreviewToast`, `AppLaunchOverlay`, `WallpaperLayer`, `SnapPreviewOverlay`, and `ExtraDimOverlay` all use Architectural Mineral matte chamfered surfaces with zero blur and zero pill radii.
- **Wi-Fi Scanner Lease Guards**: `NetworkService` enforces a 25 s `scanLeaseTimer` (`scanLeaseMs = 25000`), `setScanning(active)` / `stopScan()`, and device-swap/destruction cleanup. Both `ControlCenter` (`wifiDrawerScanning = active && activeTab === "main" && activeSubView === "wifi"`) and `QuickSettingsShade` (`wifiDrawerScanning = active && activeSubView === "wifi"`) reactively start and stop scanning strictly while the Wi-Fi sub-view is open.
- **Shutdown Inhibitors / `AttosJobsPanel`**: Displays `ATTOS-JOBS` controls when `integrations.attosJobs.enabled = true`, or switches to read-only `SHUTDOWN INHIBITORS` (`systemd-logind` `ListInhibitors`) hiding `attos-jobs`-only mutation controls (Pause/Resume/Stop).
- **`PolkitDialog` (`shell/surfaces/PolkitDialogContent.qml`)**: Chamfered authentication card supporting both tactile 3×4 `PinKeypad` and mineral password input with one-tap mode switching and `SessionTouchKeyboard` / `OskAutoService` focus integration.

### Standalone Native Applications (`apps/`, `shell/surfaces/{files,sysmon,settings,clockcalendar}/`)
- **Files (`FilesAppView`, `FilesPane`, `FilesSidebar`, `FilesInspector`, modals)**: 3-mode responsive layout (`sidebar` / `rail` / `drilldown`), tab bar with scheme-colored top spark (`chalkSurface` local, `sparkAmber` archive, `steelBlue` OpenCloud, `safeChalk` SFTP/SMB/WebDAV, `dangerOxide` trash), modal `--pick-file` header bar, and **Split Pane Focus Indicators**: each `FilesPane` carries a pane-wide passive `TapHandler` (`filesPaneTapHandler`) so tapping empty space focuses that pane, distinguishing unfocused panes with a recessed `flintWell` backdrop vs `flintBase` on the active pane, a 2px top `sparkAmber` focus bar (`filesPaneFocusBar`), a 1px perimeter `sparkAmber` border (`filesPaneFocusFrame`), and a `filesSplitPaneHeader` strip with an amber `Active` / muted `Left`/`Right` `InlayBadge`.
- **Clock & Calendar (`ClockCalendarView` & workspaces)**: 3-mode responsive layout (`desktop >= 960px`: 212px Left Rail + Main Workspace + 320px Right Context Pane; `split 520..959px`: 52px SVG icon rail + stacked workspace; `slideover < 520px`: 44px compact header + active timer mini-strip + 54px 5-tab bottom bar). The Left Rail holds strictly the 5 workspaces (`calendar`, `world`, `alarms`, `timers`, `stopwatch`) plus the `Bedside StandBy` CTA; the live sync status badge and `Sources & CalDAV` button reside inside `CalendarWorkspace`. `AlarmsWorkspace` renders an enlarged Hero Card (`224px` Desktop/Split, `184px` Slide Over) with a single current-time `MineralAnalogClock` (`188px` / `140px`) and bold `56px` / `40px` tabular digital readout paired with digital-only alarm cards. `EventAndSyncDialog` manages event CRUD, `.ics` import confirmation, and CalDAV/Webcal/Local source management with keyring credential storage. `StandByOverlay` provides full-bleed bedside clock mode with `nightDim`.
- **System Monitor (`SysmonAppView`)**: 3-mode responsive layout (`sidebar` / `rail` / `drilldown`) with a compact live-telemetry top strip (process search lives strictly inside `ProcessesPage`), 5 tabs (`overview`, `resources`, `processes`, `storage`, `cleanup`), and tablet-scaled `SysmonAppModel.uiMetrics`.
- **Settings (`SettingsView` / `SettingsWindow`)**: Replaced legacy `SettingsPanel`. 3-mode responsive 7-category UI (`display`, `audio`, `network`, `appearance`, `shell`, `tablet`, `system`) with live search (`Ctrl+F` / `/`), override-only filter, per-page and global reset to Nix defaults, wallpaper gallery/native picker, and reorderable Quick Settings tile editor. Runs inside live shell `SettingsWindow` by default (sharing live shell services) or standalone via `pale-flint-apps --app settings`.

### Auth Stack: Lock Screen, Isolated Lock Unit & Greeter
- `AuthScreenScaffold`: matte `flintWell` backdrop with inset chamfered `flintBase` plate (`chamferLg`, `insetHairline: true`), zero blur, preserving keyboard forwarding, touch keyboard offset math, and `PowerActions` placement.
- `ClockHero`, `PinKeypad`, `PowerActions`, `UserAvatar`, `TouchKeyboard`: chamfered mineral auth primitives; `PowerActions` invokes `systemctl suspend|reboot|poweroff` directly; `AuthState.js` keeps neutral defaults (`enablePinPad = false`, `autoSubmitPin = false`, `maxPinLength = 6`) and re-syncs cleanly on `Config.reloaded`.
- `LockScreen` & isolated `shell/lock.qml` (`pale-flint-lock.service`): preserves `WlSessionLock`, `PamAuthService`, two-stage cover/auth flow, privacy-aware notification summary (`lock-snapshot.json`), MPRIS controls, Clock/Alarm/Timer HUD (masking labels when `hideNotificationContent = true`), and power menu modal. Isolated execution keeps `ext-session-lock-v1` alive across `shell.qml` restarts, re-arms up to 3 times in 10 s on unexpected exit while Hyprland reports locked (falling back in-process afterward), orders cleanly before `wayland-session-shutdown.target`, guards duplicate reboot/poweroff actions with `pendingPowerAction` (15 s clear timer + centered non-interactive `lockPendingPowerOverlay`), and refreshes `pale-flint-user-wake-ts` via `pale-flint-power-toggle --user-wake` (bounded by 1000 ms `unlockQuitTimer`) alongside `shell.qml`'s `onLockReleased` wake/peek cancellation.
- `GreeterView` & `shell/greeter.qml`: shares `AuthScreenScaffold`, adds multi-user discovery chips (`UserDiscovery.js`) + `OTHER` username editor, session chips via `InlayBadge`, `PALE_FLINT_GREETER_*` and `/etc/pale-flint/greeter.json` config, `sleep-watch`, `IdleMonitor` DPMS/suspend, and Hyprland `.lua`/`.conf` launcher generation (`PALE_FLINT_GREETER_CONFIG_FORMAT`). `services.pale-flint-greeter.theme.palette` defaults to `"architectural-mineral"`.

## 4. Android Container Integration (Waydroid-Native)

- Control plane: `pale-flint-android-ctl` is the single Waydroid helper (session `start`/`stop`, `waydroid-container.service` lifecycle, display preset and `multiWindows` persist properties, package listing, and `waydroid app remove <pkg>` uninstall). Package names are validated against `^[A-Za-z0-9._-]+$` (non-empty, no leading `-`, max 255 chars).
- Service wrapper: `shell/services/DroidloomService.qml` is gated by `tablet.android.enable` and monitors `tablet.android.unitName` (default `waydroid-container.service`) through `pale-flintd` `systemd.watch` or a `systemctl` fallback, staying inert when `tablet.android.enable = false`.
- **Waydroid**: system unit `waydroid-container.service`, CLI `waydroid session start|stop`, exported `.desktop` entries `~/.local/share/applications/waydroid.*.desktop` (`X-WayDroid-App`), and package uninstall via `waydroid app remove <pkg>`.
- **Configuration surface (`tablet.android.*`)**: `enable`, `provider = "waydroid"`, `multiWindows` (default `true`), `displayPreset` (`native` | `balanced` | `performance`, default `native`), `displayWidth` / `displayHeight` (`nullOr ints.positive`, `null` derives the surface from the panel), `autoStartOnLaunch` (default `true`), `unitName`, `desktopDir`, `showAndroidBadge`, and `notificationAppPatterns`. The legacy `tablet.droidloom.*` options were removed and Home Manager emits only the `tablet.android` object.
- **Badge gating**: Home Screen (`showAndroidBadge`, plus the drawer tab gated by `tablet.android.enable`), Dock, Launcher, App Launch Overlay, Notification Shade, and Lock Screen read `Config.tablet.android.showAndroidBadge !== false`, defaulting to visible when the object is absent.
- **Hidden-app audio muting**: `BackgroundAudioService` mutes Waydroid (Android) PipeWire streams while no Android app window is visible and unmutes them as soon as a matching Android window becomes visible, mirroring `tablet.muteHiddenApps` for native apps. Android visibility matching recognizes both per-app Waydroid toplevels (`waydroid.<pkg>`) and the full-UI container toplevel (`Waydroid`), so Android audio stays unmuted while either form is visible. Waydroid streams are tracked per PipeWire node ID within the current shell session: when an Android window becomes visible and a ready Waydroid PipeWire stream is already muted before that stream ID has been observed visible in this session (for example a stale mute surviving a shell restart or crash), the service unmutes it on its first visible evaluation. Explicit user mutes applied to that stream while an Android window is visible remain respected for the current shell session, including across `muteHiddenApps` or tablet-profile toggles. `futaba` OSK feedback audio streams are excluded from hidden-app muting and are never muted by this service.
- **Greeter session fix**: `shell/greeter.qml` scans `Config.greeter.sessionDirs` first (the Home Manager greeter module prepends `services.displayManager.sessionData.desktops/share/wayland-sessions`) so the packaged `pale-flint.desktop` (`Name=Hyprland (pale-flint)`) wins over a distro `hyprland.desktop`; `SessionDiscovery` drops `Hidden=true` / `NoDisplay=true` entries before de-duplicating by `Name=`, and `greeter.defaultSession` defaults to `"Hyprland (pale-flint)"`.

## 5. Multi-Process & Layered Architecture

1. **Core Layer (`shell/core/`)**: Pure-JS models (zero Quickshell imports, Qt 6 `QVariantList`-safe via `ListUtil.js`, offscreen-tested by `qmltestrunner`), plus singletons/types `Config` (+ `ConfigOverrideModel.js`), `Profile`, `Theme`, `ThemePalettes.js`, `ThemeTokens.js`, `MotionTokens.js`, `ChamferGeometry.js`, `Strings.js`, `FutabaSync`, `CommandRunner`, and `IpcRouter` (Unix `SocketServer` + `IpcHandler`).
2. **Compositor Layer (`shell/compositor/`)**: `CompositorAdapter` selecting `HyprlandAdapter` (dual Lua/legacy IPC via `HyprlandLua.js` & `HyprlandCompat.js`, toplevel normalization in `ToplevelModel.js` distinguishing client-only fullscreen from compositor true fullscreen, layout-aware Split View, non-clobbering decoration snapshots) or `MockAdapter` (`PALE_FLINT_COMPOSITOR=mock`).
3. **Companion Go Daemon (`daemon/`, `pale-flintd`)**: Multiplexed NDJSON Unix-socket RPC + topic pub/sub server (`daemon/internal/server`) hosting `logind`, `osk`, `sensor`, `convergence`, `tailscale`, `systemd`, `sysmon`, `clipboard`, `files`, `remote` (SFTP/SMB2/WebDAV + secret-tool/keyring), `opencloud` (+ `files-sync` CLI), `calendar` (RFC 5545/CalDAV/Webcal/JP holidays), and `clock` (alarms/timers/Focus/stopwatch/world/audio/sleep inhibitor).
4. **Compiled App Host (`apps/`, `pale-flint-apps`) & C IPC Client (`cmd/pale-flint-ctl/main.c`)**: C++20 / Qt 6 Quick static QML module `PaleFlint.Native` (`AppHost`, `SingleInstanceServer`, `DaemonBridge`, `ConfigFileWatcher`, `ProcessRunner`, `FilesEntryListModel`, `SysmonProcessListModel`) hosting `FilesMain`, `SysmonMain`, `SettingsMain`, and `ClockCalendarMain`; paired with the POSIX C Unix-socket client `pale-flint-ctl` (and Bash fallback `bin/pale-flint-ctl`).
5. **QML Entrypoints (`shell/`)**: `shell.qml` (user session), `lock.qml` (isolated `pale-flint-lock`), `greeter.qml` (`greetd` login greeter), plus fallback standalone QML entrypoints `files.qml` and `sysmon.qml`.
6. **Helpers & Packaging (`helpers/`, `nix/`, `Makefile`)**: 20 runtime Bash/Python helpers (`pale-flint-*`), Nix flake packages and NixOS / Home Manager / Greeter modules, and `Makefile` non-Nix install.
