#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

# Real headless Hyprland (Aquamarine headless backend) + pale-flint integration smoke test.
# Exercises real HyprlandAdapter IPC, socket2 events, and pale-flint-ctl round-trips.
#
# Usage: bash tests/headless/hyprland-smoke.sh [output.png]
# Optional env vars:
#   SHELL_BIN=/path/to/pale-flint            (default: run quickshell -p ENTRY)
#   CTL_BIN=/path/to/pale-flint-ctl          (default: pale-flint-ctl on PATH, else bin/pale-flint-ctl)
#   ENTRY=shell/shell.qml                    (default: shell/shell.qml)
#   RESOLUTION=1600x900                      (default: 1600x900)
#   WAIT_SECS=3                              (default: 3)
#   HYPRLAND_CONFIG_FORMAT=auto|conf|lua     (default: auto)
#   LOG_FILE=/path/to/quickshell.log         (optional: copy quickshell log here)
#   HYPRLAND_LOG_FILE=/path/to/hyprland.log  (optional: copy hyprland log here)
#   FAIL_ON_ERROR=1                          (default: 1; fail if ERROR: appears in quickshell log)
#   PALE_FLINT_CONFIG=/path/to/config.json   (optional)

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT_PNG="${1:-}"
ENTRY="${ENTRY:-shell/shell.qml}"
if [[ "$ENTRY" = /* ]]; then
  ENTRY_PATH="$ENTRY"
else
  ENTRY_PATH="${REPO_ROOT}/${ENTRY}"
fi
if [[ -n "${CTL_BIN:-}" ]]; then
  CTL_PATH="$CTL_BIN"
elif command -v pale-flint-ctl >/dev/null 2>&1; then
  CTL_PATH="$(command -v pale-flint-ctl)"
else
  CTL_PATH="${REPO_ROOT}/bin/pale-flint-ctl"
fi
RESOLUTION="${RESOLUTION:-1600x900}"
WAIT_SECS="${WAIT_SECS:-3}"
CONFIG_FORMAT="${HYPRLAND_CONFIG_FORMAT:-auto}"
FAIL_ON_ERROR="${FAIL_ON_ERROR:-1}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pf-hypr-smoke.XXXXXX")"
mkdir -p "$WORK_DIR/config" "$WORK_DIR/state" "$WORK_DIR/hypr"
chmod 700 "$WORK_DIR"

QS_PID=""
HYPR_PID=""
cleanup() {
  if [[ -n "${LOG_FILE:-}" && -f "$WORK_DIR/quickshell.log" ]]; then
    mkdir -p "$(dirname "$LOG_FILE")"
    cp "$WORK_DIR/quickshell.log" "$LOG_FILE" || true
  fi
  if [[ -n "${HYPRLAND_LOG_FILE:-}" && -f "$WORK_DIR/hyprland.log" ]]; then
    mkdir -p "$(dirname "$HYPRLAND_LOG_FILE")"
    cp "$WORK_DIR/hyprland.log" "$HYPRLAND_LOG_FILE" || true
  fi
  if [[ -n "$QS_PID" ]]; then
    kill "$QS_PID" 2>/dev/null || true
    wait "$QS_PID" 2>/dev/null || true
  fi
  if [[ -n "$HYPR_PID" ]]; then
    kill "$HYPR_PID" 2>/dev/null || true
    wait "$HYPR_PID" 2>/dev/null || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

for cmd in Hyprland hyprctl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "hyprland-smoke.sh: missing required binary: $cmd" >&2
    exit 127
  fi
done

if [[ -n "${SHELL_BIN:-}" ]]; then
  if ! command -v "$SHELL_BIN" >/dev/null 2>&1 && [[ ! -x "$SHELL_BIN" ]]; then
    echo "hyprland-smoke.sh: SHELL_BIN not executable: $SHELL_BIN" >&2
    exit 127
  fi
else
  if ! command -v quickshell >/dev/null 2>&1; then
    echo "hyprland-smoke.sh: missing required binary: quickshell" >&2
    exit 127
  fi
  if [[ ! -f "$ENTRY_PATH" ]]; then
    echo "hyprland-smoke.sh: entry file not found: $ENTRY_PATH" >&2
    exit 1
  fi
fi

if [[ ! -x "$CTL_PATH" ]]; then
  echo "hyprland-smoke.sh: pale-flint-ctl not executable: $CTL_PATH" >&2
  exit 127
fi

if [[ "$CONFIG_FORMAT" == "auto" ]]; then
  ver_out="$(Hyprland --version 2>/dev/null || true)"
  if [[ "$ver_out" =~ ([0-9]+)\.([0-9]+) ]]; then
    major="${BASH_REMATCH[1]}"
    minor="${BASH_REMATCH[2]}"
    if (( major > 0 || minor >= 57 )); then
      CONFIG_FORMAT="lua"
    else
      CONFIG_FORMAT="conf"
    fi
  else
    CONFIG_FORMAT="conf"
  fi
fi

if [[ "$CONFIG_FORMAT" == "lua" ]]; then
  HYPR_CFG="$WORK_DIR/hypr/hyprland.lua"
  cat > "$HYPR_CFG" <<EOF
hl.monitor({
  output = "",
  mode = "${RESOLUTION}@60",
  position = "0x0",
  scale = 1,
})
hl.config({
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
  },
})
EOF
else
  HYPR_CFG="$WORK_DIR/hypr/hyprland.conf"
  cat > "$HYPR_CFG" <<EOF
monitor = ,${RESOLUTION}@60,0x0,1
misc {
  disable_hyprland_logo = true
  disable_splash_rendering = true
}
EOF
fi

export XDG_RUNTIME_DIR="$WORK_DIR"
export XDG_CONFIG_HOME="$WORK_DIR/config"
export XDG_STATE_HOME="$WORK_DIR/state"
export AQ_BACKEND=headless
export AQ_NO_MODIFIERS=1
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
export QML_XHR_ALLOW_FILE_READ=1
export QML_XHR_ALLOW_FILE_WRITE=1
export PALE_FLINT_COMPOSITOR=hyprland
export PALE_FLINT_HYPRLAND_IPC="${PALE_FLINT_HYPRLAND_IPC:-}"
if [[ -z "$PALE_FLINT_HYPRLAND_IPC" ]]; then
  unset PALE_FLINT_HYPRLAND_IPC
fi

Hyprland -c "$HYPR_CFG" >"$WORK_DIR/hyprland.log" 2>&1 &
HYPR_PID=$!

HYPR_SIG=""
for _ in $(seq 1 60); do
  for sock in "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock; do
    if [[ -S "$sock" ]]; then
      HYPR_SIG="$(basename "$(dirname "$sock")")"
      break 2
    fi
  done
  if ! kill -0 "$HYPR_PID" 2>/dev/null; then
    echo "hyprland-smoke.sh: Hyprland exited prematurely:" >&2
    cat "$WORK_DIR/hyprland.log" >&2
    exit 1
  fi
  sleep 0.25
done

if [[ -z "$HYPR_SIG" ]]; then
  echo "hyprland-smoke.sh: timed out waiting for Hyprland IPC socket" >&2
  cat "$WORK_DIR/hyprland.log" >&2
  exit 1
fi

WAYLAND_SOCKET=""
for _ in $(seq 1 40); do
  for sock in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S "$sock" ]]; then
      WAYLAND_SOCKET="$(basename "$sock")"
      break 2
    fi
  done
  sleep 0.25
done

if [[ -z "$WAYLAND_SOCKET" ]]; then
  echo "hyprland-smoke.sh: timed out waiting for Wayland socket" >&2
  cat "$WORK_DIR/hyprland.log" >&2
  exit 1
fi

export HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG"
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
  echo "hyprland-smoke.sh: quickshell exited prematurely:" >&2
  cat "$WORK_DIR/quickshell.log" >&2
  exit 1
fi

echo "hyprland-smoke.sh: running pale-flint-ctl round-trips (format=$CONFIG_FORMAT, sig=$HYPR_SIG)"
"$CTL_PATH" panel toggle launcher
sleep 0.4
"$CTL_PATH" panel close launcher
sleep 0.3
"$CTL_PATH" workspace focus 2
sleep 0.4
"$CTL_PATH" window float || true

active_ws="$(hyprctl activeworkspace -j 2>/dev/null || true)"
if [[ -n "$active_ws" ]] && command -v jq >/dev/null 2>&1; then
  ws_id="$(printf '%s' "$active_ws" | jq -r '.id // empty')"
  if [[ "$ws_id" != "2" ]]; then
    echo "hyprland-smoke.sh: expected active workspace 2 after round-trip, got: ${ws_id:-<empty>}" >&2
    exit 1
  fi
fi

if [[ -n "$OUT_PNG" ]]; then
  if command -v grim >/dev/null 2>&1; then
    mkdir -p "$(dirname "$OUT_PNG")"
    grim "$OUT_PNG"
    echo "hyprland-smoke.sh: saved screenshot $OUT_PNG"
  else
    echo "hyprland-smoke.sh: skipping screenshot (grim not installed)" >&2
  fi
fi

if [[ "$FAIL_ON_ERROR" == "1" ]] && grep -q 'ERROR:' "$WORK_DIR/quickshell.log"; then
  echo "hyprland-smoke.sh: quickshell reported ERROR lines:" >&2
  grep 'ERROR:' "$WORK_DIR/quickshell.log" >&2
  exit 1
fi

echo "hyprland-smoke.sh: PASS (Hyprland + pale-flint + pale-flint-ctl)"
