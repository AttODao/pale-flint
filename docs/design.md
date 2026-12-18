# pale-flint — Architecture & Design System

- **Approved Visual Reference**: [docs/mock/pale-flint-v2.html](mock/pale-flint-v2.html)
- **License**: `GPL-3.0-or-later`

## 1. Visual Language (Monochrome + `#211E55`)

Every surface derives its geometry, tonal elevation, and interaction grammar from established OS design systems:

- **GNOME 48 (Adwaita)**: full-bleed top bar with centered date/clock trigger, tonal surface elevation without glowing card borders, pill Quick Settings tiles, clean session/greeter typography.
- **Android 15 Material 3 / Pixel Tablet**: thick 44 px pill sliders with embedded icon inside the active fill, 56 px full-pill Quick Settings toggles, 40×40 px circular calendar day cells (outline ring for Today, solid `#211E55` circle + 2 px offset focus ring for Selected/Focused, 4 px event dot below numeral), exclusive 52 px bottom inset for 3-button navigation.
- **iPadOS / macOS**: squircle app icons, uncluttered widget alignment (3-column landscape / 2+1 portrait), floating dock, Spotlight-style centered launcher.

### Dark Mode Tokens (Default)

| Token | Value | Role |
|---|---|---|
| `canvas` | `#0E0E10` | Neutral charcoal backdrop |
| `surface` | `rgba(24, 24, 27, 0.86)` (`#18181B`, `0.95` alpha when blur off) | Primary glass panel |
| `surfaceTonal` | `#222226` | Cards, inactive pill tiles, inputs, list items |
| `surfaceHigh` | `#2B2B30` | Hover / elevated tonal layer |
| `surfacePress` | `#34343B` | Pressed state |
| `hairline` | `rgba(255, 255, 255, 0.08)` | Subtle structural divider |
| `hairlineTop` | `rgba(255, 255, 255, 0.12)` | Top specular highlight |
| `accent` | `#211E55` | Active Quick Settings pills, selected calendar day, primary CTA |
| `accentHover` | `#2A266B` | Hover/pressed accent surface |
| `accentFg` | `#F4F4F8` | Text & icon on `#211E55` |
| `trackBg` | `rgba(255, 255, 255, 0.10)` | Slider track background |
| `trackFill` | `#E8E8EE` (`trackFillFg`: `#141418`) | High-contrast monochrome active slider fill |
| `focusRing` | `rgba(244, 244, 248, 0.72)` | 2 px-offset keyboard / calendar focus ring |
| `calEventDot` | `#A1A1AD` | Calendar 4 px event dot |
| `inkHi` / `ink` / `inkMuted` / `inkFaint` | `#F4F4F6` / `#E4E4E8` / `#9898A2` / `#5C5C66` | Neutral monochrome typography |
| `danger` / `dangerBg` / `ok` | `#D46A72` / `rgba(212, 106, 114, 0.16)` / `#6EA88B` | Desaturated semantic status colors |
| `scrim` | `rgba(0, 0, 0, 0.48)` | Modal / overlay dismissal backdrop |

### Light Mode Tokens

| Token | Value | Role |
|---|---|---|
| `canvas` | `#ECECF0` | Neutral soft-gray backdrop |
| `surface` | `rgba(250, 250, 252, 0.86)` (`#FAFAFC`, `0.96` alpha when blur off) | Primary glass panel |
| `surfaceTonal` | `#EDEDF1` | Cards, inactive tiles, inputs |
| `surfaceHigh` | `#E2E2E8` | Hover / elevated tonal layer |
| `surfacePress` | `#D5D5DE` | Pressed state |
| `hairline` | `rgba(18, 18, 22, 0.08)` | Subtle structural divider |
| `hairlineTop` | `rgba(255, 255, 255, 0.85)` | Top specular highlight |
| `accent` / `accentHover` / `accentFg` | `#211E55` / `#2C2870` / `#F7F7FB` | Primary accent |
| `trackBg` / `trackFill` / `trackFillFg` | `rgba(20, 20, 26, 0.09)` / `#211E55` / `#F7F7FB` | Slider track & fill |
| `focusRing` / `calEventDot` | `rgba(33, 30, 85, 0.45)` / `#211E55` | Focus halo & calendar dot |
| `inkHi` / `ink` / `inkMuted` / `inkFaint` | `#121216` / `#1E1E24` / `#64646F` / `#9E9EA9` | Neutral monochrome typography |
| `danger` / `dangerBg` / `ok` | `#B8424C` / `rgba(184, 66, 76, 0.12)` / `#367856` | Desaturated semantic status colors |
| `scrim` | `rgba(14, 14, 20, 0.28)` | Modal / overlay dismissal backdrop |

### `futaba` Auto-Sync (`~/.config/futaba/colors.conf`)

- **Dark**:
  ```ini
  background = #18181b
  key = #f4f4f618
  key_special = #211e55cc
  text = #e4e4e8
  text_special = #9898a2
  accent = #211e55
  ```
- **Light**:
  ```ini
  background = #fafafc
  key = #12121612
  key_special = #211e55
  text = #1e1e24
  text_special = #64646f
  accent = #211e55
  ```

## 2. Layered Architecture

1. **Core Layer (`shell/core/`)**:
   - `Config`: reads declarative `config.json` + merges runtime overrides from `state.json`.
   - `Profile`: derives `activeProfile`, `isTablet`/`isDesktop`/`isLaptop`, `density`, `minTouchTarget`, `interactionMode`, `blurEnabled`, `homeScreenEnabled`, `navBarMode`, `navBarHeight`, `defaultWindowMode`, and `convergenceOverride`.
   - `Theme` + `ThemePalettes.js`: resolves Dark/Light Monochrome + `#211E55`, optional `everforest` preset, and custom JSON `colorOverrides`.
   - `FutabaSync`: observes `Theme` and atomically writes `colors.conf`.
   - `Geometry.js`: pure testable layout math (bottom inset, tablet split geometry, dock peek bounds, calendar grid, responsive column counts).
   - `IpcRouter`: Quickshell `IpcHandler` dispatching `pale-flint-ctl` calls to shell surfaces.
2. **Compositor Layer (`shell/compositor/`)**:
   - `CompositorAdapter`: single compositor contract selecting `HyprlandAdapter` (default) or `MockAdapter` (`PALE_FLINT_COMPOSITOR=mock`).
3. **Design-System Components (`shell/components/`)**:
   - `Surface`, `IconButton`, `PillSlider`, `ToggleTile`, `PopupScrim`, `AppIcon`.
4. **Dual Entrypoints**:
   - `shell/shell.qml`: user session root.
   - `shell/greeter.qml`: `greetd` login greeter sharing core theme and components (Wave 5).
