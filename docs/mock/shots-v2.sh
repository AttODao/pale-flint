#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
HTML="$DIR/pale-flint-v2.html"
OUT="$DIR/shots-v2"
HOST="hermes@attodesk.attodao.cc"
RDIR="/tmp/pale-flint-mock-v2-$$"

mkdir -p "$OUT"
ssh -o BatchMode=yes "$HOST" "mkdir -p '$RDIR'"
scp -q "$HTML" "$HOST:$RDIR/mock.html"

CHROME=$(ssh -n "$HOST" "ls -d /nix/store/*-playwright-browsers/chromium-*/chrome-linux64/chrome /nix/store/*-playwright-chromium*/chrome-linux*/chrome /nix/store/*-chromium-*/bin/chromium 2>/dev/null | head -1")
if [ -z "$CHROME" ]; then
  echo "ERROR: Chromium not found on $HOST" >&2
  exit 1
fi

SHOTS=(
  "01-tab-land-home-3btn|1660,1220|dev=tab-land&screen=home&nav=buttons"
  "02-tab-land-dock-peek-3btn|1660,1220|dev=tab-land&screen=workspace&nav=buttons&pop=dock-peek"
  "03-tab-land-workspace-futaba-3btn|1660,1220|dev=tab-land&screen=workspace&nav=buttons&pop=futaba"
  "04-tab-land-qs|1660,1220|dev=tab-land&screen=shade-qs"
  "05-tab-port-home-3btn|1140,1760|dev=tab-port&screen=home&nav=buttons"
  "06-desktop-calendar-dark|1660,1060|dev=desktop&screen=workspace&pop=calendar&calDay=20"
  "07-desktop-calendar-light|1660,1060|dev=desktop&screen=workspace&pop=calendar&theme=light&calDay=20"
  "08-desktop-greeter|1660,1060|dev=desktop&screen=greeter"
  "09-laptop-light-qs|1500,1060|dev=laptop&screen=shade-qs&theme=light"
  "10-desktop-jobs-hold|1660,1060|dev=desktop&screen=workspace&pop=jobs&hold=1"
)

for entry in "${SHOTS[@]}"; do
  IFS='|' read -r name size hash <<< "$entry"
  ssh -n "$HOST" "$CHROME --headless=new --no-sandbox --disable-gpu --hide-scrollbars --window-size=$size --virtual-time-budget=2000 --screenshot='$RDIR/$name.png' 'file://$RDIR/mock.html#$hash'" >/dev/null 2>&1
done

scp -q "$HOST:$RDIR/*.png" "$OUT/"
ssh -n "$HOST" "rm -rf '$RDIR'"
ls -lh "$OUT"
