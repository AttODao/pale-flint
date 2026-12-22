// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Scope {
    id: root

    property real brightness: 0.7
    property bool available: false

    signal osdRequested(string icon, string label, real value, bool muted, bool showBar)

    Component.onCompleted: refresh()

    function _brightnessIcon(val) {
        if (val < 0.34) return "󰃞";
        if (val < 0.67) return "󰃟";
        return "󰃠";
    }

    function refresh() {
        if (!readProc.running) {
            readProc.running = true;
        }
    }

    function setBrightness(nextVal) {
        const clamped = Math.max(0.02, Math.min(1.0, nextVal));
        brightness = clamped;
        const pct = Math.round(clamped * 100);
        writeRunner.coalesce([
            "sh", "-c",
            "if command -v brightnessctl >/dev/null 2>&1; then " +
            "  brightnessctl -q set \"$1%\"; " +
            "else " +
            "  for d in /sys/class/backlight/*; do " +
            "    if [ -w \"$d/brightness\" ] && [ -r \"$d/max_brightness\" ]; then " +
            "      max=$(cat \"$d/max_brightness\" 2>/dev/null); " +
            "      if [ -n \"$max\" ] && [ \"$max\" -gt 0 ]; then " +
            "        val=$(( (max * $1 + 50) / 100 )); " +
            "        [ \"$val\" -lt 1 ] && val=1; " +
            "        [ \"$val\" -gt \"$max\" ] && val=$max; " +
            "        printf '%s\\n' \"$val\" > \"$d/brightness\"; " +
            "        exit 0; " +
            "      fi; " +
            "    fi; " +
            "  done; " +
            "fi",
            "sh", String(pct)
        ]);
        osdRequested(_brightnessIcon(clamped), pct + "%", clamped, false, true);
    }

    function stepBrightness(delta) {
        setBrightness(brightness + delta);
    }

    function handleAction(action) {
        if (action === "up") {
            stepBrightness(0.05);
        } else if (action === "down") {
            stepBrightness(-0.05);
        }
    }

    Process {
        id: readProc
        command: [
            "sh", "-c",
            "if command -v brightnessctl >/dev/null 2>&1; then " +
            "  cur=$(brightnessctl g 2>/dev/null); max=$(brightnessctl m 2>/dev/null); " +
            "  if [ -n \"$cur\" ] && [ -n \"$max\" ] && [ \"$max\" -gt 0 ]; then echo \"$cur $max\"; exit 0; fi; " +
            "fi; " +
            "for d in /sys/class/backlight/*; do " +
            "  if [ -r \"$d/brightness\" ] && [ -r \"$d/max_brightness\" ]; then " +
            "    echo \"$(cat \"$d/brightness\") $(cat \"$d/max_brightness\")\"; exit 0; " +
            "  fi; " +
            "done"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                const parts = String(line || "").trim().split(/\s+/);
                if (parts.length >= 2) {
                    const cur = Number(parts[0]);
                    const max = Number(parts[1]);
                    if (!isNaN(cur) && !isNaN(max) && max > 0) {
                        root.brightness = Math.max(0, Math.min(1, cur / max));
                        root.available = true;
                    }
                }
            }
        }
    }

    CommandRunner {
        id: writeRunner
    }
}
