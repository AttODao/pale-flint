#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Real Headless Hyprland 0.57 integration & live QML UI breakage suite for pale-flint.
# Must be executed on attodesk (e.g., via `heavy run -- bash tests/headless/run-hyprland-suite.sh`).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

HOST_SHORT="$(hostname -s 2>/dev/null || hostname)"
if [[ "$HOST_SHORT" != "attodesk" ]]; then
  echo "run-hyprland-suite.sh: ERROR: must run on 'attodesk' (current host: '${HOST_SHORT}')." >&2
  echo "Run via: heavy run -- bash tests/headless/run-hyprland-suite.sh $*" >&2
  exit 2
fi

OUT_DIR="${OUT_DIR:-$REPO_ROOT/build/hyprland-suite}"
BASELINE_DIR=""
STRICT_LAYOUT=0
SKIP_MATRIX=0
PKG_DIR="${PALE_FLINT_PKG_DIR:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir)
      OUT_DIR="${2:-}"
      shift 2
      ;;
    --baseline)
      BASELINE_DIR="${2:-}"
      shift 2
      ;;
    --strict-layout)
      STRICT_LAYOUT=1
      shift
      ;;
    --skip-matrix)
      SKIP_MATRIX=1
      shift
      ;;
    --pkg-dir)
      PKG_DIR="${2:-}"
      shift 2
      ;;
    *)
      echo "run-hyprland-suite.sh: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

# Ensure required Wayland/graphics/test tools are on PATH via nix shell if missing.
MISSING_TOOLS=0
for tool in labwc wlr-randr wlrctl wtype grim magick foot jq qml; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    MISSING_TOOLS=1
    break
  fi
done

if [[ "$MISSING_TOOLS" == "1" && "${PALE_FLINT_SUITE_REEXEC:-0}" != "1" ]]; then
  echo "run-hyprland-suite.sh: provisioning headless Wayland tools via nix shell..."
  exec nix shell \
    nixpkgs#labwc \
    nixpkgs#wlr-randr \
    nixpkgs#wlrctl \
    nixpkgs#wtype \
    nixpkgs#grim \
    nixpkgs#imagemagick \
    nixpkgs#foot \
    nixpkgs#jq \
    nixpkgs#qt6.qtdeclarative \
    --command env PALE_FLINT_SUITE_REEXEC=1 \
      OUT_DIR="$OUT_DIR" \
      PALE_FLINT_PKG_DIR="$PKG_DIR" \
      bash "$0" \
      --out-dir "$OUT_DIR" \
      ${BASELINE_DIR:+--baseline "$BASELINE_DIR"} \
      $([[ "$STRICT_LAYOUT" == "1" ]] && printf '%s' '--strict-layout') \
      $([[ "$SKIP_MATRIX" == "1" ]] && printf '%s' '--skip-matrix') \
      ${PKG_DIR:+--pkg-dir "$PKG_DIR"}
fi

for req in Hyprland hyprctl labwc wlr-randr wlrctl grim magick jq python3 dbus-run-session qml; do
  if ! command -v "$req" >/dev/null 2>&1; then
    echo "run-hyprland-suite.sh: missing required binary: $req" >&2
    exit 127
  fi
done

if [[ -z "$PKG_DIR" ]]; then
  echo "run-hyprland-suite.sh: building pale-flint package..."
  PKG_DIR="$(nix build --no-link --print-out-paths "${REPO_ROOT}#default")"
fi

if [[ ! -x "${PKG_DIR}/bin/pale-flint" || ! -x "${PKG_DIR}/bin/pale-flint-ctl" ]]; then
  echo "run-hyprland-suite.sh: invalid pale-flint package dir: ${PKG_DIR}" >&2
  exit 1
fi

mkdir -p "$OUT_DIR/matrix" "$OUT_DIR/scenarios"

# Re-exec inner body inside an isolated dbus-run-session with clean session env.
if [[ "${PALE_FLINT_IN_DBUS_SESSION:-0}" != "1" ]]; then
  exec env \
    -u WAYLAND_DISPLAY \
    -u DISPLAY \
    -u HYPRLAND_INSTANCE_SIGNATURE \
    -u DBUS_SESSION_BUS_ADDRESS \
    -u XDG_SESSION_ID \
    PALE_FLINT_IN_DBUS_SESSION=1 \
    PALE_FLINT_SUITE_REEXEC=1 \
    PALE_FLINT_PKG_DIR="$PKG_DIR" \
    OUT_DIR="$OUT_DIR" \
    dbus-run-session -- bash "$0" \
      --out-dir "$OUT_DIR" \
      --pkg-dir "$PKG_DIR" \
      ${BASELINE_DIR:+--baseline "$BASELINE_DIR"} \
      $([[ "$STRICT_LAYOUT" == "1" ]] && printf '%s' '--strict-layout') \
      $([[ "$SKIP_MATRIX" == "1" ]] && printf '%s' '--skip-matrix')
