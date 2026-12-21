# pale-flint — Architecture & Design System (Architectural Mineral v2)

- **Approved Visual Reference**: [docs/mock/pale-flint-v6.html](mock/pale-flint-v6.html)
- **Historical Reference (v1)**: [docs/mock/pale-flint-v2.html](mock/pale-flint-v2.html)
- **License**: `GPL-3.0-or-later`

## 1. Visual Language (Architectural Mineral — Dark-Only)

`pale-flint` uses the **Architectural Mineral** dark-only design language: solid matte Flint plates, sunken mineral wells, crisp 45° chamfered geometry rendered with `QtQuick.Shapes`, Pale Chalk inverted active inlays, single-pixel hairlines, and surgical Warm Spark Amber focus/status notches.

Core rules:
- **Dark-only default (`architectural-mineral`)**: Light/Dark theme toggles are removed from UI surfaces (`SettingsPanel`, `IpadosControlCenterGrid`, `QuickSettingsTileGrid`). Legacy `monochrome` / `monochrome-indigo` and `everforest` presets remain supported in `ThemePalettes.js` and Nix module normalization for compatibility.
- **Matte plates, zero blur**: Primary surfaces use solid matte colors with no backdrop blur or glassmorphism. Only the Home app drawer (`drawerFill`: `rgba(30, 33, 37, 0.72)`), inactive folder tabs (`tabIdleFill`: `rgba(20, 22, 25, 0.84)`), and modal dim scrims (`scrim`: `rgba(12, 14, 16, 0.48)`) are semi-transparent — strictly without blur so the wallpaper remains visible underneath.
- **45° chamfered geometry**: No full-pill (`radius: height / 2`) hacks on bars, badges, sliders, dock chassis, buttons, or auth keypads.
- **Colored app icons in chamfered frames**: Original colored Papirus / Android icons are preserved untouched inside chamfered `AppIcon` frames (no monochrome/grayscale filters).
- **Tabular monospace telemetry**: Numeric readouts, clocks, percentages, workspace indices, and counters enforce `font.features: ({ "tnum": 1 })` using `Config.theme.fonts.mono` (`"Inconsolata Nerd Font Mono"` default). UI sans preserves `Config.theme.fonts.sans` (`"Noto Sans CJK JP"` default). All `font.pixelSize` values are integers.
- **No emoji glyphs as UI icons**: UI chrome uses monochrome Nerd Font / stroke glyphs or uppercase monospace labels.

### Color Tokens (`architectural-mineral`, `shell/core/ThemePalettes.js`)

| Token | Value | Role |
|---|---|---|
| `flintBase` | `#1E2125` | StatusBar shell, Dock chassis, primary dark plates, auth cards |
| `flintPlate` | `#25292E` | Elevated clusters, inactive buttons, keypad digits, dark widgets |
| `flintWell` | `#141619` | Recessed trays: workspace slots, telemetry wells, slider channels, inputs, auth backdrop well |
| `drawerFill` | `#b81e2125` | `rgba(30, 33, 37, 0.72)` — Home app drawer body & active tab (zero blur) |
| `tabIdleFill` | `#d6141619` | `rgba(20, 22, 25, 0.84)` — Inactive Home drawer folder tabs (zero blur) |
| `chalkSurface` | `#E6E5E0` | Active inlaid badges/tiles, pressed keycaps, inverted primary highlights |
| `chalkText` | `#EAE9E4` | Primary text and icons on Flint |
| `flintTextMuted` | `#8E959F` | Secondary labels, inactive workspace numbers, dates, ticks |
| `inkFaint` | `#828A95` | Subtle accessible labels (>= 4.63:1 on `flintBase`, >= 5.19:1 on `flintWell`) |
| `inkOnChalk` | `#181A1D` | Text and icons inside Pale Chalk inlays |
| `hairlineOuter` | `#383E47` | 1px architectural outer stroke |
| `hairlineInner` | `#2D323A` | 1px inner inset bevel hairline and rules |
| `wellBorder` | `#0C0E10` | Top/left recessed edge shadow for wells |
| `wellCatchlight` | `#2B3038` | Bottom/right catchlight edge for recessed wells |
| `sparkAmber` | `#E0A35C` | Focus edges, active corner notches, sparklines, charging bolt, progress accents |
| `sparkDim` | `#5A462F` | Subtle amber track/grid tint |
| `dangerOxide` | `#E68373` | Destructive text/icon foreground, critical battery, errors |
| `dangerFill` | `#9E3B2E` | Solid destructive button/badge fill |
| `dangerFg` | `#EAE9E4` | Text and icons inside solid `dangerFill` surfaces |
| `scrim` | `#7a0c0e10` | `rgba(12, 14, 16, 0.48)` — Solid dim scrim (NO blur) |

