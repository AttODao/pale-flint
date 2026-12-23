#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Minimal Wayland input-probe runner.
# Usage: bash tests/headless/run-input-probe.sh <probe-log.jsonl>
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROBE_QML="${SCRIPT_DIR}/input-probe.qml"
LOG_PATH="${1:-${INPUT_PROBE_LOG:-/tmp/pale-flint-input-probe.jsonl}}"

mkdir -p "$(dirname "$LOG_PATH")"
: > "$LOG_PATH"

QML_BIN=""
for cand in qml qml6; do
  if command -v "$cand" >/dev/null 2>&1; then
    QML_BIN="$(command -v "$cand")"
    break
  fi
done
if [[ -z "$QML_BIN" ]]; then
  echo "run-input-probe.sh: missing qml / qml6 binary on PATH" >&2
  exit 127
fi

export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland}"
export QT_FORCE_STDERR_LOGGING=1

QML_PREFIX="$(cd "$(dirname "$QML_BIN")/.." && pwd)"
QML_IMPORT_ARGS=()
if [[ -d "${QML_PREFIX}/lib/qt-6/qml" ]]; then
  QML_IMPORT_ARGS+=("-I" "${QML_PREFIX}/lib/qt-6/qml")
fi

QML_PID=""
cleanup() {
  if [[ -n "$QML_PID" ]]; then
    kill "$QML_PID" 2>/dev/null || true
    wait "$QML_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT TERM INT

"$QML_BIN" "${QML_IMPORT_ARGS[@]}" "$PROBE_QML" > >(
  while IFS= read -r line; do
    case "$line" in
      *INPUT_PROBE_JSON:*)
        printf '%s\n' "${line#*INPUT_PROBE_JSON:}" >> "$LOG_PATH"
        ;;
      *)
        printf '%s\n' "$line" >> "${LOG_PATH}.err"
        ;;
    esac
  done
) 2>&1 &
QML_PID=$!
wait "$QML_PID"
