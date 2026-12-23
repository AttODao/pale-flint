// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/SysmonModel.js" as SysmonModel

// Lightweight native Linux /proc + /sys system monitor service (zero external dependencies).
// Pauses its polling Timer completely whenever `active` is false (e.g. "sysmon" not in bar).
Scope {
    id: root

    property bool active: false
    property bool dpmsOff: false
    property var daemonClient: null
    readonly property bool daemonConnected: !!(daemonClient && daemonClient.connected)
    property bool _daemonSubscribed: false

    readonly property int intervalMs: {
        const raw = (Config.bar && Config.bar.sysmon && typeof Config.bar.sysmon.intervalMs === "number")
            ? Config.bar.sysmon.intervalMs
            : 3000;
        return Math.max(1000, Math.round(raw));
    }

    readonly property string thermalZone: (Config.bar && Config.bar.sysmon && typeof Config.bar.sysmon.thermalZone === "string")
        ? Config.bar.sysmon.thermalZone.trim()
        : ""

    property int cpuPercent: 0
    property int memPercent: 0
    property real memUsedGiB: 0
    property real memTotalGiB: 0
    property int tempCelsius: -1
    readonly property bool hasTemp: tempCelsius > 0
    property var cpuHistory: []
    property var memHistory: []
    readonly property int historyMaxSamples: 24

    property var _prevCpuSample: null

    function poll() {
        if (!root.active || root.dpmsOff || sampleProc.running) {
            return;
        }
        const tz = root.thermalZone;
        const script =
            "if [ -r /proc/stat ]; then read -r line < /proc/stat; printf 'STAT:%s\\n' \"$line\"; fi; " +
            "if [ -r /proc/meminfo ]; then " +
            "  while IFS= read -r l; do " +
            "    case \"$l\" in " +
            "      MemTotal:*|MemAvailable:*|MemFree:*|Buffers:*|Cached:*) printf 'MEM:%s\\n' \"$l\" ;; " +
            "    esac; " +
            "  done < /proc/meminfo; " +
            "fi; " +
            "tz=\"$1\"; tval=''; " +
            "if [ -n \"$tz\" ]; then " +
            "  if [ -r \"/sys/class/thermal/$tz/temp\" ]; then read -r tval < \"/sys/class/thermal/$tz/temp\"; " +
            "  elif [ -r \"$tz\" ]; then read -r tval < \"$tz\"; fi; " +
            "fi; " +
            "if [ -z \"$tval\" ]; then " +
            "  for f in /sys/class/thermal/thermal_zone*/temp /sys/class/hwmon/hwmon*/temp1_input; do " +
            "    if [ -r \"$f\" ]; then read -r tval < \"$f\"; if [ -n \"$tval\" ] && [ \"$tval\" -gt 0 ] 2>/dev/null; then break; fi; fi; " +
            "  done; " +
            "fi; " +
            "if [ -n \"$tval\" ]; then printf 'TEMP:%s\\n' \"$tval\"; fi";
        sampleProc.command = ["sh", "-c", script, "sh", tz];
        sampleProc.running = true;
    }

    function _applyRawOutput(raw) {
        if (!raw || raw.length === 0) return;
        const lines = String(raw).split(/\r?\n/);
        let statLine = "";
        const memLines = [];
        let tempRaw = "";

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (line.indexOf("STAT:") === 0) {
                statLine = line.slice(5);
            } else if (line.indexOf("MEM:") === 0) {
                memLines.push(line.slice(4));
            } else if (line.indexOf("TEMP:") === 0) {
                tempRaw = line.slice(5);
            }
        }

        if (statLine.length > 0) {
            const cpuRes = SysmonModel.parseProcStat(statLine, root._prevCpuSample);
            root._prevCpuSample = cpuRes.sample;
            root.cpuPercent = cpuRes.percent;
            root.cpuHistory = SysmonModel.appendHistorySample(root.cpuHistory, cpuRes.percent, root.historyMaxSamples);
        }

        if (memLines.length > 0) {
            const memRes = SysmonModel.parseProcMeminfo(memLines.join("\n"));
            root.memPercent = memRes.percent;
            root.memUsedGiB = memRes.usedGiB;
            root.memTotalGiB = memRes.totalGiB;
            root.memHistory = SysmonModel.appendHistorySample(root.memHistory, memRes.percent, root.historyMaxSamples);
        }

        root.tempCelsius = SysmonModel.parseThermalMillicelsius(tempRaw);
    }

    function applyDaemonSnapshot(data) {
        if (!data || typeof data !== "object") return;
        if (typeof data.cpuPercent === "number") {
            const c = Math.max(0, Math.min(100, Math.round(data.cpuPercent)));
            root.cpuPercent = c;
            root.cpuHistory = SysmonModel.appendHistorySample(root.cpuHistory, c, root.historyMaxSamples);
        }
        if (typeof data.memPercent === "number") {
            const m = Math.max(0, Math.min(100, Math.round(data.memPercent)));
            root.memPercent = m;
            root.memHistory = SysmonModel.appendHistorySample(root.memHistory, m, root.historyMaxSamples);
        }
        if (typeof data.memUsedGiB === "number") root.memUsedGiB = data.memUsedGiB;
        if (typeof data.memTotalGiB === "number") root.memTotalGiB = data.memTotalGiB;
        if (typeof data.tempCelsius === "number") root.tempCelsius = Math.round(data.tempCelsius);
    }

    function _syncDaemonSubscription() {
        if (!root.daemonConnected) {
            root._daemonSubscribed = false;
            return;
        }
        const want = root.active && !root.dpmsOff;
        if (want && !root._daemonSubscribed) {
            root._daemonSubscribed = true;
            root.daemonClient.call("sysmon.subscribe", {
                intervalMs: root.intervalMs,
                includeProcesses: false
            }, function(ok, data) {
                if (ok && data) root.applyDaemonSnapshot(data);
            });
        } else if (!want && root._daemonSubscribed) {
            root._daemonSubscribed = false;
            root.daemonClient.call("sysmon.unsubscribe", {}, null);
        }
    }

    onActiveChanged: {
        if (!active) {
            pollTimer.stop();
        }
        _syncDaemonSubscription();
    }

    onDpmsOffChanged: _syncDaemonSubscription()
    onDaemonConnectedChanged: _syncDaemonSubscription()

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "sysmon" && root.active && !root.dpmsOff) {
                root.applyDaemonSnapshot(data);
            }
        }
    }

    Timer {
        id: pollTimer
        interval: root.intervalMs
        repeat: true
        running: root.active && !root.dpmsOff && !root.daemonConnected
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    Process {
        id: sampleProc
        stdout: StdioCollector {
            onStreamFinished: root._applyRawOutput(text)
        }
    }
}