### `futaba` OSK Sync (`~/.config/futaba/colors.conf`)

When `programs.pale-flint.theme.syncFutaba = true`, `FutabaSync` observes `Theme` and atomically writes `colors.conf`. The built-in `TouchKeyboard` used in `LockScreen` and `GreeterView` mirrors the same palette:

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
- **Bar & Island**: Desktop bar `34px` (`islandDrop: 5`), Tablet bar `42px` (`islandDrop: 6`) unified across Windowed, Home, Fullscreen Peek, and Fullscreen Always-Visible modes.
- **Touch targets**: `touchTargetMin` `26px` (desktop) / `44px` (tablet); interactive buttons respect `Profile.minTouchTarget` (`32px` PC / `48px` tablet).
- **Motion**: `snapFastMs: 80` (`Easing.OutCubic`), `panelTransitionMs: 130` (`Easing.OutQuart`), `sliderJumpMs: 90`, `motionEmphasized: 180`, elastic overscroll `DEFAULT_ELASTIC_REBOUND_MS = 320`, `FLICK_DECELERATION = 1800`, `FLICK_MAX_VELOCITY = 3600` (animations drop to `0` under `reducedMotion`).

## 2. Chamfer Primitive Library (`shell/components/`)

Pure geometry helpers live in `shell/core/ChamferGeometry.js` (zero Quickshell imports, unit-tested in `tests/qml/tst_chamfer_geometry.qml`), exporting `clampChamfer`, `chamferPoints`, `insetPoints`, `cornerNotchPoints`, `openBorderSegments`, `pointsToSvgPath`, `segmentsToSvgPath`, `sparklinePoints`, and `segmentRects`.

Core primitives:
- `ChamferSurface`: `QtQuick.Shapes` plate supporting per-corner 45° chamfers (`chamferTL/TR/BL/BR`), `insetHairline`, `topSparkActive` bar, top-right `cornerNotch`, `openBottom` (for joined folder tabs), and `topGapStart`/`topGapEnd` (for joined drawer frame border cutout).
- `RecessedWell`: sunken `flintWell` tray with `wellBorder` top/left edge and `wellCatchlight` bottom/right catchlight (optional chamfered corners).
- `InlayBadge`: compact chamfered badge/chip with tabular uppercase mono text; supports Pale Chalk active inlay, `sparkAmber` corner notch, click handling, and `maxWidth` truncation.
- `SparklineReadout`: live telemetry sparkline rendered via `ChamferGeometry.sparklinePoints`.
- `SegmentedMeter`: discrete chamfered/flat segmented level meter via `ChamferGeometry.segmentRects`.
- `ChannelSlider`: matte `flintWell` recessed slider channel with chamfered `chalkSurface` fill and `sparkAmber` indicator edge (replacing pill sliders).
- `MediaMiniCluster`: compact mineral media readout/transport cluster for the Stepped Center Island.
- Updated wrappers/components: `Surface` (delegates to `ChamferSurface`), `IconButton` (chamfered with `tonal`/`accent`/`ghost`/`danger`), `ToggleTile`, `PillSlider` / `VerticalPillSlider`, `SegmentedChoiceRow`, `PopupScrim`, `AppIcon`, `AuthScreenScaffold`, `ClockHero`, `PinKeypad`, `PowerActions`, `UserAvatar`, and `TouchKeyboard`.

## 3. Key Surface Architecture

