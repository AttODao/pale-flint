import QtQuick
import QtTest
import "../../shell/core/SysmonModel.js" as SysmonModel

TestCase {
    id: testCase
    name: "SysmonModelTests"

    function test_parseProcStatDelta() {
        const s1 = "cpu  100 0 50 850 0 0 0 0 0 0\ncpu0 50 0 25 425 0 0 0 0 0 0\n";
        const r1 = SysmonModel.parseProcStat(s1, null);
        compare(r1.percent, 0);
        verify(r1.sample !== null);
        compare(r1.sample.busy, 150);
        compare(r1.sample.total, 1000);

        // Next tick: busy +50 (200), idle +50 (900) => total +100 => 50% CPU.
        const s2 = "cpu  130 0 70 900 0 0 0 0 0 0\n";
        const r2 = SysmonModel.parseProcStat(s2, r1.sample);
        compare(r2.percent, 50);
        compare(r2.sample.busy, 200);
        compare(r2.sample.total, 1100);

        // Invalid / empty input preserves previous sample safely.
        const r3 = SysmonModel.parseProcStat("", r2.sample);
        compare(r3.percent, 0);
        compare(r3.sample.total, 1100);
    }

    function test_parseProcMeminfoWithMemAvailable() {
        const mem = [
            "MemTotal:       16777216 kB",
            "MemFree:         2097152 kB",
            "MemAvailable:    8388608 kB",
            "Buffers:          524288 kB",
            "Cached:          4194304 kB"
        ].join("\n");

        const res = SysmonModel.parseProcMeminfo(mem);
        compare(res.percent, 50);
        compare(res.usedGiB, 8.0);
        compare(res.totalGiB, 16.0);
    }

    function test_parseProcMeminfoFallbackWithoutMemAvailable() {
        const mem = [
            "MemTotal:       10485760 kB",
            "MemFree:         1048576 kB",
            "Buffers:          524288 kB",
            "Cached:          1572864 kB"
        ].join("\n");

        // Total 10 GiB, Free+Buffers+Cached = 3 GiB => Used 7 GiB => 70%.
        const res = SysmonModel.parseProcMeminfo(mem);
        compare(res.percent, 70);
        compare(res.usedGiB, 7.0);
        compare(res.totalGiB, 10.0);
    }

    function test_parseThermalMillicelsius() {
        compare(SysmonModel.parseThermalMillicelsius("54000\n"), 54);
        compare(SysmonModel.parseThermalMillicelsius("54600"), 55);
        compare(SysmonModel.parseThermalMillicelsius("0"), -1);
        compare(SysmonModel.parseThermalMillicelsius("-5000"), -1);
        compare(SysmonModel.parseThermalMillicelsius("9999999"), -1);
        compare(SysmonModel.parseThermalMillicelsius("not-a-number"), -1);
        compare(SysmonModel.parseThermalMillicelsius(""), -1);
    }

    function test_formatCompactPill() {
        const full = SysmonModel.formatCompactPill(
            { cpuPercent: 24.4, memPercent: 57.6, tempCelsius: 54 },
            { showCpu: true, showMemory: true, showTemp: true }
        );
        compare(full, "CPU 24% · RAM 58% · 54°C");

        const noTemp = SysmonModel.formatCompactPill(
            { cpuPercent: 12, memPercent: 40, tempCelsius: -1 },
            { showCpu: true, showMemory: true, showTemp: true }
        );
        compare(noTemp, "CPU 12% · RAM 40%");

        const cpuOnly = SysmonModel.formatCompactPill(
            { cpuPercent: 88, memPercent: 60, tempCelsius: 72 },
            { showCpu: true, showMemory: false, showTemp: false }
        );
        compare(cpuOnly, "CPU 88%");
    }

    function test_isSysmonEnabledInBar() {
        verify(!SysmonModel.isSysmonEnabledInBar({
            modules: { left: ["launcher"], center: ["clock"], right: ["power"] }
        }));
        verify(SysmonModel.isSysmonEnabledInBar({
            modules: { left: ["launcher"], center: ["clock"], right: ["sysmon", "power"] }
        }));
    }

    function test_appendHistorySample() {
        let hist = [];
        hist = SysmonModel.appendHistorySample(hist, 10, 3);
        hist = SysmonModel.appendHistorySample(hist, 25, 3);
        hist = SysmonModel.appendHistorySample(hist, 40, 3);
        compare(hist, [10, 25, 40]);

        const next = SysmonModel.appendHistorySample(hist, 55, 3);
        compare(next, [25, 40, 55]);
        compare(hist, [10, 25, 40]);

        const variant = { length: 2, 0: 5, 1: 15 };
        verify(!Array.isArray(variant));
        compare(SysmonModel.appendHistorySample(variant, NaN, 4), [5, 15, 0]);
    }
}
