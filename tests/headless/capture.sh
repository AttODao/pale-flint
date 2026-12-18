#!/usr/bin/env bash
set -euo pipefail

# Seatless headless Sway (wlroots headless + pixman) + Quickshell + grim screenshot harness.
# Usage: bash tests/headless/capture.sh [output.png]
# Optional env vars:
#   SHELL_BIN=/path/to/pale-flint            (optional: run wrapped binary directly instead of quickshell -p ENTRY)
#   ENTRY=shell/shell.qml|shell/greeter.qml  (default: shell/shell.qml)
#   RESOLUTION=1600x900                      (default: 1600x900)
#   WAIT_SECS=3                              (default: 3)
#   LOG_FILE=/path/to/quickshell.log         (optional: copy quickshell log here)
#   SWAY_LOG_FILE=/path/to/sway.log          (optional: copy sway log here)
#   FAIL_ON_ERROR=1                          (default: 1; fail if ERROR: appears in quickshell log)
#   PALE_FLINT_CONFIG=/path/to/config.json   (optional)
#   PALE_FLINT_GREETER_CONFIG=/path/to/cfg   (optional)
#   PALE_FLINT_FIXTURE=/path/to/fixture.json (default: tests/fixtures/default-fixture.json)

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT_PNG="${1:-${REPO_ROOT}/headless-capture.png}"
ENTRY="${ENTRY:-shell/shell.qml}"
if [[ "$ENTRY" = /* ]]; then
  ENTRY_PATH="$ENTRY"
else
  ENTRY_PATH="${REPO_ROOT}/${ENTRY}"
fi
RESOLUTION="${RESOLUTION:-1600x900}"
WAIT_SECS="${WAIT_SECS:-3}"
FAIL_ON_ERROR="${FAIL_ON_ERROR:-1}"

WORK_DIR="/tmp/pf-$$"
mkdir -p "$WORK_DIR" "$WORK_DIR/config" "$WORK_DIR/state"
chmod 700 "$WORK_DIR"
cleanup() {
  if [[ -n "${LOG_FILE:-}" && -f "$WORK_DIR/quickshell.log" ]]; then
    mkdir -p "$(dirname "$LOG_FILE")"
    cp "$WORK_DIR/quickshell.log" "$LOG_FILE" || true
  fi
  if [[ -n "${SWAY_LOG_FILE:-}" && -f "$WORK_DIR/sway.log" ]]; then
    mkdir -p "$(dirname "$SWAY_LOG_FILE")"
    cp "$WORK_DIR/sway.log" "$SWAY_LOG_FILE" || true
  fi
  kill "${QS_PID:-}" "${SWAY_PID:-}" 2>/dev/null || true
  wait "${QS_PID:-}" "${SWAY_PID:-}" 2>/dev/null || true
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

for cmd in sway grim; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "capture.sh: missing required binary: $cmd" >&2
    exit 127
  fi
done

if [[ -n "${SHELL_BIN:-}" ]]; then
  if ! command -v "$SHELL_BIN" >/dev/null 2>&1 && [[ ! -x "$SHELL_BIN" ]]; then
    echo "capture.sh: SHELL_BIN not executable: $SHELL_BIN" >&2
    exit 127
  fi
else
  if ! command -v quickshell >/dev/null 2>&1; then
    echo "capture.sh: missing required binary: quickshell" >&2
    exit 127
  fi
  if [[ ! -f "$ENTRY_PATH" ]]; then
    echo "capture.sh: entry file not found: $ENTRY_PATH" >&2
    exit 1
  fi
fi

cat > "$WORK_DIR/sway.conf" <<EOF
output * resolution ${RESOLUTION}@60Hz bg #0e0e10 solid_color
default_border none
default_floating_border none
EOF

export XDG_RUNTIME_DIR="$WORK_DIR"
export XDG_CONFIG_HOME="$WORK_DIR/config"
export XDG_STATE_HOME="$WORK_DIR/state"
export WLR_BACKENDS=headless
export WLR_LIBINPUT_NO_DEVICES=1
export WLR_RENDERER="${WLR_RENDERER:-pixman}"
export WLR_NO_HARDWARE_CURSORS=1
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
export QML_XHR_ALLOW_FILE_READ=1
export QML_XHR_ALLOW_FILE_WRITE=1
export PALE_FLINT_COMPOSITOR="${PALE_FLINT_COMPOSITOR:-mock}"
export PALE_FLINT_GREETD="${PALE_FLINT_GREETD:-mock}"
export PALE_FLINT_FIXTURE="${PALE_FLINT_FIXTURE:-$REPO_ROOT/tests/fixtures/default-fixture.json}"

sway -c "$WORK_DIR/sway.conf" >"$WORK_DIR/sway.log" 2>&1 &
SWAY_PID=$!

WAYLAND_SOCKET=""
for _ in $(seq 1 40); do
  for sock in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S "$sock" ]]; then
      WAYLAND_SOCKET="$(basename "$sock")"
      break 2
    fi
  done
  if ! kill -0 "$SWAY_PID" 2>/dev/null; then
    echo "capture.sh: sway exited prematurely:" >&2
    cat "$WORK_DIR/sway.log" >&2
    exit 1
  fi
  sleep 0.25
done

if [[ -z "$WAYLAND_SOCKET" ]]; then
  echo "capture.sh: timed out waiting for headless Wayland socket" >&2
  cat "$WORK_DIR/sway.log" >&2
  exit 1
fi

export WAYLAND_DISPLAY="$WAYLAND_SOCKET"
export QT_QPA_PLATFORM=wayland

if [[ -n "${SHELL_BIN:-}" ]]; then
  "$SHELL_BIN" >"$WORK_DIR/quickshell.log" 2>&1 &
else
  quickshell -p "$ENTRY_PATH" >"$WORK_DIR/quickshell.log" 2>&1 &
fi
QS_PID=$!
sleep "$WAIT_SECS"

if ! kill -0 "$QS_PID" 2>/dev/null; then
  echo "capture.sh: quickshell exited prematurely:" >&2
  cat "$WORK_DIR/quickshell.log" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT_PNG")"
grim "$OUT_PNG"
echo "capture.sh: saved $OUT_PNG ($RESOLUTION, entry=${SHELL_BIN:-$ENTRY})"

if [[ "$FAIL_ON_ERROR" == "1" ]] && grep -q 'ERROR:' "$WORK_DIR/quickshell.log"; then
  echo "capture.sh: quickshell reported ERROR lines:" >&2
  grep 'ERROR:' "$WORK_DIR/quickshell.log" >&2
  exit 1
fi