### StatusBar & Stepped Center Island (`shell/surfaces/StatusBar.qml`, `shell/core/BarLayoutModel.js`)
- 3-zone Architectural Mineral layout with an overhanging Stepped Center Island (`computeIslandDrop`, `computeIslandWidth`, `computeOverhangMaskRect`) embedding `MediaMiniCluster` when no separate center `mpris` module is configured.
- Sparkline visibility collapses gracefully on narrow viewports/portrait (`shouldShowSparklines`).
- Unifies Tablet Home, Fullscreen Peek, Fullscreen Always-Visible, and Windowed modes onto the same 42px `flintBase` strip + `1px` `hairlineOuter` border + `SteppedCenterIsland` (`hideClockOnHome` defaults to `false`; `[•••]` embeds inside the island during Peek / Always-Visible Fullscreen apps; `HOME`/`FULL`/`WINDOWED` badge toggles display mode).
- Preserves tablet auto-hide (`tabletAlwaysVisible = false`) with `StatusBarPeekTrigger` pull-down peek overlay and floating `[•••]` trigger; `tabletAlwaysVisible = true` keeps the unified 42px bar visible outside Game Mode / true fullscreen (`tabletSlimHeight` / `tabletHorizontalMargin` retained in Nix schema for compatibility).

### Dock Customization & Reorder (`shell/surfaces/Dock.qml`, `shell/services/DockController.qml`, `shell/core/DockReorderModel.js`)
- Pinned apps are persisted in `stateData.dock.pinned` (seeded from `Config.dock.pinned`) and can be pinned/unpinned from the Home drawer context menu.
- Gesture classification (`classifyDockGesture`) separates long-press (`REORDER_HOLD_MS = 320`) horizontal slide reordering (`REORDER_MIN_DX_PX = 10`) from upward drag-to-split (`REORDER_CANCEL_UP_PX = 24`).
- Pure helpers (`normalizePinnedList`, `computeInsertIndex`, `moveItem`, `pinApp`, `unpinApp`, `togglePin`) carry zero Quickshell imports.

### Home Folder Tabs, Semi-Transparent Drawer & Long-Press Menu (`shell/surfaces/HomeScreenContent.qml`, `shell/core/HomeDrawerModel.js`)
- Preserves the upper widget band (`1.15fr 1fr 1fr` landscape; 2-col + compact full-width media portrait).
- Replaces paginated icon pages with **physically joined real folder tabs** (`ALL`, `DEV`, `NET`, `MEDIA`, `GAMES`, `ANDROID`) atop a semi-transparent (`drawerFill`, zero blur), vertically scrollable, lexicographically sorted (A→Z) app grid.
- Tab metrics (`tabMetrics(isTablet)`): horizontal `Flickable` prevents truncation in portrait. Active tab uses `openBottom` aligned with the drawer body's `topGapStart`/`topGapEnd` cutout so the active tab and drawer form one continuous mineral plate.
- **Looping horizontal swipe**: `classifyDrawerSwipe` (`SWIPE_MIN_DX = 56`, `SWIPE_RATIO = 1.35`) + `stepTabLoop` cycle `ALL ↔ DEV ↔ NET ↔ MEDIA ↔ GAMES ↔ ANDROID ↔ ALL`.
- **iPadOS-style long-press context menu** (`drawerContextMenuItems`): `Split View で開く`, `Slide Over で開く`, `フローティングで開く`, `Dock に配置` / `Dock から外す`, and for Droidloom apps only (`isAndroid`): `アンインストール` (styled in `dangerOxide`).

### Secondary Surfaces (Dark-Only Mineral)
- Control Center (`IpadosControlCenterGrid`), `QuickSettingsShade`, `QuickSettingsTileGrid`, `QuickSlidersAndMixer`, `WifiDrawer`, `BluetoothDrawer`, `ConnectivityDrawers`, `NotificationShade`, `NotificationToasts`, `CalendarPopover`, `TailscalePopup`, `AttosJobsPanel`, `Launcher`, `RecentsOverview`, `WindowSwitcher`, `ClipboardPanel`, `QuickNotePanel`, `SettingsPanel`, `SessionMenu`, `PolkitDialog`, `OsdOverlay`, `ScreenshotPreviewToast`, `AppLaunchOverlay`, `WallpaperLayer`, and `ExtraDimOverlay` all use Architectural Mineral matte chamfered surfaces with zero blur, zero pill radii, and zero Light/Dark theme toggles.

