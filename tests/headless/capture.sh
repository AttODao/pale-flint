#!/usr/bin/env bash
set -euo pipefail

# Headless Hyprland (Aquamarine) + Quickshell + grim screenshot harness.
# Usage: bash tests/headless/capture.sh [output.png]

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT_PNG="${1:-${REPO_ROOT}/headless-capture.png}"
WORK_DIR="/tmp/pf-$$"
mkdir -p "$WORK_DIR"
chmod 700 "$WORK_DIR"
trap 'kill ${QS_PID:-} ${HYPR_PID:-} 2>/dev/null || true; rm -rf "$WORK_DIR"' EXIT

for cmd in Hyprland quickshell grim; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "capture.sh: missing required binary: $cmd" >&2
    exit 127
  fi
done

cat > "$WORK_DIR/hyprland.conf" <<'EOF'
monitor = ,1600x900@60,0x0,1
misc {
  disable_hyprland_logo = true
  disable_splash_rendering = true
}
EOF

export XDG_RUNTIME_DIR="$WORK_DIR"
export AQ_BACKEND=headless
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
export WLR_RENDERER="${WLR_RENDERER:-pixman}"
export WLR_NO_HARDWARE_CURSORS=1
export PALE_FLINT_COMPOSITOR=mock
export PALE_FLINT_FIXTURE="$REPO_ROOT/tests/fixtures/default-fixture.json"

Hyprland -c "$WORK_DIR/hyprland.conf" >"$WORK_DIR/hyprland.log" 2>&1 &
HYPR_PID=$!

WAYLAND_SOCKET=""
for _ in $(seq 1 40); do
  for sock in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S "$sock" ]]; then
      WAYLAND_SOCKET="$(basename "$sock")"
      break 2
    fi
  done
  if ! kill -0 "$HYPR_PID" 2>/dev/null; then
    echo "capture.sh: Hyprland exited prematurely:" >&2
    cat "$WORK_DIR/hyprland.log" >&2
    exit 1
  fi
  sleep 0.25
done

if [[ -z "$WAYLAND_SOCKET" ]]; then
  echo "capture.sh: timed out waiting for headless Wayland socket" >&2
  cat "$WORK_DIR/hyprland.log" >&2
  exit 1
fi

export WAYLAND_DISPLAY="$WAYLAND_SOCKET"
export QT_QPA_PLATFORM=wayland

quickshell -p "$REPO_ROOT/shell/shell.qml" >"$WORK_DIR/quickshell.log" 2>&1 &
QS_PID=$!
sleep 2

grim "$OUT_PNG"
echo "capture.sh: saved $OUT_PNG"
