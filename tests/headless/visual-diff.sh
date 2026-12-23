#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Pixel sanity check, contact sheet generator, and optional visual diff against a baseline.
# Usage: bash tests/headless/visual-diff.sh <png-dir> [--baseline <baseline-dir>] [--out-dir <dir>]
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <png-dir> [--baseline <baseline-dir>] [--out-dir <dir>]" >&2
  exit 2
fi

PNG_DIR="$1"
shift
BASELINE_DIR=""
OUT_DIR="$PNG_DIR"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --baseline)
      BASELINE_DIR="${2:-}"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="${2:-}"
      shift 2
      ;;
    *)
      echo "visual-diff.sh: unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if ! command -v magick >/dev/null 2>&1; then
  echo "visual-diff.sh: missing required binary: magick (ImageMagick)" >&2
  exit 127
fi

mkdir -p "$OUT_DIR"
mapfile -t PNGS < <(find "$PNG_DIR" -maxdepth 1 -name '*.png' ! -name 'matrix-contact-sheet.png' ! -name 'diff-contact-sheet.png' | sort)
if [[ ${#PNGS[@]} -eq 0 ]]; then
  echo "visual-diff.sh: no PNG files found in $PNG_DIR" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

REPORT_JSON="$OUT_DIR/visual-report.json"
SANITY_FAIL=0
CHANGED_DIFFS=()
MONTAGE_INPUTS=()
JSON_ENTRIES=()

for png in "${PNGS[@]}"; do
  base="$(basename "$png")"
  label="${base%.png}"
  stddev="$(magick identify -format '%[fx:standard_deviation]' "$png" 2>/dev/null || echo "0")"
  dims="$(magick identify -format '%wx%h' "$png" 2>/dev/null || echo "0x0")"
  blank="$(python3 -c 'import sys; print("true" if float(sys.argv[1]) < 0.005 else "false")' "$stddev")"
  if [[ "$blank" == "true" ]]; then
    SANITY_FAIL=$((SANITY_FAIL + 1))
  fi

  diff_rmse="null"
  diff_status="no-baseline"
  if [[ -n "$BASELINE_DIR" ]]; then
    base_png="$BASELINE_DIR/$base"
    if [[ ! -f "$base_png" ]]; then
      diff_status="new"
      CHANGED_DIFFS+=("$png")
    else
      diff_out="$TMP_DIR/diff-$base"
      # magick compare exits 1 when images differ; capture stderr metric cleanly.
      raw_metric="$(magick compare -metric RMSE "$base_png" "$png" "$diff_out" 2>&1 || true)"
      norm_rmse="$(python3 -c '
import re, sys
m = re.search(r"\(([0-9.eE+-]+)\)", sys.argv[1])
print(m.group(1) if m else "1.0")
' "$raw_metric")"
      diff_rmse="$norm_rmse"
      changed="$(python3 -c 'import sys; print("true" if float(sys.argv[1]) > 0.002 else "false")' "$norm_rmse")"
      if [[ "$changed" == "true" ]]; then
        diff_status="changed"
        CHANGED_DIFFS+=("$diff_out")
      else
        diff_status="unchanged"
      fi
    fi
  fi

  MONTAGE_INPUTS+=("-label" "${label}\n${dims} sd=${stddev}" "$png")
  JSON_ENTRIES+=("$(python3 -c '
import json, sys
print(json.dumps({
    "file": sys.argv[1],
    "dimensions": sys.argv[2],
    "stddev": float(sys.argv[3]),
    "blank": sys.argv[4] == "true",
    "diffStatus": sys.argv[5],
    "diffRmse": None if sys.argv[6] == "null" else float(sys.argv[6]),
}))
' "$base" "$dims" "$stddev" "$blank" "$diff_status" "$diff_rmse")")
done

# Generate full contact sheet
CONTACT_SHEET="$OUT_DIR/matrix-contact-sheet.png"
magick montage "${MONTAGE_INPUTS[@]}" \
  -tile 4x -geometry 400x260+8+8 \
  -background '#14161a' -fill '#e6edf3' -pointsize 12 \
  "$CONTACT_SHEET"

DIFF_SHEET=""
if [[ ${#CHANGED_DIFFS[@]} -gt 0 ]]; then
  DIFF_SHEET="$OUT_DIR/diff-contact-sheet.png"
  DIFF_ARGS=()
  for d in "${CHANGED_DIFFS[@]}"; do
    DIFF_ARGS+=("-label" "$(basename "$d" .png)" "$d")
  done
  magick montage "${DIFF_ARGS[@]}" \
    -tile 4x -geometry 400x260+8+8 \
    -background '#1a1414' -fill '#f0f6fc' -pointsize 12 \
    "$DIFF_SHEET"
fi

python3 - "$REPORT_JSON" "$SANITY_FAIL" "$CONTACT_SHEET" "$DIFF_SHEET" "${JSON_ENTRIES[@]}" <<'PY'
import json, sys
out_path = sys.argv[1]
sanity_fail = int(sys.argv[2])
contact_sheet = sys.argv[3]
diff_sheet = sys.argv[4]
entries = [json.loads(x) for x in sys.argv[5:]]
report = {
    "ok": sanity_fail == 0,
    "imageCount": len(entries),
    "blankCount": sanity_fail,
    "contactSheet": contact_sheet,
    "diffContactSheet": diff_sheet or None,
    "images": entries,
}
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2)
print(f"visual-diff: checked {len(entries)} PNGs, blankCount={sanity_fail}, contactSheet={contact_sheet}")
PY

if [[ "$SANITY_FAIL" -gt 0 ]]; then
  exit 1
fi