### Auth Stack: Lock Screen & Greeter
- `AuthScreenScaffold`: matte `flintWell` backdrop with inset chamfered `flintBase` plate (`chamferLg`, `insetHairline: true`), zero blur, preserving keyboard forwarding, touch keyboard offset math, and `PowerActions` placement.
- `ClockHero`: tabular mono clock in `chalkText`, uppercase date in `flintTextMuted`, and a `1px` `hairlineInner` horizontal rule.
- `PinKeypad`: chamfered 3×4 `flintPlate` digit keys (`chamferSm`), Pale Chalk press inlays (`inkOnChalk`), `sparkAmber` corner notch on submit/enter, `dangerOxide` border/shake animation on `errorState` (respecting `reducedMotion`), recessed chamfered password input, and uppercase mono `PASSWORD` / `PIN PAD` mode toggle.
- `PowerActions`: chamfered monochrome icon buttons invoking `systemctl suspend|reboot|poweroff` directly (no `loginctl`).
- `UserAvatar`: chamfered square frame (`chamferMd`, `1px` `hairlineOuter`, optional `sparkAmber` notch) with chamfered image mask (`blurEnabled: false`, no circular halo).
- `TouchKeyboard`: matches `futaba` OSK tokens (`flintBase` tray, `flintPlate` keys, `chalkSurface` special/active keys with `inkOnChalk`, `sparkAmber` accent/notch).
- `LockScreen`: preserves `WlSessionLock`, `PamAuthService`, two-stage cover/auth flow, privacy-aware notification summary, MPRIS controls, and power menu modal; removes `MultiEffect` blur and uses solid `Theme.scrim`.
- `GreeterView` & `shell/greeter.qml`: shares `AuthScreenScaffold`, renders session chips with `InlayBadge`, preserves `PALE_FLINT_GREETER_*` environment variables, `SessionDiscovery`, `sleep-watch`, and `IdleMonitor` rearming. `services.pale-flint-greeter.theme.palette` defaults to `"architectural-mineral"` (with `normalizePalettePreset` compatibility for `"monochrome-indigo"`).

## 4. Droidloom Uninstall Architecture

- Helper script: `helpers/droidloom-uninstall`, packaged as `pale-flint-droidloom-uninstall` in `.#default/bin/`.
- Service wrapper: `shell/services/DroidloomService.qml` validates the Android package name (`^[A-Za-z0-9._-]+$`, non-empty, no leading `-`, max 255 chars), invokes `pale-flint-droidloom-uninstall <pkg>`, refreshes exported extra desktop entries on exit `0`, and surfaces errors via `lastUninstallError` / `uninstallFinished(appId, ok, message)`.
- Discovery: exported `.desktop` entries carry `Categories=X-Droidloom;`, `X-Droidloom-Managed=true`, `X-Droidloom-Package=<pkg>`, and `X-Droidloom-User=<uid>`.

> **Unverified live-daemon detail**: `droidloomctl` in `droidloom-0.1.0-67` does **not** expose an `uninstall` subcommand. Binary strings confirm a JSON `application_action` command on `/run/droidloom/control.sock` with action variants including `uninstall`, `clear_cache`, `clear_data`, and `restrict_background` (fields include `action`, `package`, `user`), but the exact wire framing (newline-delimited JSON) and response envelope (`ok` / `success` / `status` / `error`) have **not** yet been verified against upstream source or a live `droidloomd` daemon. `helpers/droidloom-uninstall` therefore fails loudly (non-zero exit) on missing socket, permission errors, timeouts, empty replies, non-JSON replies, or unconfirmed responses — it never fakes success.

## 5. Layered Architecture

1. **Core Layer (`shell/core/`)**: `Config`, `Profile`, `Theme`, `ThemePalettes.js`, `ThemeTokens.js`, `MotionTokens.js`, `ChamferGeometry.js`, `BarLayoutModel.js`, `DockReorderModel.js`, `HomeDrawerModel.js`, `ListUtil.js`, `FutabaSync`, `Geometry.js`, `IpcRouter`, `SessionDiscovery.js`.
2. **Compositor Layer (`shell/compositor/`)**: `CompositorAdapter` selecting `HyprlandAdapter` (default) or `MockAdapter` (`PALE_FLINT_COMPOSITOR=mock`).
3. **Design-System Components (`shell/components/`)**: mineral chamfer primitives, sliders, tiles, icons, auth components, and connectivity drawers.
4. **Dual Entrypoints**: `shell/shell.qml` (user session) and `shell/greeter.qml` (`greetd` login greeter).