fi

# ==================== ISOLATED HEADLESS STACK ====================
# Short XDG_RUNTIME_DIR avoids exceeding 108-byte UNIX sun_path limit on Hyprland .socket2.sock.
RUNTIME_DIR="/tmp/h$$"
mkdir -p "$RUNTIME_DIR" "$RUNTIME_DIR/cfg" "$RUNTIME_DIR/state" "$RUNTIME_DIR/cache" "$RUNTIME_DIR/home"
chmod 700 "$RUNTIME_DIR"

export PATH="${PKG_DIR}/bin:${PATH}"
export XDG_RUNTIME_DIR="$RUNTIME_DIR"
export XDG_CONFIG_HOME="$RUNTIME_DIR/cfg"
export XDG_STATE_HOME="$RUNTIME_DIR/state"
export XDG_CACHE_HOME="$RUNTIME_DIR/cache"
export HOME="$RUNTIME_DIR/home"
export PALE_FLINT_COMPOSITOR=hyprland
export PALE_FLINT_TEST_IPC=1
export PALE_FLINT_NO_AUDIO=1
export QML_XHR_ALLOW_FILE_READ=1
export QML_XHR_ALLOW_FILE_WRITE=1

LABWC_PID=""
HYPR_PID=""
DAEMON_PID=""
SHELL_PID=""
EXTRA_PIDS=()

cleanup() {
  set +e
  local uid
  uid="$(id -u)"
  for pid in "${EXTRA_PIDS[@]}" "$SHELL_PID" "$DAEMON_PID" "$HYPR_PID" "$LABWC_PID"; do
    if [[ -n "$pid" ]]; then
      pkill -TERM -u "$uid" -P "$pid" 2>/dev/null || true
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  if [[ -n "${RUNTIME_DIR:-}" ]]; then
    pkill -TERM -u "$uid" -f "${RUNTIME_DIR}/" 2>/dev/null || true
  fi
  sleep 0.4
  for pid in "${EXTRA_PIDS[@]}" "$SHELL_PID" "$DAEMON_PID" "$HYPR_PID" "$LABWC_PID"; do
    if [[ -n "$pid" ]]; then
      pkill -KILL -u "$uid" -P "$pid" 2>/dev/null || true
      if kill -0 "$pid" 2>/dev/null; then
        kill -KILL "$pid" 2>/dev/null || true
      fi
    fi
  done
  if [[ -n "${RUNTIME_DIR:-}" ]]; then
    pkill -KILL -u "$uid" -f "${RUNTIME_DIR}/" 2>/dev/null || true
  fi
  rm -rf "$RUNTIME_DIR"
}
trap cleanup EXIT

# Initial pale-flint config (tablet profile so HomeScreen is active for S1-S3)
mkdir -p "$XDG_CONFIG_HOME/pale-flint" "$XDG_CONFIG_HOME/labwc" "$XDG_CONFIG_HOME/hypr"
cat > "$XDG_CONFIG_HOME/pale-flint/config.json" <<'EOF'
{
  "profile": "tablet",
  "convergence": {
    "autoSwitch": false,
    "override": "auto"
  },
  "theme": {
    "mode": "dark",
    "reducedMotion": true
  },
  "wallpaper": {
    "mode": "builtin"
  },
  "tablet": {
    "displayMode": "fullscreen",
    "homeScreenEnabled": true,
    "navBarMode": "gestures",
    "gameMode": {
      "enable": true,
      "autoOnFullscreen": false,
      "suppressToasts": true
    }
  }
}
EOF

cat > "$XDG_CONFIG_HOME/labwc/rc.xml" <<'EOF'
<?xml version="1.0"?>
<labwc_config>
  <core><decoration>client</decoration></core>
  <windowRules>
    <windowRule identifier="*">
      <action name="Maximize"/>
    </windowRule>
  </windowRules>
</labwc_config>
EOF

# 1. Start outer headless labwc (advertises xdg_wm_base v6 + linux-dmabuf v4 for Aquamarine 0.16)
WLR_BACKENDS=headless \
WLR_RENDERER=gles2 \
WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128 \
WLR_LIBINPUT_NO_DEVICES=1 \
WLR_NO_HARDWARE_CURSORS=1 \
labwc -C "$XDG_CONFIG_HOME/labwc" >"$OUT_DIR/labwc.log" 2>&1 &
LABWC_PID=$!

