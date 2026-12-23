import QtQuick
import QtTest
import "../../shell/core/SysmonAppModel.js" as SysmonAppModel
import "../../shell/core/Strings.js" as Strings

TestCase {
    id: testCase
    name: "SysmonAppModelTests"

    function test_tabsAndPolicies() {
        compare(SysmonAppModel.DEFAULT_TAB, "overview");
        compare(SysmonAppModel.TABS.length, 5);
        verify(SysmonAppModel.isValidTab("overview"));
        verify(SysmonAppModel.isValidTab("resources"));
        verify(SysmonAppModel.isValidTab("processes"));
        verify(SysmonAppModel.isValidTab("storage"));
        verify(SysmonAppModel.isValidTab("cleanup"));
        verify(!SysmonAppModel.isValidTab(""));
        verify(!SysmonAppModel.isValidTab("unknown"));
        verify(!SysmonAppModel.isValidTab(null));

        compare(SysmonAppModel.DEFAULT_NIX_POLICY, "7d");
        verify(SysmonAppModel.isValidNixPolicy("7d"));
        verify(SysmonAppModel.isValidNixPolicy("14d"));
        verify(SysmonAppModel.isValidNixPolicy("keep3"));
        verify(!SysmonAppModel.isValidNixPolicy("30d"));
        verify(!SysmonAppModel.isValidNixPolicy(""));
    }

    function test_resolvePaneMode() {
        compare(SysmonAppModel.resolvePaneMode(340), "drilldown");
        compare(SysmonAppModel.resolvePaneMode(519), "drilldown");
        compare(SysmonAppModel.resolvePaneMode(520), "rail");
        compare(SysmonAppModel.resolvePaneMode(719), "rail");
        compare(SysmonAppModel.resolvePaneMode(720), "sidebar");
        compare(SysmonAppModel.resolvePaneMode(1080), "sidebar");
        compare(SysmonAppModel.resolvePaneMode(NaN), "drilldown");
    }

    function test_uiMetrics() {
        const d = SysmonAppModel.uiMetrics(false);
        const t = SysmonAppModel.uiMetrics(true);

        compare(d.captionPx, 10);
        compare(d.bodyPx, 12);
        compare(d.titlePx, 13);
        compare(d.sectionPx, 11);
        compare(d.headingPx, 18);
        compare(d.kpiPx, 20);
        compare(d.iconPx, 15);
        compare(d.monoSmallPx, 10);
        compare(d.topbarH, 38);
        compare(d.sidebarW, 226);
        compare(d.railW, 56);
        compare(d.navRowH, 38);
        compare(d.controlH, 34);
        compare(d.rowH, 40);
        compare(d.chartH, 132);
        compare(d.meterH, 6);
        compare(d.stackedBarH, 14);
        compare(d.checkboxSize, 18);
        compare(d.cardPad, 10);
        compare(d.sectionGap, 10);
        compare(d.detailMargin, 14);
        compare(d.badgePadH, 8);
        compare(d.badgePadV, 4);

        compare(t.captionPx, 12);
        compare(t.bodyPx, 14);
        compare(t.titlePx, 15);
        compare(t.sectionPx, 13);
        compare(t.headingPx, 22);
        compare(t.kpiPx, 28);
        compare(t.iconPx, 19);
        compare(t.monoSmallPx, 12);
        compare(t.topbarH, 56);
        compare(t.sidebarW, 268);
        compare(t.railW, 68);
        compare(t.navRowH, 56);
        compare(t.controlH, 48);
        compare(t.rowH, 56);
        compare(t.chartH, 172);
        compare(t.meterH, 10);
        compare(t.stackedBarH, 22);
        compare(t.checkboxSize, 24);
        compare(t.cardPad, 16);
        compare(t.sectionGap, 14);
        compare(t.detailMargin, 18);
        compare(t.badgePadH, 14);
        compare(t.badgePadV, 10);

        const keys = Object.keys(d);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            verify(t[k] > d[k], "tablet uiMetrics." + k + " must be strictly greater than desktop");
        }
        verify(t.controlH >= 48, "tablet controlH must meet 48px touch target");
        verify(t.navRowH >= 48, "tablet navRowH must meet 48px touch target");
        verify(t.rowH >= 48, "tablet rowH must meet 48px touch target");
    }

    function test_computeCpuDelta() {
        // First sample -> 0
        compare(SysmonAppModel.computeCpuDelta(null, { busy: 100, total: 1000 }), 0);
        // Normal 50% delta
        compare(SysmonAppModel.computeCpuDelta({ busy: 100, total: 1000 }, { busy: 150, total: 1100 }), 50);
        // Counter reset / negative delta -> 0
        compare(SysmonAppModel.computeCpuDelta({ busy: 500, total: 2000 }, { busy: 100, total: 1000 }), 0);
        compare(SysmonAppModel.computeCpuDelta({ busy: 500, total: 2000 }, { busy: 490, total: 2100 }), 0);
        // Clamps to 100%
        compare(SysmonAppModel.computeCpuDelta({ busy: 100, total: 1000 }, { busy: 250, total: 1100 }), 100);
    }

    function test_computeCoreDeltas() {
        // QVariantList-like object (not JS Array)
        const prev = {
            length: 2,
            0: { id: 0, label: "CPU 0", busy: 100, total: 1000, freqKHz: 1800000, governor: "schedutil" },
            1: { id: 1, label: "CPU 1", busy: 200, total: 1000, freqKHz: 1800000, governor: "schedutil" }
        };
        const cur = {
            length: 3,
            0: { id: 0, label: "CPU 0", busy: 125, total: 1100, freqKHz: 2400000, governor: "performance" },
            1: { id: 1, label: "CPU 1", busy: 275, total: 1100, freqKHz: 2000000, governor: "schedutil" },
            2: { id: 2, label: "CPU 2", busy: 50, total: 500, freqKHz: 1500000, governor: "powersave" }
        };
        verify(!Array.isArray(prev));
        verify(!Array.isArray(cur));
        const res = SysmonAppModel.computeCoreDeltas(prev, cur);
        compare(res.length, 3);
        compare(res[0].percent, 25);
        compare(res[0].freqKHz, 2400000);
        compare(res[0].governor, "performance");
        compare(res[1].percent, 75);
        compare(res[2].percent, 0);
    }

    function test_computeRateBytesPerSec() {
        // 2048 bytes over 2000 ms -> 1024 B/s
        compare(SysmonAppModel.computeRateBytesPerSec(1000, 3048, 2000), 1024);
        // Counter reset -> 0
        compare(SysmonAppModel.computeRateBytesPerSec(5000, 1000, 2000), 0);
        // Non-positive elapsed -> 0
        compare(SysmonAppModel.computeRateBytesPerSec(1000, 2000, 0), 0);
        compare(SysmonAppModel.computeRateBytesPerSec(1000, 2000, -100), 0);
    }

    function test_appendHistory() {
        let hist = [];
        for (let i = 1; i <= 65; i++) {
            hist = SysmonAppModel.appendHistory(hist, i);
        }
        compare(hist.length, 60);
        compare(hist[0], 6);
        compare(hist[59], 65);

        const variant = { length: 2, 0: 10, 1: 20 };
        verify(!Array.isArray(variant));
        const next = SysmonAppModel.appendHistory(variant, 30, 2);
        compare(next, [20, 30]);
        compare(SysmonAppModel.appendHistory([1], NaN, 4), [1, 0]);
    }

    function test_filterAndSortProcesses() {
        const procs = {
            length: 4,
            0: { pid: 400, name: "firefox", cmdline: "/usr/bin/firefox", unit: "app-firefox.scope", kind: "app", cpuPercent: 12, rssBytes: 900000000, canSignal: true },
            1: { pid: 200, name: "surfaceflinger", cmdline: "/system/bin/surfaceflinger", unit: "droidloom.service", kind: "droidloom", cpuPercent: 12, rssBytes: 300000000, canSignal: false },
            2: { pid: 100, name: "systemd", cmdline: "/sbin/init", unit: "init.scope", kind: "system", cpuPercent: 2, rssBytes: 50000000, canSignal: false },
            3: { pid: 350, name: "Alacritty", cmdline: "alacritty --title dev", unit: "app-alacritty.scope", kind: "app", cpuPercent: 30, rssBytes: 120000000, canSignal: true }
        };

        // Sort by CPU descending with deterministic PID ascending tie-breaker
        const byCpu = SysmonAppModel.filterAndSortProcesses(procs, { sortBy: "cpu" });
        compare(byCpu.map(p => p.pid), [350, 200, 400, 100]);

        // Sort by Memory descending
        const byMem = SysmonAppModel.filterAndSortProcesses(procs, { sortBy: "mem" });
        compare(byMem.map(p => p.pid), [400, 200, 350, 100]);

        // Sort by Name ascending (case-insensitive)
        const byName = SysmonAppModel.filterAndSortProcesses(procs, { sortBy: "name" });
        compare(byName.map(p => p.pid), [350, 400, 200, 100]);

        // Filter by kind
        const appsOnly = SysmonAppModel.filterAndSortProcesses(procs, { kind: "app", sortBy: "cpu" });
        compare(appsOnly.map(p => p.pid), [350, 400]);

        const droidOnly = SysmonAppModel.filterAndSortProcesses(procs, { kind: "droidloom" });
        compare(droidOnly.map(p => p.pid), [200]);

        // Search by PID, cmdline, and unit
        compare(SysmonAppModel.filterAndSortProcesses(procs, { query: "400" }).map(p => p.pid), [400]);
        compare(SysmonAppModel.filterAndSortProcesses(procs, { query: "--title dev" }).map(p => p.pid), [350]);
        compare(SysmonAppModel.filterAndSortProcesses(procs, { query: "droidloom.service" }).map(p => p.pid), [200]);
    }

    function test_canSafelySignalProcess() {
        verify(!SysmonAppModel.canSafelySignalProcess(null, 500, 600));
        verify(!SysmonAppModel.canSafelySignalProcess({ pid: 1, canSignal: true }, 500, 600));
        verify(!SysmonAppModel.canSafelySignalProcess({ pid: 500, canSignal: true }, 500, 600));
        verify(!SysmonAppModel.canSafelySignalProcess({ pid: 600, canSignal: true }, 500, 600));
        verify(!SysmonAppModel.canSafelySignalProcess({ pid: 700, canSignal: false }, 500, 600));
        verify(SysmonAppModel.canSafelySignalProcess({ pid: 700, canSignal: true }, 500, 600));
    }

    function test_cleanupSelectionPresetsAndDryRun() {
        const items = [
            { id: "trash", group: "safe", available: true, defaultSelected: true, needsPolkit: false, estimatedBytes: 1000, previewCmd: "rm trash" },
            { id: "userCache", group: "safe", available: true, defaultSelected: true, needsPolkit: false, estimatedBytes: 2000, previewCmd: "rm cache" },
            { id: "nixGc", group: "system", available: true, defaultSelected: true, needsPolkit: true, estimatedBytes: 5000, previewCmd: "nix-collect-garbage --delete-older-than 7d" },
            { id: "droidCache", group: "review", available: false, defaultSelected: false, needsPolkit: true, estimatedBytes: 9000, previewCmd: "rm droid" },
            { id: "downloads", group: "review", available: true, defaultSelected: false, needsPolkit: false, estimatedBytes: 4000, previewCmd: "rm downloads" }
        ];

        const defMap = SysmonAppModel.defaultSelectionMap(items);
        compare(defMap.trash, true);
        compare(defMap.userCache, true);
        compare(defMap.nixGc, true);
        compare(defMap.droidCache, false);
        compare(defMap.downloads, false);

        const defSummary = SysmonAppModel.summarizeCleanupSelection(items, defMap);
        compare(defSummary.selectedCount, 3);
        compare(defSummary.totalBytes, 8000);
        compare(defSummary.needsPolkit, true);

        const safeMap = SysmonAppModel.applyCleanupPreset(items, "safe");
        const safeSummary = SysmonAppModel.summarizeCleanupSelection(items, safeMap);
        compare(safeSummary.selectedCount, 2);
        compare(safeSummary.totalBytes, 3000);
        compare(safeSummary.needsPolkit, false);

        const noneMap = SysmonAppModel.applyCleanupPreset(items, "none");
        compare(SysmonAppModel.summarizeCleanupSelection(items, noneMap).selectedCount, 0);

        const lines = SysmonAppModel.formatDryRunLines(items, defMap, 42);
        compare(lines.length, 4);
        compare(lines[0], "[user] rm trash");
        compare(lines[2], "[pkexec] nix-collect-garbage --delete-older-than 7d");
        verify(lines[3].indexOf("#42") >= 0);
    }

    function test_formattersAndStrings() {
        compare(SysmonAppModel.formatBytes(0), "0 B");
        compare(SysmonAppModel.formatBytes(512), "512 B");
        compare(SysmonAppModel.formatBytes(1536), "1.5 KiB");
        compare(SysmonAppModel.formatBytes(5 * 1024 * 1024 * 1024), "5.0 GiB");

        compare(SysmonAppModel.formatCompactBytes(0), "0B");
        compare(SysmonAppModel.formatCompactBytes(4.6 * 1024 * 1024 * 1024), "4.6G");

        compare(SysmonAppModel.formatRate(0), "0 B/s");
        compare(SysmonAppModel.formatRate(2048), "2.0 KiB/s");

        compare(SysmonAppModel.formatUptime(45 * 60), "45m");
        compare(SysmonAppModel.formatUptime(3 * 3600 + 12 * 60), "3h 12m");
        compare(SysmonAppModel.formatUptime(2 * 86400 + 4 * 3600), "2d 4h");

        compare(SysmonAppModel.formatDurationMin(null), "—");
        compare(SysmonAppModel.formatDurationMin(-5), "—");
        compare(SysmonAppModel.formatDurationMin(45), "45m");
        compare(SysmonAppModel.formatDurationMin(135), "2h 15m");

        // Bilingual Strings.js checks
        compare(Strings.t("sysmon.tab.overview", "en"), "Overview");
        compare(Strings.t("sysmon.tab.overview", "ja"), "概要");
        compare(Strings.t("sysmon.backShort", "ja"), "‹ モニタ");
        compare(Strings.t("sysmon.cleanup.reclaimable", "en", { size: "4.6 GiB" }), "Selected reclaimable: 4.6 GiB");
    }
}
