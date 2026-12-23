import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/SysmonAppModel.js" as SysmonAppModel
import "../../shell/components"
import "../../shell/surfaces/sysmon"

Item {
    id: root
    width: 1200
    height: 900

    QtObject {
        id: mockService

        property bool active: true
        property bool paused: false
        property int intervalMs: 2000
        property string activeTab: "overview"
        property int historyRevision: 1

        property var hostInfo: ({
            hostname: "attopad-tablet-long-hostname",
            kernel: "6.18.68-xanmod1",
            arch: "aarch64",
            osPretty: "NixOS 27.05 (Axolotl)",
            uptimeSec: 359735,
            loadAvg: [0.42, 0.38, 0.31],
            nixGeneration: 78
        })

        property int cpuPercent: 34
        property var coreMetrics: [
            { id: 0, label: "CPU 0", percent: 45, freqKHz: 2800000, governor: "schedutil" },
            { id: 1, label: "CPU 1", percent: 30, freqKHz: 2400000, governor: "schedutil" },
            { id: 2, label: "CPU 2", percent: 88, freqKHz: 3100000, governor: "schedutil" },
            { id: 3, label: "CPU 3", percent: 18, freqKHz: 1800000, governor: "schedutil" }
        ]
        property var cpuHistory: [12, 18, 25, 34, 42, 38, 30, 34]
        property real tempCelsius: 46.5
        property var tempHistory: [41, 42, 44, 46, 47, 46, 45, 46.5]

        property int memPercent: 57
        property real memUsedBytes: 6.8 * 1024 * 1024 * 1024
        property real memTotalBytes: 12.0 * 1024 * 1024 * 1024
        property real memAppsBytes: 4.9 * 1024 * 1024 * 1024
        property real memCacheBytes: 1.9 * 1024 * 1024 * 1024
        property real memSwapUsedBytes: 420 * 1024 * 1024
        property real memSwapTotalBytes: 4.0 * 1024 * 1024 * 1024
        property real zramUsedBytes: 380 * 1024 * 1024
        property var memHistory: [52, 54, 55, 56, 57, 57, 56, 57]

        property bool gpuAvailable: true
        property string gpuName: "Adreno 750"
        property int gpuPercent: 22
        property int gpuFreqMHz: 850
        property real gpuTempCelsius: 44.0

        property bool batteryAvailable: true
        property int batteryPercent: 78
        property string batteryStatus: "Discharging"
        property real batteryPowerW: 6.4
        property var batteryPowerHistory: [5.2, 6.0, 6.8, 7.1, 6.5, 6.4]
        property real batteryTempC: 31.2
        property real batteryRemainingMin: 315
        property real batteryChargeLimit: 80

        property real netRxRate: 1450000
        property real netTxRate: 320000
        property var netRxHistory: [120000, 450000, 980000, 1450000]
        property var netTxHistory: [60000, 180000, 290000, 320000]
        property string netSummary: "wlan0, tailscale0"

        property real diskReadRate: 24 * 1024 * 1024
        property real diskWriteRate: 8.5 * 1024 * 1024
        property var thermals: [
            { id: "tz0", label: "soc-thermal-cluster-0-very-long-sensor-name", tempCelsius: 46.5, criticalCelsius: 105, throttling: false },
            { id: "tz1", label: "gpu-thermal", tempCelsius: 84.2, criticalCelsius: 100, throttling: true }
        ]
        property var rootFs: ({
            mountpoint: "/",
            device: "/dev/nvme0n1p2",
            fstype: "ext4",
            totalBytes: 256.0 * 1024 * 1024 * 1024,
            usedBytes: 199.7 * 1024 * 1024 * 1024,
            availableBytes: 41.2 * 1024 * 1024 * 1024,
            percent: 78.0
        })

        property var processes: [
            { pid: 1, ppid: 0, uid: 0, name: "systemd", cmdline: "/run/current-system/systemd/lib/systemd/systemd", unit: "init.scope", kind: "system", cpuTicks: 1200, cpuPercent: 0.4, rssBytes: 15 * 1024 * 1024, state: "S", canSignal: false },
            { pid: 2048, ppid: 1, uid: 1000, name: "firefox-very-long-process-name-for-bounds-audit", cmdline: "/nix/store/abcdef/bin/firefox --new-window https://example.org", unit: "app-firefox.scope", kind: "app", cpuTicks: 8400, cpuPercent: 18.5, rssBytes: 1420 * 1024 * 1024, state: "R", canSignal: true },
            { pid: 3096, ppid: 1, uid: 1000, name: "droidloom-session", cmdline: "/usr/bin/droidloom-container --display", unit: "droidloom.service", kind: "droidloom", cpuTicks: 4200, cpuPercent: 9.2, rssBytes: 860 * 1024 * 1024, state: "S", canSignal: true }
        ]
        property int totalThreads: 240
        property int selfPid: 99999
        property int shellPid: 88888
        property bool processesLoading: false
        property string lastSignalStatus: ""

        property var mounts: [
            { mountpoint: "/", device: "/dev/nvme0n1p2", fstype: "ext4", totalBytes: 256.0 * 1024 * 1024 * 1024, usedBytes: 199.7 * 1024 * 1024 * 1024, availableBytes: 41.2 * 1024 * 1024 * 1024, percent: 78.0 },
            { mountpoint: "/boot", device: "/dev/nvme0n1p1", fstype: "vfat", totalBytes: 1024 * 1024 * 1024, usedBytes: 210 * 1024 * 1024, availableBytes: 814 * 1024 * 1024, percent: 20.5 }
        ]
        property var storageCategories: ({
            nixStore: 68.0 * 1024 * 1024 * 1024,
            droidloom: 24.0 * 1024 * 1024 * 1024,
            userData: 54.0 * 1024 * 1024 * 1024,
            cacheAndLogs: 12.5 * 1024 * 1024 * 1024,
            systemOther: 41.2 * 1024 * 1024 * 1024,
            free: 41.2 * 1024 * 1024 * 1024
        })
        property var largestDirs: [
            { path: "/nix/store", tag: "nix", bytes: 68.0 * 1024 * 1024 * 1024 },
            { path: "/home/alice/Projects/very-deeply-nested-directory-path-for-elide-testing/artifacts", tag: "user", bytes: 18.4 * 1024 * 1024 * 1024 },
            { path: "/var/lib/droidloom/data", tag: "droidloom", bytes: 14.2 * 1024 * 1024 * 1024 }
        ]
        property string storageScannedAt: "10:30:00"
        property bool storageScanning: false

        property var cleanupItems: [
            { id: "trash", group: "safe", available: true, defaultSelected: true, needsPolkit: false, estimatedBytes: 420 * 1024 * 1024, itemCount: 12, pathSummary: "~/.local/share/Trash", previewCmd: "rm -rf ~/.local/share/Trash/*", previewFiles: [] },
            { id: "userCache", group: "safe", available: true, defaultSelected: true, needsPolkit: false, estimatedBytes: 880 * 1024 * 1024, itemCount: 340, pathSummary: "~/.cache/{mesa_shader_cache,fontconfig,nix}", previewCmd: "pale-flint-sysmon-cleanup --items userCache --execute", previewFiles: [] },
            { id: "coredump", group: "safe", available: true, defaultSelected: true, needsPolkit: false, estimatedBytes: 95 * 1024 * 1024, itemCount: 4, pathSummary: "/var/lib/systemd/coredump + /tmp (>3d)", previewCmd: "pale-flint-sysmon-cleanup --items coredump --execute", previewFiles: [] },
            { id: "nixGc", group: "system", available: true, defaultSelected: true, needsPolkit: true, estimatedBytes: 2.8 * 1024 * 1024 * 1024, itemCount: 14, pathSummary: "/nix/var/nix/profiles/system + /nix/store", previewCmd: "nix-collect-garbage --delete-older-than 7d", previewFiles: [] },
            { id: "journal", group: "system", available: true, defaultSelected: true, needsPolkit: true, estimatedBytes: 410 * 1024 * 1024, itemCount: 9, pathSummary: "/var/log/journal (vacuum to 100 MiB)", previewCmd: "journalctl --vacuum-size=100M", previewFiles: [] },
            { id: "nixOptimise", group: "system", available: true, defaultSelected: false, needsPolkit: true, estimatedBytes: 0, itemCount: 0, pathSummary: "/nix/store (hardlink deduplication)", previewCmd: "nix-store --optimise", previewFiles: [] },
            { id: "droidCache", group: "review", available: true, defaultSelected: false, needsPolkit: true, estimatedBytes: 310 * 1024 * 1024, itemCount: 18, pathSummary: "/var/lib/droidloom/data/data/*/cache", previewCmd: "pale-flint-sysmon-cleanup --items droidCache --execute", previewFiles: [] },
            { id: "downloads", group: "review", available: true, defaultSelected: false, needsPolkit: false, estimatedBytes: 640 * 1024 * 1024, itemCount: 2, pathSummary: "~/Downloads (>30 days)", previewCmd: "pale-flint-sysmon-cleanup --items downloads --execute", previewFiles: [
                { name: "nixos-minimal-25.05-aarch64-linux-very-long-filename.iso", bytes: 520 * 1024 * 1024 },
                { name: "archive-2026-01.tar.zst", bytes: 120 * 1024 * 1024 }
            ] }
        ]
        property int nixGeneration: 78
        property string nixPolicy: "7d"
        property bool cleanupScanning: false
        property bool cleanupRunning: false
        property string cleanupPhase: "idle"
        property var cleanupLogLines: [
            "▶ Start cleanup (trash, userCache, nixGc)",
            "✓ trash (420.0 MiB)",
            "✓ userCache (880.0 MiB)",
            "■ Done — freed 4.1 GiB"
        ]
        property real cleanupLastFreedBytes: 4.1 * 1024 * 1024 * 1024
        property int cleanupFailedCount: 0
        property real reclaimableBytes: 4.6 * 1024 * 1024 * 1024

        function togglePaused() { paused = !paused; }
        function cycleInterval() { intervalMs = intervalMs === 1000 ? 2000 : (intervalMs === 2000 ? 5000 : 1000); }
        function setNixPolicy(p) { nixPolicy = String(p); }
        function setCleanupPhase(p) { cleanupPhase = String(p); }
        function resetCleanupPhase() { cleanupPhase = "idle"; }
        function scanStorage() {}
        function scanCleanup() {}
        function sendSignal(pid, sig) { lastSignalStatus = sig + " -> " + pid; }
        function runCleanup(ids, files) { cleanupPhase = "done"; }
    }

    SysmonAppView {
        id: sysmonView
        width: 1080
        height: 740
        service: mockService
    }

    TestCase {
        name: "SysmonLayoutBounds"
        when: windowShown

        function _typeTag(item) {
            if (!item) return "";
            return String(item.toString()).split("_")[0];
        }

        function _findByObjectName(node, targetName) {
            if (!node) return null;
            if (node.objectName === targetName) return node;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                const hit = _findByObjectName(kids[i], targetName);
                if (hit) return hit;
            }
            return null;
        }

        function _isEffectivelyVisible(item, stopAt) {
            let cur = item;
            while (cur && cur !== stopAt) {
                if (!cur.visible) return false;
                cur = cur.parent;
            }
            return true;
        }

        function _checkHorizontalWithin(violations, label, item, container, tol) {
            const p = item.mapToItem(container, 0, 0);
            if (p.x < -tol || p.x + item.width > container.width + tol) {
                violations.push(
                    label + " horizontal overflow: [" + Math.round(p.x) + ".." + Math.round(p.x + item.width)
                    + "] vs container width " + Math.round(container.width)
                );
            }
        }

        function _checkWithinBoth(violations, label, item, container, tol) {
            const p = item.mapToItem(container, 0, 0);
            if (p.x < -tol || p.x + item.width > container.width + tol
                    || p.y < -tol || p.y + item.height > container.height + tol) {
                violations.push(
                    label + " overflow: (" + Math.round(p.x) + "," + Math.round(p.y)
                    + " " + Math.round(item.width) + "x" + Math.round(item.height)
                    + ") vs container (" + Math.round(container.width) + "x" + Math.round(container.height) + ")"
                );
            }
        }

        function _auditNode(violations, ctxLabel, node, viewRoot, cardContainer, tol) {
            if (!node || !node.visible) return;
            const tag = _typeTag(node);
            if (tag === "QQuickRepeater" || tag === "QQuickShape" || node.objectName === "chamferSurfaceShape") {
                return;
            }

            // Check no NaN / undefined text rendered anywhere
            if (tag === "QQuickText" && node.text !== undefined) {
                const t = String(node.text);
                if (t.indexOf("NaN") >= 0 || t.indexOf("undefined") >= 0) {
                    violations.push(ctxLabel + " bad text: \"" + t + "\"");
                }
            }

            const isChecked = (
                tag === "InlayBadge"
                || tag === "ChamferSurface"
                || tag === "QQuickText"
                || tag === "SegmentedChoiceRow"
                || node.objectName === "inlayBadgeText"
            );

            if (isChecked && node.width > 0 && node.height > 0 && node !== viewRoot) {
                _checkHorizontalWithin(violations, ctxLabel + " > " + (node.objectName || tag), node, viewRoot, tol);
                if (cardContainer && node !== cardContainer) {
                    _checkWithinBoth(violations, ctxLabel + " > " + (node.objectName || tag) + " (in card)", node, cardContainer, tol);
                }
            }

            const nextCard = (tag === "ChamferSurface" && node.width > 0 && node.height > 0) ? node : cardContainer;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                _auditNode(violations, ctxLabel, kids[i], viewRoot, nextCard, tol);
            }
        }

        function test_allWidthsAllTabsZeroOverflowAndSearchStrictlyProcessesOnly() {
            const widths = [340, 520, 600, 860, 1080];
            const tabs = ["overview", "resources", "processes", "storage", "cleanup"];
            const profiles = [
                { label: "desktop", isTab: false, fontScale: 1.0 },
                { label: "tablet", isTab: true, fontScale: 1.0 },
                { label: "tablet-1.2x", isTab: true, fontScale: 1.2 }
            ];
            const cleanupPhases = ["idle", "confirm", "done"];
            const violations = [];
            const measured = {};

            const origHardware = Profile.hardwareInputAttached;
            try {
                for (let pm = 0; pm < profiles.length; pm++) {
                    const prof = profiles[pm];
                    const isTab = prof.isTab;
                    Config.loadConfigObject({
                        profile: isTab ? "tablet" : "desktop",
                        theme: { fontScale: prof.fontScale }
                    });
                    Profile.hardwareInputAttached = !isTab;
                    wait(10);
                    compare(Profile.isTablet, isTab, "Profile.isTablet should match " + isTab);

                    for (let wi = 0; wi < widths.length; wi++) {
                        const w = widths[wi];
                        sysmonView.width = w;
                        sysmonView.height = 740;
                        compare(sysmonView.paneMode, SysmonAppModel.resolvePaneMode(w),
                            "paneMode mismatch at width=" + w);

                        for (let ti = 0; ti < tabs.length; ti++) {
                            const tab = tabs[ti];
                            const phases = (tab === "cleanup") ? cleanupPhases : ["idle"];
                            for (let pi = 0; pi < phases.length; pi++) {
                                mockService.cleanupPhase = phases[pi];
                                sysmonView.activeTab = tab;
                                sysmonView.drilldownShowingDetail = true;
                                wait(20);

                                const ctxLabel = prof.label + "@" + w + "px/" + tab + "/" + phases[pi];

                                // Owner binding rule: search input visible ONLY in Processes tab!
                                const searchInput = _findByObjectName(sysmonView, "sysmonProcessSearchInput");
                                verify(searchInput !== null, ctxLabel + ": sysmonProcessSearchInput must exist");
                                const searchVis = _isEffectivelyVisible(searchInput, sysmonView);
                                if (tab === "processes") {
                                    verify(searchVis, ctxLabel + ": search input must be visible on Processes tab");
                                } else {
                                    verify(!searchVis, ctxLabel + ": search input MUST NOT be visible on " + tab + " tab");
                                }

                                // Top bar must NEVER contain any TextInput
                                const topBar = _findByObjectName(sysmonView, "sysmonTopBar");
                                verify(topBar !== null, ctxLabel + ": sysmonTopBar must exist");
                                verify(_findByObjectName(topBar, "sysmonProcessSearchInput") === null,
                                    ctxLabel + ": topBar must NEVER contain search input");

                                if (w === 1080 && tab === "overview" && pi === 0) {
                                    const navOverview = _findByObjectName(sysmonView, "sysmonNav_overview");
                                    const kpiText = _findByObjectName(sysmonView, "sysmonKpiValueText");
                                    verify(navOverview !== null, ctxLabel + ": sysmonNav_overview must exist");
                                    verify(kpiText !== null, ctxLabel + ": sysmonKpiValueText must exist");
                                    measured[prof.label] = {
                                        topBarH: topBar.height,
                                        navRowH: navOverview.height,
                                        kpiPx: kpiText.font.pixelSize
                                    };
                                }

                                // Back button width must be bounded without binding loops in drilldown mode
                                const backBtn = _findByObjectName(topBar, "sysmonBackBtn");
                                verify(backBtn !== null, ctxLabel + ": sysmonBackBtn must exist");
                                if (sysmonView.paneMode === "drilldown") {
                                    verify(backBtn.visible, ctxLabel + ": sysmonBackBtn must be visible in drilldown detail");
                                    verify(backBtn.width >= (isTab ? 88 : 64) && backBtn.width <= 132,
                                        ctxLabel + ": sysmonBackBtn.width out of bounds: " + backBtn.width);
                                } else {
                                    compare(backBtn.width, 0, ctxLabel + ": sysmonBackBtn.width must be 0 outside drilldown");
                                }

                                _auditNode(violations, ctxLabel, sysmonView, sysmonView, null, 2.0);
                            }
                        }
                    }
                }
            } finally {
                Profile.hardwareInputAttached = origHardware;
                Config.resetToDefaults();
            }

            verify(measured["tablet"].topBarH > measured["desktop"].topBarH,
                "tablet topBar height must be strictly larger than desktop");
            verify(measured["tablet"].navRowH > measured["desktop"].navRowH,
                "tablet nav row height must be strictly larger than desktop");
            verify(measured["tablet"].kpiPx > measured["desktop"].kpiPx,
                "tablet KPI font.pixelSize must be strictly larger than desktop");
            verify(measured["tablet-1.2x"].kpiPx > measured["tablet"].kpiPx,
                "tablet 1.2x KPI font.pixelSize must scale above 1.0x");

            if (violations.length > 0) {
                fail("Layout bounds violations (" + violations.length + "):\n" + violations.slice(0, 15).join("\n"));
            }
        }
    }
}
