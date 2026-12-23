// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/SysmonAppModel.js" as SysmonAppModel

// Live telemetry, process control, storage scan, and safe cleanup service
// driving pale-flint-sysmon-probe and pale-flint-sysmon-cleanup.
Scope {
    id: root

    property bool active: true
    property bool paused: false
    property int intervalMs: SysmonAppModel.DEFAULT_INTERVAL_MS
    property string activeTab: SysmonAppModel.DEFAULT_TAB
    property var daemonClient: null
    readonly property bool daemonConnected: !!(daemonClient && daemonClient.connected)
    property bool _daemonSubscribed: false

    // Live reactive telemetry from snapshot
    property var hostInfo: ({
        hostname: "",
        kernel: "",
        arch: "",
        osPretty: "",
        uptimeSec: 0,
        loadAvg: [0, 0, 0],
        nixGeneration: 0
    })
    property int cpuPercent: 0
    property var coreMetrics: []
    property var cpuHistory: []
    property real tempCelsius: -1
    property var tempHistory: []

    property int memPercent: 0
    property real memUsedBytes: 0
    property real memTotalBytes: 0
    property real memAppsBytes: 0
    property real memCacheBytes: 0
    property real memSwapUsedBytes: 0
    property real memSwapTotalBytes: 0
    property real zramUsedBytes: 0
    property var memHistory: []

    property bool gpuAvailable: false
    property string gpuName: ""
    property int gpuPercent: 0
    property int gpuFreqMHz: 0
    property real gpuTempCelsius: -1

    property bool batteryAvailable: false
    property int batteryPercent: 0
    property string batteryStatus: ""
    property real batteryPowerW: 0
    property var batteryPowerHistory: []
    property real batteryTempC: -1
    property real batteryRemainingMin: -1
    property real batteryChargeLimit: -1

    property real netRxRate: 0
    property real netTxRate: 0
    property var netRxHistory: []
    property var netTxHistory: []
    property string netSummary: ""

    property real diskReadRate: 0
    property real diskWriteRate: 0
    property var thermals: []
    property var rootFs: ({
        mountpoint: "/",
        device: "",
        fstype: "",
        totalBytes: 0,
        usedBytes: 0,
        availableBytes: 0,
        percent: 0
    })

    // Process state
    property var processes: []
    property int totalThreads: 0
    property int selfPid: 0
    property int shellPid: 0
    property bool processesLoading: false
    property string lastSignalStatus: ""

    // Storage & Cleanup state
    property var mounts: []
    property var storageCategories: ({})
    property var largestDirs: []
    property string storageScannedAt: ""
    property bool storageScanning: false

    property var cleanupItems: []
    property int nixGeneration: 0
    property string nixPolicy: SysmonAppModel.DEFAULT_NIX_POLICY
    property bool cleanupScanning: false
    property bool cleanupRunning: false
    property string cleanupPhase: "idle" // "idle" | "confirm" | "running" | "done" | "error"
    property var cleanupLogLines: []
    property real cleanupLastFreedBytes: 0
    property int cleanupFailedCount: 0
    property string lastError: ""

    // Monotonic revision bumped whenever chart histories update
    property int historyRevision: 0

    readonly property real reclaimableBytes: {
        const arr = ListUtil.toArray(root.cleanupItems);
        let sum = 0;
        for (let i = 0; i < arr.length; i++) {
            const it = arr[i];
            if (!it || !it.available) continue;
            if (it.defaultSelected) {
                const est = Number(it.estimatedBytes);
                if (isFinite(est) && est > 0) sum += est;
            }
        }
        return sum;
    }

    // Internal previous samples for delta computation
    property var _prevCpuTotal: null
    property var _prevCpuCores: []
    property var _prevNetBytes: null
    property var _prevDiskBytes: null
    property real _prevSnapshotMs: 0
    property int _tickCounter: 0
    property bool _storageScannedOnce: false
    property bool _cleanupScannedOnce: false
    property var _prevProcTicks: ({})
    property real _prevProcMs: 0

    readonly property string _probeFallback: String(Qt.resolvedUrl("../../helpers/sysmon-probe")).replace(/^file:\/\//, "")
    readonly property string _cleanupFallback: String(Qt.resolvedUrl("../../helpers/sysmon-cleanup")).replace(/^file:\/\//, "")

    function _helperCommand(binName, fallbackPath, extraArgs) {
        const script =
            "bin=\"$1\"; fb=\"$2\"; shift 2; " +
            "if command -v \"$bin\" >/dev/null 2>&1; then exec \"$bin\" \"$@\"; fi; " +
            "if [ -x \"$fb\" ]; then exec \"$fb\" \"$@\"; fi; " +
            "exec python3 \"$fb\" \"$@\"";
        return ["sh", "-c", script, "sh", binName, fallbackPath].concat(extraArgs);
    }

    function togglePaused() {
        root.paused = !root.paused;
        if (!root.paused && root.active) {
            pollTick();
        }
    }

    function cycleInterval() {
        const opts = SysmonAppModel.INTERVAL_OPTIONS_MS;
        let idx = 0;
        for (let i = 0; i < opts.length; i++) {
            if (opts[i] === root.intervalMs) {
                idx = (i + 1) % opts.length;
                break;
            }
        }
        root.intervalMs = opts[idx];
    }

    function setIntervalMs(ms) {
        const n = Number(ms);
        const opts = SysmonAppModel.INTERVAL_OPTIONS_MS;
        for (let i = 0; i < opts.length; i++) {
            if (opts[i] === n) {
                root.intervalMs = n;
                return;
            }
        }
    }

    function setNixPolicy(policy) {
        if (!SysmonAppModel.isValidNixPolicy(policy)) return;
        if (root.nixPolicy === policy) return;
        root.nixPolicy = policy;
        scanCleanup();
    }

    function setCleanupPhase(phase) {
        root.cleanupPhase = String(phase || "idle");
    }

    function resetCleanupPhase() {
        if (!root.cleanupRunning) {
            root.cleanupPhase = "idle";
        }
    }

    function pollTick() {
        if (!root.active || root.paused) return;
        root._tickCounter += 1;
        pollSnapshot();
        if (root.activeTab === "processes") {
            refreshProcesses();
        } else if (root.activeTab === "overview" && (root._tickCounter === 1 || root._tickCounter % 2 === 0)) {
            refreshProcesses();
        }
        if (!root._storageScannedOnce && (root.activeTab === "overview" || root.activeTab === "storage")) {
            scanStorage();
        }
        if (!root._cleanupScannedOnce && (root.activeTab === "overview" || root.activeTab === "cleanup" || root.activeTab === "storage")) {
            scanCleanup();
        }
    }

    function pollSnapshot() {
        if (snapshotProc.running) return;
        snapshotProc.command = _helperCommand("pale-flint-sysmon-probe", root._probeFallback, ["snapshot"]);
        snapshotProc.running = true;
    }

    function refreshProcesses() {
        if (procListProc.running) return;
        root.processesLoading = true;
        procListProc.command = _helperCommand("pale-flint-sysmon-probe", root._probeFallback, ["processes"]);
        procListProc.running = true;
    }

    function scanStorage() {
        if (storageProc.running) return;
        root._storageScannedOnce = true;
        root.storageScanning = true;
        storageProc.command = _helperCommand("pale-flint-sysmon-probe", root._probeFallback, ["storage"]);
        storageProc.running = true;
    }

    function scanCleanup() {
        if (cleanupScanProc.running) return;
        root._cleanupScannedOnce = true;
        root.cleanupScanning = true;
        cleanupScanProc.command = _helperCommand(
            "pale-flint-sysmon-probe",
            root._probeFallback,
            ["cleanup-scan", "--nix-policy", root.nixPolicy]
        );
        cleanupScanProc.running = true;
    }

    function sendSignal(pid, signalName) {
        if (signalProc.running) return false;
        const targetPid = Number(pid);
        const procs = ListUtil.toArray(root.processes);
        let found = null;
        for (let i = 0; i < procs.length; i++) {
            if (procs[i] && Number(procs[i].pid) === targetPid) {
                found = procs[i];
                break;
            }
        }
        if (!found || !SysmonAppModel.canSafelySignalProcess(found, root.shellPid, root.selfPid)) {
            root.lastSignalStatus = "Protected process (PID " + targetPid + ")";
            return false;
        }
        const sig = (String(signalName || "").toUpperCase() === "SIGKILL" || String(signalName || "").toUpperCase() === "KILL")
            ? "KILL"
            : "TERM";
        root.lastSignalStatus = "Sending SIG" + sig + " to PID " + targetPid + "...";
        signalProc.command = ["kill", "-" + sig, String(targetPid)];
        signalProc.running = true;
        return true;
    }

    function runCleanup(selectedIds, downloadFiles) {
        if (cleanupExecProc.running) return false;
        const idArr = ListUtil.toArray(selectedIds);
        const cleanIds = [];
        for (let i = 0; i < idArr.length; i++) {
            const s = String(idArr[i] || "").trim();
            if (s.length > 0) cleanIds.push(s);
        }
        if (cleanIds.length === 0) return false;

        const args = [
            "--execute",
            "--items", cleanIds.join(","),
            "--nix-policy", root.nixPolicy
        ];
        const dlArr = ListUtil.toArray(downloadFiles);
        if (dlArr.length > 0) {
            args.push("--download-files", JSON.stringify(dlArr));
        }

        root.cleanupRunning = true;
        root.cleanupPhase = "running";
        root.cleanupLogLines = [];
        root.cleanupLastFreedBytes = 0;
        root.cleanupFailedCount = 0;
        root.lastError = "";
        cleanupExecProc.command = _helperCommand("pale-flint-sysmon-cleanup", root._cleanupFallback, args);
        cleanupExecProc.running = true;
        return true;
    }

    function _appendCleanupLog(line) {
        const next = ListUtil.toArray(root.cleanupLogLines).slice();
        next.push(String(line || ""));
        if (next.length > 200) {
            root.cleanupLogLines = next.slice(next.length - 200);
        } else {
            root.cleanupLogLines = next;
        }
    }

    function _applySnapshot(raw) {
        const text = String(raw || "").trim();
        if (text.length === 0) return;
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            root.lastError = "snapshot JSON parse error";
            return;
        }
        if (!data || typeof data !== "object") return;
        root.lastError = "";

        const nowMs = Date.now();
        const elapsedMs = root._prevSnapshotMs > 0 ? Math.max(100, nowMs - root._prevSnapshotMs) : root.intervalMs;
        root._prevSnapshotMs = nowMs;

        if (data.host && typeof data.host === "object") {
            root.hostInfo = data.host;
            const gen = Number(data.host.nixGeneration);
            if (isFinite(gen) && gen > 0 && root.nixGeneration <= 0) {
                root.nixGeneration = gen;
            }
        }

        if (data.cpu && typeof data.cpu === "object") {
            const curTotal = data.cpu.total || null;
            const cpuPct = SysmonAppModel.computeCpuDelta(root._prevCpuTotal, curTotal);
            root._prevCpuTotal = curTotal;
            root.cpuPercent = cpuPct;
            root.cpuHistory = SysmonAppModel.appendHistory(root.cpuHistory, cpuPct, 60);

            const curCores = ListUtil.toArray(data.cpu.cores);
            root.coreMetrics = SysmonAppModel.computeCoreDeltas(root._prevCpuCores, curCores);
            root._prevCpuCores = curCores;
        }

        if (data.memory && typeof data.memory === "object") {
            const totalB = Number(data.memory.totalBytes) || 0;
            const usedB = Number(data.memory.usedBytes) || 0;
            const appsB = Number(data.memory.appsBytes) || 0;
            const cacheB = Number(data.memory.buffersCachedBytes) || 0;
            const swapUsedB = Number(data.memory.swapUsedBytes) || 0;
            const swapTotalB = Number(data.memory.swapTotalBytes) || 0;
            const zramB = Number(data.memory.zramUsedBytes) || 0;
            root.memTotalBytes = totalB;
            root.memUsedBytes = usedB;
            root.memAppsBytes = appsB;
            root.memCacheBytes = cacheB;
            root.memSwapUsedBytes = swapUsedB;
            root.memSwapTotalBytes = swapTotalB;
            root.zramUsedBytes = zramB;
            const mPct = totalB > 0 ? Math.max(0, Math.min(100, Math.round((usedB / totalB) * 100))) : 0;
            root.memPercent = mPct;
            root.memHistory = SysmonAppModel.appendHistory(root.memHistory, mPct, 60);
        }

        if (data.gpu && typeof data.gpu === "object") {
            root.gpuAvailable = !!data.gpu.available;
            root.gpuName = String(data.gpu.name || "");
            root.gpuPercent = Math.max(0, Math.min(100, Math.round(Number(data.gpu.busyPercent) || 0)));
            root.gpuFreqMHz = Math.max(0, Math.round(Number(data.gpu.freqMHz) || 0));
            const gTemp = Number(data.gpu.tempCelsius);
            root.gpuTempCelsius = isFinite(gTemp) ? gTemp : -1;
        }

        if (data.battery && typeof data.battery === "object") {
            root.batteryAvailable = !!data.battery.available;
            root.batteryPercent = Math.max(0, Math.min(100, Math.round(Number(data.battery.percent) || 0)));
            root.batteryStatus = String(data.battery.status || "");
            const pW = Number(data.battery.powerWatts);
            root.batteryPowerW = isFinite(pW) ? pW : 0;
            root.batteryPowerHistory = SysmonAppModel.appendHistory(root.batteryPowerHistory, root.batteryPowerW, 60);
            const bTemp = data.battery.tempCelsius;
            root.batteryTempC = (bTemp !== null && bTemp !== undefined && isFinite(Number(bTemp))) ? Number(bTemp) : -1;
            const bRem = data.battery.remainingMinutes;
            root.batteryRemainingMin = (bRem !== null && bRem !== undefined && isFinite(Number(bRem))) ? Number(bRem) : -1;
            const bLim = data.battery.chargeLimitPercent;
            root.batteryChargeLimit = (bLim !== null && bLim !== undefined && isFinite(Number(bLim))) ? Number(bLim) : -1;
        }

        if (data.network && typeof data.network === "object") {
            const rxB = Number(data.network.totalRxBytes) || 0;
            const txB = Number(data.network.totalTxBytes) || 0;
            if (root._prevNetBytes !== null) {
                root.netRxRate = SysmonAppModel.computeRateBytesPerSec(root._prevNetBytes.rx, rxB, elapsedMs);
                root.netTxRate = SysmonAppModel.computeRateBytesPerSec(root._prevNetBytes.tx, txB, elapsedMs);
            }
            root._prevNetBytes = { rx: rxB, tx: txB };
            root.netRxHistory = SysmonAppModel.appendHistory(root.netRxHistory, root.netRxRate, 60);
            root.netTxHistory = SysmonAppModel.appendHistory(root.netTxHistory, root.netTxRate, 60);

            const ifaces = ListUtil.toArray(data.network.interfaces);
            const activeNames = [];
            for (let i = 0; i < ifaces.length; i++) {
                const inf = ifaces[i];
                if (inf && inf.isUp && inf.name) {
                    activeNames.push(String(inf.name));
                }
            }
            root.netSummary = activeNames.length > 0 ? activeNames.join(", ") : "—";
        }

        if (data.diskIo && typeof data.diskIo === "object") {
            const rB = Number(data.diskIo.readBytes) || 0;
            const wB = Number(data.diskIo.writeBytes) || 0;
            if (root._prevDiskBytes !== null) {
                root.diskReadRate = SysmonAppModel.computeRateBytesPerSec(root._prevDiskBytes.r, rB, elapsedMs);
                root.diskWriteRate = SysmonAppModel.computeRateBytesPerSec(root._prevDiskBytes.w, wB, elapsedMs);
            }
            root._prevDiskBytes = { r: rB, w: wB };
        }

        const th = ListUtil.toArray(data.thermals);
        root.thermals = th;
        let maxTemp = -1;
        for (let t = 0; t < th.length; t++) {
            const tc = Number(th[t] && th[t].tempCelsius);
            if (isFinite(tc) && tc > maxTemp) {
                maxTemp = tc;
            }
        }
        root.tempCelsius = maxTemp;
        if (maxTemp > 0) {
            root.tempHistory = SysmonAppModel.appendHistory(root.tempHistory, maxTemp, 60);
        }

        root.historyRevision += 1;
    }

    function _applyProcesses(raw) {
        root.processesLoading = false;
        const text = String(raw || "").trim();
        if (text.length === 0) return;
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!data || typeof data !== "object") return;
        const nowMs = Date.now();
        const elapsedSec = root._prevProcMs > 0 ? Math.max(0.2, (nowMs - root._prevProcMs) / 1000.0) : 0;
        root._prevProcMs = nowMs;

        root.totalThreads = Number(data.totalThreads) || 0;
        root.selfPid = Number(data.selfPid) || 0;

        const rawProcs = ListUtil.toArray(data.processes);
        const nextTicks = {};
        const enriched = [];
        for (let i = 0; i < rawProcs.length; i++) {
            const p = rawProcs[i];
            if (!p || typeof p !== "object") continue;
            const pidKey = String(p.pid);
            const curTicks = Number(p.cpuTicks) || 0;
            nextTicks[pidKey] = curTicks;
            let cpuPct = 0;
            if (elapsedSec > 0 && root._prevProcTicks[pidKey] !== undefined) {
                const dTicks = Math.max(0, curTicks - Number(root._prevProcTicks[pidKey]));
                // Linux USER_HZ is typically 100 ticks/sec
                cpuPct = Math.min(100, Math.round((dTicks / (elapsedSec * 100.0)) * 1000) / 10);
            }
            enriched.push({
                pid: Number(p.pid) || 0,
                ppid: Number(p.ppid) || 0,
                uid: Number(p.uid) || 0,
                name: String(p.name || ""),
                cmdline: String(p.cmdline || ""),
                unit: String(p.unit || ""),
                kind: String(p.kind || "system"),
                cpuTicks: curTicks,
                cpuPercent: cpuPct,
                rssBytes: Number(p.rssBytes) || 0,
                state: String(p.state || ""),
                canSignal: !!p.canSignal
            });
        }
        root._prevProcTicks = nextTicks;
        root.processes = enriched;
    }

    function _applyStorage(raw) {
        root.storageScanning = false;
        const text = String(raw || "").trim();
        if (text.length === 0) return;
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!data || typeof data !== "object") return;
        const mList = ListUtil.toArray(data.mounts);
        root.mounts = mList;
        for (let i = 0; i < mList.length; i++) {
            if (mList[i] && mList[i].mountpoint === "/") {
                root.rootFs = mList[i];
                break;
            }
        }
        if (data.categories && typeof data.categories === "object") {
            root.storageCategories = data.categories;
        }
        root.largestDirs = ListUtil.toArray(data.largestDirs);
        const now = new Date();
        const hh = ("0" + now.getHours()).slice(-2);
        const mm = ("0" + now.getMinutes()).slice(-2);
        const ss = ("0" + now.getSeconds()).slice(-2);
        root.storageScannedAt = hh + ":" + mm + ":" + ss;
    }

    function _applyCleanupScan(raw) {
        root.cleanupScanning = false;
        const text = String(raw || "").trim();
        if (text.length === 0) return;
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!data || typeof data !== "object") return;
        root.cleanupItems = ListUtil.toArray(data.items);
        const gen = Number(data.nixGeneration);
        if (isFinite(gen) && gen > 0) {
            root.nixGeneration = gen;
        }
    }

    function _handleCleanupEvent(line) {
        const trimmed = String(line || "").trim();
        if (trimmed.length === 0) return;
        let ev = null;
        try {
            ev = JSON.parse(trimmed);
        } catch (e) {
            _appendCleanupLog(trimmed);
            return;
        }
        if (!ev || typeof ev !== "object") return;
        const kind = String(ev.event || "");
        if (kind === "start") {
            _appendCleanupLog("▶ Start cleanup (" + ListUtil.toArray(ev.items).join(", ") + ")");
        } else if (kind === "item_start") {
            _appendCleanupLog("• Cleaning " + String(ev.id || "") + "...");
        } else if (kind === "item_done") {
            const freed = Number(ev.freedBytes) || 0;
            root.cleanupLastFreedBytes += freed;
            _appendCleanupLog("✓ " + String(ev.id || "") + " (" + SysmonAppModel.formatBytes(freed) + ")");
        } else if (kind === "item_error") {
            const errMsg = String(ev.error || "failed");
            root.cleanupFailedCount += 1;
            if (root.lastError.length === 0) root.lastError = errMsg;
            _appendCleanupLog("✕ " + String(ev.id || "") + ": " + errMsg);
        } else if (kind === "auth_cancelled") {
            const msg = String(ev.message || "Authentication cancelled");
            _appendCleanupLog("⊘ " + msg);
            if (root.cleanupFailedCount === 0) {
                root.cleanupPhase = "cancelled";
            }
        } else if (kind === "summary") {
            const freed = Number(ev.freedBytes);
            if (isFinite(freed) && freed >= 0) root.cleanupLastFreedBytes = freed;
            const failedArr = ListUtil.toArray(ev.failed);
            const failed = Math.max(failedArr.length, root.cleanupFailedCount);
            root.cleanupFailedCount = failed;
            if (ev.cancelled && failed === 0) {
                root.cleanupPhase = "cancelled";
            } else {
                _appendCleanupLog("■ Done — freed " + SysmonAppModel.formatBytes(root.cleanupLastFreedBytes));
                if (root.cleanupPhase !== "cancelled") {
                    root.cleanupPhase = failed > 0 ? "error" : "done";
                }
            }
        } else if (kind === "done") {
            root.cleanupLastFreedBytes = Number(ev.totalFreedBytes) || root.cleanupLastFreedBytes;
            const failed = Number(ev.failedCount) || root.cleanupFailedCount;
            root.cleanupFailedCount = failed;
            _appendCleanupLog("■ Done — freed " + SysmonAppModel.formatBytes(root.cleanupLastFreedBytes));
            if (root.cleanupPhase !== "cancelled") {
                root.cleanupPhase = failed > 0 ? "error" : "done";
            }
        } else if (kind === "error") {
            const errMsg = String(ev.message || ev.code || "error");
            root.cleanupFailedCount += 1;
            if (root.lastError.length === 0) root.lastError = errMsg;
            _appendCleanupLog("✕ " + errMsg);
            root.cleanupPhase = "error";
        }
    }

    function _syncDaemonSubscription() {
        if (!root.daemonConnected) {
            root._daemonSubscribed = false;
            return;
        }
        const want = root.active && !root.paused;
        if (want) {
            root._daemonSubscribed = true;
            const wantProcs = (root.activeTab === "processes" || root.activeTab === "overview");
            root.daemonClient.call("sysmon.subscribe", {
                intervalMs: root.intervalMs,
                includeProcesses: wantProcs
            }, function(ok, data) {
                if (ok && data) root._applyDaemonPayload(data);
            });
        } else if (root._daemonSubscribed) {
            root._daemonSubscribed = false;
            root.daemonClient.call("sysmon.unsubscribe", {}, null);
        }
    }

    function _applyDaemonPayload(data) {
        if (!data || typeof data !== "object") return;
        root._applySnapshot(JSON.stringify(data));
        if (ListUtil.isListLike(data.processes)) {
            root._applyProcesses(JSON.stringify({
                processes: data.processes,
                totalThreads: data.totalThreads || 0,
                selfPid: data.selfPid || 0
            }));
        }
    }

    onActiveTabChanged: {
        if (!root.active) return;
        _syncDaemonSubscription();
        if (root.activeTab === "processes" && !root.daemonConnected) {
            refreshProcesses();
        } else if (root.activeTab === "storage" && !root._storageScannedOnce) {
            scanStorage();
        } else if (root.activeTab === "cleanup" && !root._cleanupScannedOnce) {
            scanCleanup();
        }
    }

    onActiveChanged: {
        if (!active) {
            pollTimer.stop();
        }
        _syncDaemonSubscription();
    }

    onPausedChanged: _syncDaemonSubscription()
    onIntervalMsChanged: _syncDaemonSubscription()
    onDaemonConnectedChanged: _syncDaemonSubscription()

    Connections {
        target: root.daemonClient
        enabled: root.daemonClient !== null
        function onEventReceived(topic, data) {
            if (topic === "sysmon" && root.active && !root.paused) {
                root._applyDaemonPayload(data);
            }
        }
    }

    Timer {
        id: pollTimer
        interval: root.intervalMs
        repeat: true
        running: root.active && !root.paused && !root.daemonConnected
        triggeredOnStart: true
        onTriggered: root.pollTick()
    }

    Process {
        id: snapshotProc
        stdout: StdioCollector {
            onStreamFinished: root._applySnapshot(this.text)
        }
    }

    Process {
        id: procListProc
        stdout: StdioCollector {
            onStreamFinished: root._applyProcesses(this.text)
        }
        onExited: root.processesLoading = false
    }

    Process {
        id: storageProc
        stdout: StdioCollector {
            onStreamFinished: root._applyStorage(this.text)
        }
        onExited: root.storageScanning = false
    }

    Process {
        id: cleanupScanProc
        stdout: StdioCollector {
            onStreamFinished: root._applyCleanupScan(this.text)
        }
        onExited: root.cleanupScanning = false
    }

    Process {
        id: signalProc
        onExited: function(code) {
            if (code === 0) {
                root.lastSignalStatus = "Signal delivered";
                root.refreshProcesses();
            } else {
                root.lastSignalStatus = "Signal failed (exit " + code + ")";
            }
        }
    }

    Process {
        id: cleanupExecProc
        stdout: SplitParser {
            onRead: function(line) {
                root._handleCleanupEvent(line);
            }
        }
        stderr: StdioCollector {
            id: cleanupExecStderr
        }
        onExited: function(code) {
            root.cleanupRunning = false;
            const errOut = String(cleanupExecStderr.text || "").trim();
            if (code !== 0 && root.cleanupPhase !== "cancelled") {
                if (errOut.length > 0) {
                    const errLines = errOut.split(/\r?\n/);
                    for (let i = 0; i < errLines.length; i++) {
                        const l = errLines[i].trim();
                        if (l.length > 0) root._appendCleanupLog("✕ " + l);
                    }
                    if (root.lastError.length === 0) root.lastError = errOut;
                }
                if (root.cleanupFailedCount === 0) root.cleanupFailedCount = 1;
            }
            if (root.cleanupPhase === "running") {
                root.cleanupPhase = (code === 0 && root.cleanupFailedCount === 0) ? "done" : "error";
            }
            root.scanStorage();
            root.scanCleanup();
        }
    }
}