OUTER_WL=""
for _ in $(seq 1 60); do
  for sock in "$RUNTIME_DIR"/wayland-*; do
    if [[ -S "$sock" ]]; then
      OUTER_WL="$(basename "$sock")"
      break 2
    fi
  done
  if ! kill -0 "$LABWC_PID" 2>/dev/null; then
    echo "run-hyprland-suite.sh: outer labwc exited prematurely:" >&2
    cat "$OUT_DIR/labwc.log" >&2
    exit 1
  fi
  sleep 0.1
done

if [[ -z "$OUTER_WL" ]]; then
  echo "run-hyprland-suite.sh: timed out waiting for outer labwc Wayland socket" >&2
  cat "$OUT_DIR/labwc.log" >&2
  exit 1
fi

WAYLAND_DISPLAY="$OUTER_WL" wlr-randr --output HEADLESS-1 --custom-mode 1660x1220@60Hz

# 2. Start inner real Hyprland 0.57+ with Lua config
HYPR_CFG="$XDG_CONFIG_HOME/hypr/hyprland.lua"
cat > "$HYPR_CFG" <<'EOF'
hl.monitor({
  output = "WAYLAND-1",
  mode = "1660x1220@60",
  position = "0x0",
  scale = 2,
})
hl.config({
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    force_default_wallpaper = 0,
  },
  animations = {
    enabled = false,
  },
  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})
hl.bind("SUPER + Q", hl.dsp.window.close())
EOF

WAYLAND_DISPLAY="$OUTER_WL" \
HYPRLAND_NO_SD_NOTIFY=1 \
HYPRLAND_NO_SD_VARS=1 \
HYPRLAND_NO_CRASHREPORTER=1 \
Hyprland -c "$HYPR_CFG" >"$OUT_DIR/hyprland.log" 2>&1 &
HYPR_PID=$!

