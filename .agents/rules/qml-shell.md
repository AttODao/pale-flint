---
trigger: glob
globs: "shell/**"
---

# QML Shell Rules (`shell/**`)

- **Design system (`docs/design.md`)**: Architectural Mineral is dark-only (`architectural-mineral` default; keep legacy `monochrome` / `monochrome-indigo` and `everforest` presets working). Matte Flint plates (`flintBase` `#1E2125`, `flintPlate` `#25292E`, `flintWell` `#141619`), 45° chamfered geometry via `ChamferSurface`, zero backdrop blur, no pill radii (`radius: height / 2`), Pale Chalk active inlays (`#E6E5E0` / `#181A1D` ink), and Warm Spark Amber notches (`#E0A35C`). Preserve original colored app icons in `AppIcon`.
- **Semi-transparency without blur**: Only `drawerFill`, `tabIdleFill`, and modal `scrim` use alpha; never add blur effects to them or to `LockScreen`.
- **Typography**: All `font.pixelSize` literals MUST be integers — `flake.nix` `checks.qml-lint` fails on `font.pixelSize: <float>`. Use tabular monospace (`font.features: ({ "tnum": 1 })`) for numeric readouts/clocks/counters and avoid emoji glyphs as UI icons.
- **Touch & navigation**: Target ≥48 px touch targets on `tablet` (`Profile.minTouchTarget`). Never rely on pointer hover/leave to auto-hide overlays; dismiss via `PopupScrim`, swipe, app launch, or timeout. Bottom-anchored surfaces must clear `navBarHeight` (52 px when 3-button nav bar is active).
- **Shaders**: `ChamferSurface.qml` uses `chamfer.frag.qsb` compiled from `shell/components/shaders/chamfer.frag` via `qsb --glsl "100 es,120,150" --hlsl 50 --msl 12`, falling back to `QtQuick.Shapes` when absent or when `PALE_FLINT_CHAMFER_FALLBACK=1`. Do not commit `.qsb` files.
- **Pure-JS models & `qmldir`**: Register new QML/JS modules in the directory's `qmldir` (`core/`, `compositor/`, `components/`, `services/`, `surfaces/` and subdirs). Keep `shell/core/*.js` models free of `Quickshell` / `QtQuick` imports so `qmltestrunner` runs offscreen with `tests/qml/stubs/Quickshell/`. Avoid `Array.isArray(...)` on Qt 6 `QVariantList` values (`nix/checks.nix` explicitly rejects it in `SysmonAppModel.js` and `FilesAppModel.js`).
- **Localization & state**: Add user-facing microcopy in both `en` and `ja` in `shell/core/Strings.js` (zero Quickshell imports). Persist runtime UI toggles only to `stateData` (`state.json`), never to `config.json`.
- **Verification**: Run `devenv shell -- lint` and `devenv shell -- test` (or `nix flake check` for `qml-lint` + `qml-tests`). For layout/visual/Hyprland changes, run `tests/headless/run-hyprland-suite.sh` on `attodesk`.