HYPR_SIG=""
for _ in $(seq 1 80); do
  for sock in "$RUNTIME_DIR"/hypr/*/.socket.sock; do
    if [[ -S "$sock" ]]; then
      HYPR_SIG="$(basename "$(dirname "$sock")")"
      break 2
    fi
  done
  if ! kill -0 "$HYPR_PID" 2>/dev/null; then
    echo "run-hyprland-suite.sh: inner Hyprland exited prematurely:" >&2
    cat "$OUT_DIR/hyprland.log" >&2
    exit 1
  fi
  sleep 0.15
done

if [[ -z "$HYPR_SIG" ]]; then
  echo "run-hyprland-suite.sh: timed out waiting for Hyprland IPC socket" >&2
  cat "$OUT_DIR/hyprland.log" >&2
  exit 1
fi

INNER_WL=""
for _ in $(seq 1 60); do
  for sock in "$RUNTIME_DIR"/wayland-*; do
    if [[ -S "$sock" ]]; then
      b="$(basename "$sock")"
      if [[ "$b" != "$OUTER_WL" ]]; then
        INNER_WL="$b"
        break 2
      fi
    fi
  done
  sleep 0.1
done

if [[ -z "$INNER_WL" ]]; then
  echo "run-hyprland-suite.sh: timed out waiting for inner Hyprland Wayland socket" >&2
  cat "$OUT_DIR/hyprland.log" >&2
  exit 1
fi

export HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG"
export WAYLAND_DISPLAY="$INNER_WL"
export QT_QPA_PLATFORM=wayland

# 3. Start pale-flintd daemon (if packaged) and pale-flint shell
if [[ -x "${PKG_DIR}/bin/pale-flintd" ]]; then
  pale-flintd >"$OUT_DIR/pale-flintd.log" 2>&1 &
  DAEMON_PID=$!
fi

pale-flint >"$OUT_DIR/quickshell.log" 2>&1 &
SHELL_PID=$!

# Helper functions
ctl() {
  PALE_FLINT_NO_FALLBACK=1 pale-flint-ctl "$@"
}

debug_state() {
  ctl debug state
}

debug_layout() {
  ctl debug layout
}

wait_shell_ready() {
  for _ in $(seq 1 100); do
    if ! kill -0 "$SHELL_PID" 2>/dev/null; then
      echo "run-hyprland-suite.sh: pale-flint exited prematurely:" >&2
      cat "$OUT_DIR/quickshell.log" >&2
      return 1
    fi
    local st
    st="$(debug_state 2>/dev/null || true)"
    if [[ -n "$st" ]] && printf '%s' "$st" | jq -e '.ok == true and .hyprlandReady == true and .monitorCount >= 1' >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.15
  done
  echo "run-hyprland-suite.sh: timed out waiting for pale-flint debug state readiness" >&2
  return 1
}

check_png_nonblank() {
  local png="$1"
  local sd
  sd="$(magick identify -format '%[fx:standard_deviation]' "$png" 2>/dev/null || echo "0")"
  python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) >= 0.005 else 1)' "$sd"
}

wait_client_by_title() {
  local pat="$1"
  local tries="${2:-60}"
  for _ in $(seq 1 "$tries"); do
    local addr
    addr="$(hyprctl -j clients 2>/dev/null | jq -r --arg p "$pat" '.[] | select((.title // "" | test($p; "i")) or (.class // "" | test($p; "i"))) | .address' | head -n1)"
    if [[ -n "$addr" ]]; then
      printf '%s\n' "$addr"
      return 0
    fi
    sleep 0.15
  done
  return 1
}

wait_client_gone() {
  local addr="$1"
  for _ in $(seq 1 50); do
    if ! hyprctl -j clients 2>/dev/null | jq -e --arg a "$addr" '.[] | select(.address == $a)' >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done
  return 1
}

set_viewport() {
  local w="$1"
  local h="$2"
  local scale="$3"
  local profile="$4"
  WAYLAND_DISPLAY="$OUTER_WL" wlr-randr --output HEADLESS-1 --custom-mode "${w}x${h}@60Hz"
  hyprctl eval "hl.monitor({ output = 'WAYLAND-1', mode = '${w}x${h}@60', position = '0x0', scale = ${scale} })" >/dev/null 2>&1 \
    || hyprctl keyword monitor "WAYLAND-1,${w}x${h}@60,0x0,${scale}" >/dev/null 2>&1 \
    || true
  ctl profile set "$profile"
  sleep 0.6
}

set_theme_preset() {
  local preset="$1"
  local cfg="$XDG_CONFIG_HOME/pale-flint/config.json"
  local tmp_cfg="${cfg}.tmp"
  jq --arg p "$preset" '.theme.preset = $p' "$cfg" > "$tmp_cfg"
  mv "$tmp_cfg" "$cfg"
  ctl config reload
}

# Scenario tracking
S1_OK=false; S1_NOTE=""
S2_OK=false; S2_NOTE=""
S3_OK=false; S3_NOTE=""
S4_OK=false; S4_NOTE=""
SUITE_FAIL=0

echo "=== Waiting for pale-flint on real Hyprland ($HYPR_SIG, $INNER_WL) ==="
wait_shell_ready

# ==================== S1: Startup & Readiness ====================
echo "=== S1: Startup & Readiness ==="
S1_STATE="$(debug_state)"
printf '%s\n' "$S1_STATE" > "$OUT_DIR/scenarios/s1-state.json"
hyprctl -j layers > "$OUT_DIR/scenarios/s1-layers.json"
grim "$OUT_DIR/scenarios/s1-startup.png"

S1_ERR=""
if ! kill -0 "$SHELL_PID" 2>/dev/null; then
  S1_ERR="pale-flint not alive"
elif ! printf '%s' "$S1_STATE" | jq -e '.compositor == "hyprland" and .hyprlandReady == true and .monitorCount >= 1 and .activeWorkspace != null and .homeVisible == true' >/dev/null 2>&1; then
  S1_ERR="debug state check failed: $S1_STATE"
elif ! jq -e '[.. | objects | .namespace? // empty] | any(startswith("pale-flint") or length > 0)' "$OUT_DIR/scenarios/s1-layers.json" >/dev/null 2>&1; then
  S1_ERR="no shell layers found in hyprctl layers"
elif ! check_png_nonblank "$OUT_DIR/scenarios/s1-startup.png"; then
  S1_ERR="s1-startup.png is blank"
elif grep -qE '(^ERROR:|wl_display.*error|Protocol error)' "$OUT_DIR/quickshell.log"; then
  S1_ERR="quickshell.log contains ERROR or wl_display protocol error"
fi

if [[ -z "$S1_ERR" ]]; then
  S1_OK=true
  S1_NOTE="hyprlandReady=true, monitors=$(printf '%s' "$S1_STATE" | jq -r '.monitorCount'), homeVisible=true"
  echo "S1 PASS: $S1_NOTE"
else
  S1_NOTE="$S1_ERR"
  SUITE_FAIL=1
  echo "S1 FAIL: $S1_ERR" >&2
fi

# ==================== S2: Real App + Recents Close Lifecycle x3 ====================
echo "=== S2: Real App + Recents Close Lifecycle x3 ==="
S2_ERR=""
for iter in 1 2 3; do
  PROBE_LOG="$OUT_DIR/scenarios/s2-probe-${iter}.jsonl"
  bash "${SCRIPT_DIR}/run-input-probe.sh" "$PROBE_LOG" &
  PROBE_PID=$!
  EXTRA_PIDS+=("$PROBE_PID")

  ADDR="$(wait_client_by_title "pale-flint-input-probe" 60 || true)"
  if [[ -z "$ADDR" ]]; then
    S2_ERR="iter ${iter}: input-probe window did not map"
    break
  fi
  sleep 0.3

  ctl panel open recents
  sleep 0.45
  if [[ "$iter" == "1" ]]; then
    grim "$OUT_DIR/scenarios/s2-recents.png"
  fi

  hyprctl eval "hl.dsp.closewindow('address:${ADDR}')" >/dev/null 2>&1 \
    || hyprctl dispatch closewindow "address:${ADDR}" >/dev/null 2>&1 || true
  if ! wait_client_gone "$ADDR"; then
    kill "$PROBE_PID" 2>/dev/null || true
    wait_client_gone "$ADDR" || true
  fi
  wait "$PROBE_PID" 2>/dev/null || true
  ctl panel close recents || true
  sleep 0.6

  if ! kill -0 "$SHELL_PID" 2>/dev/null; then
    S2_ERR="iter ${iter}: pale-flint crashed during app+recents lifecycle"
    break
  fi
  ST="$(debug_state)"
  if ! printf '%s' "$ST" | jq -e '.toplevelCount == 0 and .homeVisible == true' >/dev/null 2>&1; then
    S2_ERR="iter ${iter}: expected toplevelCount==0 & homeVisible==true, got: $ST"
    break
  fi
done

if [[ -z "$S2_ERR" ]] && grep -qE '(invalid object|ScreencopyView.*(fatal|error|crash))' "$OUT_DIR/quickshell.log"; then
  S2_ERR="quickshell.log reported invalid object / ScreencopyView fatal error"
fi

if [[ -z "$S2_ERR" ]]; then
  S2_OK=true
  S2_NOTE="3x app launch -> recents -> close -> homeVisible clean, zero crashes"
  echo "S2 PASS: $S2_NOTE"
else
  S2_NOTE="$S2_ERR"
  SUITE_FAIL=1
  echo "S2 FAIL: $S2_ERR" >&2
fi

# ==================== S3: Game Mode Zero-Overlay-Steal & Input Passthrough ====================
echo "=== S3: Game Mode Zero-Overlay-Steal & Input Passthrough ==="
S3_ERR=""
S3_PROBE_LOG="$OUT_DIR/scenarios/s3-input-probe.jsonl"
bash "${SCRIPT_DIR}/run-input-probe.sh" "$S3_PROBE_LOG" &
S3_PID=$!
EXTRA_PIDS+=("$S3_PID")

S3_ADDR="$(wait_client_by_title "pale-flint-input-probe" 60 || true)"
if [[ -z "$S3_ADDR" ]]; then
  S3_ERR="input-probe window did not map"
else
  hyprctl eval "hl.dsp.focuswindow('address:${S3_ADDR}')" >/dev/null 2>&1 \
    || hyprctl dispatch focuswindow "address:${S3_ADDR}" >/dev/null 2>&1 || true
  hyprctl eval "hl.dsp.fullscreen(0)" >/dev/null 2>&1 \
    || hyprctl dispatch fullscreen 0 >/dev/null 2>&1 || true
  sleep 0.4
  ctl tablet game-mode on
  sleep 0.5

  S3_STATE="$(debug_state)"
  printf '%s\n' "$S3_STATE" > "$OUT_DIR/scenarios/s3-state.json"
  hyprctl -j layers > "$OUT_DIR/scenarios/s3-layers.json"
  grim "$OUT_DIR/scenarios/s3-gamemode.png"

  if ! printf '%s' "$S3_STATE" | jq -e '.gameModeActive == true and .suppressTouchGestures == true' >/dev/null 2>&1; then
    S3_ERR="game mode state not active: $S3_STATE"
  else
    # Verify bottom gesture overlay strip is absent from overlay layer (layer 3)
    OVERLAY_BOTTOM_COUNT="$(jq '[.. | objects | select((.namespace? // "") | test("nav|gesture|bottom"; "i")) | select((.h? // 0) > 0 and (.h? // 0) <= 64)] | length' "$OUT_DIR/scenarios/s3-layers.json" 2>/dev/null || echo "0")"
    if [[ "$OVERLAY_BOTTOM_COUNT" != "0" ]]; then
      S3_ERR="bottom gesture overlay strip still present in layers during game mode (count=$OVERLAY_BOTTOM_COUNT)"
    else
      # Query exact mapped client rect and monitor logical extents from Hyprland
      CLIENT_RECT="$(hyprctl -j clients 2>/dev/null | jq -r --arg a "$S3_ADDR" '.[] | select(.address == $a) | "\(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"' | head -n1)"
      read -r CX CY CW CH <<< "${CLIENT_RECT:-0 0 830 610}"
      MON_EXT="$(hyprctl -j monitors 2>/dev/null | jq -r '.[0] | "\((.width / (.scale // 1)) | floor) \((.height / (.scale // 1)) | floor)"' | head -n1)"
      read -r MW MH <<< "${MON_EXT:-830 610}"
      CLICK_X=$(( CX + CW / 2 ))
      CLICK_Y=$(( CY + CH - 12 ))

      # Use persistent zwlr_virtual_pointer_v1 click helper so headless seat advertises
      # WL_SEAT_CAPABILITY_POINTER and Qt6 binds wl_pointer before the click arrives.
      CLICK_OUT="$(python3 "${SCRIPT_DIR}/wayland-virtual-click.py" "$CLICK_X" "$CLICK_Y" "$MW" "$MH" 2>&1 || true)"
      CURSOR_POS="$(hyprctl cursorpos 2>/dev/null || true)"
      sleep 0.3

      if ! grep -q '"event":"pointer_press"' "$S3_PROBE_LOG" 2>/dev/null; then
        S3_ERR="bottom-edge click at (${CLICK_X},${CLICK_Y}) [cursor=${CURSOR_POS}, click='${CLICK_OUT}', client ${CX},${CY} ${CW}x${CH}, mon ${MW}x${MH}] did not reach input-probe (log: $(cat "$S3_PROBE_LOG" 2>/dev/null || true))"
      fi
    fi
  fi

  ctl tablet game-mode off || true
  hyprctl eval "hl.dsp.closewindow('address:${S3_ADDR}')" >/dev/null 2>&1 \
    || hyprctl dispatch closewindow "address:${S3_ADDR}" >/dev/null 2>&1 || true
  wait_client_gone "$S3_ADDR" || kill "$S3_PID" 2>/dev/null || true
  wait "$S3_PID" 2>/dev/null || true
  sleep 0.3
fi

if [[ -z "$S3_ERR" ]]; then
  S3_OK=true
  S3_NOTE="gameModeActive=true, bottom gesture strip hidden, bottom-edge click reached input-probe"
  echo "S3 PASS: $S3_NOTE"
else
  S3_NOTE="$S3_ERR"
  SUITE_FAIL=1
  echo "S3 FAIL: $S3_ERR" >&2
fi

# ==================== S4: Overlays & Compiled Qt6 Standalone Apps ====================
echo "=== S4: Overlays & Compiled Qt6 Standalone Apps ==="
S4_ERR=""
for panel in quick-settings control-center launcher notifications calendar session; do
  ctl panel open "$panel"
  sleep 0.4
  if ! kill -0 "$SHELL_PID" 2>/dev/null; then
    S4_ERR="pale-flint crashed opening panel $panel"
    break
  fi
  ctl panel close "$panel"
  sleep 0.25
done

if [[ -z "$S4_ERR" ]]; then
  for app_spec in "settings:Settings" "files:Files" "sysmon:System Monitor"; do
    app_cmd="${app_spec%%:*}"
    app_pat="${app_spec#*:}"
    if [[ "$app_cmd" == "files" ]]; then
      FILES_TEST_ROOT="$HOME/S4FilesTest"
      FILES_TEST_SUB="$FILES_TEST_ROOT/SubFolder"
      mkdir -p "$FILES_TEST_SUB"
      printf 'alpha\n' >"$FILES_TEST_ROOT/alpha.txt"
      printf 'inside\n' >"$FILES_TEST_SUB/inside.txt"
      FILES_LOG="$OUT_DIR/scenarios/s4-files.log"
      QT_FORCE_STDERR_LOGGING=1 pale-flint-files "$FILES_TEST_ROOT" >"$FILES_LOG" 2>&1 &
      FILES_PID=$!
      APP_ADDR="$(wait_client_by_title "PaleFlint|${app_pat}|pale-flint-${app_cmd}" 60 || true)"
      if [[ -z "$APP_ADDR" ]]; then
        kill "$FILES_PID" 2>/dev/null || true
        S4_ERR="standalone Qt6 app 'files' did not map a Hyprland client"
        break
      fi
      sleep 0.7
      grim "$OUT_DIR/scenarios/s4-app-files.png"
      if ! check_png_nonblank "$OUT_DIR/scenarios/s4-app-files.png"; then
        kill "$FILES_PID" 2>/dev/null || true
        S4_ERR="standalone Qt6 app 'files' rendered blank frame"
        break
      fi
      # Live folder navigation via single-instance IPC (pale-flint-ctl files open <subfolder>)
      ctl files open "$FILES_TEST_SUB"
      sleep 0.6
      grim "$OUT_DIR/scenarios/s4-app-files-sub.png"
      if ! check_png_nonblank "$OUT_DIR/scenarios/s4-app-files-sub.png"; then
        kill "$FILES_PID" 2>/dev/null || true
        S4_ERR="standalone Qt6 app 'files' rendered blank frame after folder open"
        break
      fi
      # Verify navigating to SubFolder actually updated the rendered window
      if cmp -s "$OUT_DIR/scenarios/s4-app-files.png" "$OUT_DIR/scenarios/s4-app-files-sub.png"; then
        kill "$FILES_PID" 2>/dev/null || true
        S4_ERR="standalone Qt6 app 'files' frame unchanged after opening SubFolder"
        break
      fi
      ctl files close || true
      if ! wait_client_gone "$APP_ADDR"; then
        hyprctl dispatch closewindow "address:${APP_ADDR}" >/dev/null 2>&1 || true
        wait_client_gone "$APP_ADDR" || true
      fi
      wait "$FILES_PID" 2>/dev/null || true
      # Strict check: ZERO QML TypeError / ReferenceError / SyntaxError / ERROR: in pale-flint-files stderr
      if grep -En 'TypeError:|ReferenceError:|SyntaxError:|ERROR:' "$FILES_LOG" >/dev/null 2>&1; then
        S4_ERR="pale-flint-files emitted QML/JS errors: $(grep -En 'TypeError:|ReferenceError:|SyntaxError:|ERROR:' "$FILES_LOG" | head -n 3 | tr '\n' '; ')"
        break
      fi
      sleep 0.3
      continue
    fi
    ctl "$app_cmd" open
    APP_ADDR="$(wait_client_by_title "PaleFlint|${app_pat}|pale-flint-${app_cmd}" 60 || true)"
    if [[ -z "$APP_ADDR" ]]; then
      S4_ERR="standalone Qt6 app '${app_cmd}' did not map a Hyprland client"
      break
    fi
    sleep 0.5
    grim "$OUT_DIR/scenarios/s4-app-${app_cmd}.png"
    if ! check_png_nonblank "$OUT_DIR/scenarios/s4-app-${app_cmd}.png"; then
      S4_ERR="standalone Qt6 app '${app_cmd}' rendered blank frame"
      break
    fi
    ctl "$app_cmd" close || true
    if ! wait_client_gone "$APP_ADDR"; then
      hyprctl dispatch closewindow "address:${APP_ADDR}" >/dev/null 2>&1 || true
      wait_client_gone "$APP_ADDR" || true
    fi
    sleep 0.3
  done
fi

if [[ -z "$S4_ERR" ]]; then
  S4_OK=true
  S4_NOTE="6 overlays + standalone Qt6 apps (settings, files, sysmon) mapped, rendered non-blank, exited cleanly"
  echo "S4 PASS: $S4_NOTE"
else
  S4_NOTE="$S4_ERR"
  SUITE_FAIL=1
  echo "S4 FAIL: $S4_ERR" >&2
fi

# ==================== UI VISUAL & LAYOUT BREAKAGE MATRIX ====================
MATRIX_COUNT=0
if [[ "$SKIP_MATRIX" != "1" ]]; then
  echo "=== Running UI Visual & Layout Breakage Matrix ==="
  # Format: name:width:height:scale:profile
  PROFILES=(
    "desktop:1600:900:1:desktop"
    "tablet-landscape:1660:1220:2:tablet"
    "tablet-portrait:1140:1760:2:tablet"
  )
  THEMES=("dark" "light")

  for pspec in "${PROFILES[@]}"; do
    IFS=':' read -r pname pw ph pscale pprof <<< "$pspec"
    set_viewport "$pw" "$ph" "$pscale" "$pprof"

    VP_STATE="$(debug_state)"
    EXPECTED_PORTRAIT="false"
    if (( ph > pw )); then
      EXPECTED_PORTRAIT="true"
    fi
    if ! printf '%s' "$VP_STATE" | jq -e --argjson exp "$EXPECTED_PORTRAIT" '.isPortrait == $exp' >/dev/null 2>&1; then
      echo "run-hyprland-suite.sh: FAIL: viewport ${pname} (${pw}x${ph}) expected isPortrait=${EXPECTED_PORTRAIT}, got: $VP_STATE" >&2
      SUITE_FAIL=1
    fi

    for theme in "${THEMES[@]}"; do
      if [[ "$theme" == "light" ]]; then
        set_theme_preset "monochrome"
        ctl theme light
        sleep 0.35
        TH_STATE="$(debug_state)"
        if ! printf '%s' "$TH_STATE" | jq -e '.theme == "light" and .themePreset == "monochrome"' >/dev/null 2>&1; then
          echo "run-hyprland-suite.sh: FAIL: light sweep expected theme==light & themePreset==monochrome, got: $TH_STATE" >&2
          SUITE_FAIL=1
        fi
      else
        ctl theme dark || true
        sleep 0.15
        set_theme_preset "architectural-mineral"
        sleep 0.35
        TH_STATE="$(debug_state)"
        if ! printf '%s' "$TH_STATE" | jq -e '.theme == "dark" and .themePreset == "architectural-mineral"' >/dev/null 2>&1; then
          echo "run-hyprland-suite.sh: FAIL: dark sweep expected theme==dark & themePreset==architectural-mineral, got: $TH_STATE" >&2
          SUITE_FAIL=1
        fi
      fi

      # Surfaces to sweep at this profile x theme
      if [[ "$pprof" == "desktop" ]]; then
        SURFACES=("home" "control-center" "launcher" "notifications" "calendar" "session")
      else
        SURFACES=("home" "quick-settings" "launcher" "recents" "notifications" "calendar" "session")
      fi

      for surf in "${SURFACES[@]}"; do
        ctl panel close all || true
        sleep 0.25
        if [[ "$surf" != "home" ]]; then
          ctl panel open "$surf"
          sleep 0.4
        fi
        tag="${pname}_${theme}_${surf}"
        debug_layout > "$OUT_DIR/matrix/${tag}.layout.json"
        grim "$OUT_DIR/matrix/${tag}.png"
        MATRIX_COUNT=$((MATRIX_COUNT + 1))
      done
      ctl panel close all || true
    done
  done
fi

# ==================== AUDIT REPORTS ====================
LAYOUT_OK=true
VISUAL_OK=true

if [[ "$SKIP_MATRIX" != "1" && "$MATRIX_COUNT" -gt 0 ]]; then
  LAYOUT_ARGS=("$OUT_DIR/matrix" "--out" "$OUT_DIR/layout-report.json")
  if [[ "$STRICT_LAYOUT" != "1" ]]; then
    LAYOUT_ARGS+=("--report-only")
  fi
  if ! python3 "${SCRIPT_DIR}/check-layout.py" "${LAYOUT_ARGS[@]}"; then
    LAYOUT_OK=false
    SUITE_FAIL=1
  fi

  VIS_ARGS=("$OUT_DIR/matrix" "--out-dir" "$OUT_DIR")
  if [[ -n "$BASELINE_DIR" ]]; then
    VIS_ARGS+=("--baseline" "$BASELINE_DIR")
  fi
  if ! bash "${SCRIPT_DIR}/visual-diff.sh" "${VIS_ARGS[@]}"; then
    VISUAL_OK=false
    SUITE_FAIL=1
  fi
fi

QS_ERROR_COUNT="$(grep -cE '(^ERROR:|wl_display.*error|Protocol error)' "$OUT_DIR/quickshell.log" 2>/dev/null || true)"
QS_ERROR_COUNT="${QS_ERROR_COUNT:-0}"

HYPR_CFG_ERROR_COUNT="$(grep -cE '(Config error in file|Lua error|error in config)' "$OUT_DIR/hyprland.log" 2>/dev/null || true)"
HYPR_CFG_ERROR_COUNT="${HYPR_CFG_ERROR_COUNT:-0}"
if [[ "$HYPR_CFG_ERROR_COUNT" != "0" ]]; then
  echo "run-hyprland-suite.sh: FAIL: hyprland.log contains ${HYPR_CFG_ERROR_COUNT} config/Lua error(s)" >&2
  SUITE_FAIL=1
fi

python3 - "$OUT_DIR/suite-summary.json" \
  "$S1_OK" "$S1_NOTE" \
  "$S2_OK" "$S2_NOTE" \
  "$S3_OK" "$S3_NOTE" \
  "$S4_OK" "$S4_NOTE" \
  "$MATRIX_COUNT" "$LAYOUT_OK" "$VISUAL_OK" "$QS_ERROR_COUNT" "$HYPR_CFG_ERROR_COUNT" "$SUITE_FAIL" <<'PY'
import json, sys
out_path = sys.argv[1]
def b(v): return v == "true"
summary = {
    "ok": int(sys.argv[15]) == 0,
    "scenarios": {
        "S1_startup_readiness": {"ok": b(sys.argv[2]), "note": sys.argv[3]},
        "S2_app_recents_lifecycle": {"ok": b(sys.argv[4]), "note": sys.argv[5]},
        "S3_gamemode_passthrough": {"ok": b(sys.argv[6]), "note": sys.argv[7]},
        "S4_overlays_and_qt6_apps": {"ok": b(sys.argv[8]), "note": sys.argv[9]},
    },
    "matrixCaptures": int(sys.argv[10]),
    "layoutCheckOk": b(sys.argv[11]),
    "visualCheckOk": b(sys.argv[12]),
    "quickshellErrorCount": int(sys.argv[13]),
    "hyprlandConfigErrorCount": int(sys.argv[14]),
}
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(summary, fh, indent=2)
print(json.dumps(summary, indent=2))
PY

exit "$SUITE_FAIL"
