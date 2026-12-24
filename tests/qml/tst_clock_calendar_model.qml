// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core/ClockCalendarModel.js" as ClockCal
import "../../shell/core/Strings.js" as Strings

TestCase {
    name: "ClockCalendarModelTests"

    function test_layoutBreakpointsAndMetrics() {
        compare(ClockCal.resolveLayoutMode(1184), "desktop");
        compare(ClockCal.resolveLayoutMode(960), "desktop");
        compare(ClockCal.resolveLayoutMode(959), "split");
        compare(ClockCal.resolveLayoutMode(600), "split");
        compare(ClockCal.resolveLayoutMode(520), "split");
        compare(ClockCal.resolveLayoutMode(519), "slideover");
        compare(ClockCal.resolveLayoutMode(340), "slideover");

        const dm = ClockCal.metricsForMode("desktop");
        compare(dm.railWidth, 212);
        compare(dm.toolbarHeight, 44);
        compare(dm.mainWidth, 652);
        compare(dm.rightPaneWidth, 320);
        compare(dm.heroHeight, 144);
        compare(dm.worldHeroAnalogPx, 112);
        compare(dm.worldCardAnalogPx, 46);
        compare(dm.alarmHeroAnalogPx, 188);

        const sm = ClockCal.metricsForMode("split");
        compare(sm.railWidth, 52);
        const slm = ClockCal.metricsForMode("slideover");
        compare(slm.railWidth, 0);
        verify(slm.bottomBarHeight >= 44);
    }

    function test_mineralColorMapper() {
        compare(ClockCal.mineralColor("sparkAmber"), "#E0A35C");
        compare(ClockCal.mineralColor("steelBlue"), "#8FB1D4");
        compare(ClockCal.mineralColor("safeChalk"), "#9EC4A6");
        compare(ClockCal.mineralColor("dangerOxide"), "#E68373");
        compare(ClockCal.mineralColor("chalkSurface"), "#E6E5E0");
        compare(ClockCal.mineralColor("flintTextMuted"), "#9AA2AE");
        compare(ClockCal.mineralColor("unknown-token", "safeChalk"), "#9EC4A6");
        compare(ClockCal.mineralColor("unknown-token"), "#8FB1D4");
    }

    function test_dayGridAndIsoWeek() {
        compare(ClockCal.isoWeekNumber(2026, 12, 24), 52);

        const weekCols = ClockCal.buildDayGrid("2026-12-24", 7, 0, "2026-12-24");
        compare(weekCols.length, 7);
        compare(weekCols[0].dateKey, "2026-12-20");
        verify(weekCols[0].isSunday);
        compare(weekCols[4].dateKey, "2026-12-24");
        verify(weekCols[4].isToday);
        compare(weekCols[6].dateKey, "2026-12-26");
        verify(weekCols[6].isSaturday);

        const threeCols = ClockCal.buildDayGrid("2026-12-24", 3, 0, "2026-12-24");
        compare(threeCols.length, 3);
        compare(threeCols[0].dateKey, "2026-12-24");
        compare(threeCols[2].dateKey, "2026-12-26");
    }

    function test_packDayEventsOverlapAndConflicts() {
        const packed = ClockCal.packDayEvents([
            { uid: "a", startTime: "09:30", endTime: "10:00", transp: "OPAQUE" },
            { uid: "b", startTime: "14:00", endTime: "15:30", transp: "OPAQUE" },
            { uid: "c", startTime: "14:30", endTime: "15:15", transp: "OPAQUE" },
            { uid: "d", startTime: "16:00", endTime: "17:00", transp: "TRANSPARENT" },
            { uid: "e", startTime: "16:15", endTime: "16:45", transp: "OPAQUE" }
        ]);
        compare(packed.length, 5);

        // Find by uid
        let byId = {};
        for (let i = 0; i < packed.length; i++) {
            byId[packed[i].uid] = packed[i];
        }
        // Solo event
        compare(byId.a.column, 0);
        compare(byId.a.columnCount, 1);
        verify(!byId.a.hasConflict);

        // Overlapping busy events -> 2 columns, conflict flagged on both
        compare(byId.b.columnCount, 2);
        compare(byId.c.columnCount, 2);
        verify(byId.b.column !== byId.c.column);
        verify(byId.b.hasConflict);
        verify(byId.c.hasConflict);

        // Overlapping transparent + opaque -> packed side-by-side, zero conflict
        compare(byId.d.columnCount, 2);
        compare(byId.e.columnCount, 2);
        verify(!byId.d.hasConflict);
        verify(!byId.e.hasConflict);
    }

    function test_worldClockScrubberMath() {
        const cities = [
            { id: "tyo", tzid: "Asia/Tokyo", offsetMin: 540, labelJa: "東京", labelEn: "Tokyo" },
            { id: "lon", tzid: "Europe/London", offsetMin: 0, labelJa: "ロンドン", labelEn: "London" },
            { id: "sfo", tzid: "America/Los_Angeles", offsetMin: -480, labelJa: "サンフランシスコ", labelEn: "San Francisco" }
        ];
        // 2026-12-24 14:35 JST == 2026-12-24 05:35 UTC
        const baseMs = Date.UTC(2026, 11, 24, 5, 35, 0);
        const live = ClockCal.computeCityTimes(cities, baseMs, "Asia/Tokyo", 0);
        compare(live[0].timeText, "14:35");
        compare(live[0].deltaHours, 0);
        compare(live[1].timeText, "05:35");
        compare(live[1].deltaHours, -9);
        compare(live[2].timeText, "21:35");
        compare(live[2].dayDiff, -1);
        compare(live[2].tone, "night");

        // Scrub +390m (6h30m) => ~21:05 JST, 12:05 London (work hours), 04:05 SF (same day)
        const scrubbed = ClockCal.computeCityTimes(cities, baseMs, "Asia/Tokyo", 390);
        verify(scrubbed[0].scrubbed);
        compare(scrubbed[0].timeText, "21:05");
        compare(scrubbed[1].timeText, "12:05");
        verify(scrubbed[1].isWorkHours);
        compare(scrubbed[1].tone, "day");
        compare(scrubbed[2].timeText, "04:05");
        compare(scrubbed[2].dayDiff, 0);

        // Daemon-supplied DST summer offsets + localOffsetMin override
        const dstCities = [
            { id: "lon", tzid: "Europe/London", offsetMin: 60, tzAbbr: "BST", isDst: true, labelJa: "ロンドン", labelEn: "London" },
            { id: "nyc", tzid: "America/New_York", offsetMin: -240, tzAbbr: "EDT", isDst: true, labelJa: "ニューヨーク", labelEn: "New York" },
            { id: "sfo", tzid: "America/Los_Angeles", offsetMin: -420, tzAbbr: "PDT", isDst: true, labelJa: "サンフランシスコ", labelEn: "San Francisco" }
        ];
        const summerMs = Date.UTC(2026, 6, 15, 12, 0, 0); // 2026-07-15 12:00 UTC
        const dstLive = ClockCal.computeCityTimes(dstCities, summerMs, "Asia/Tokyo", 0, 540);
        compare(dstLive[0].timeText, "13:00");
        compare(dstLive[0].tzAbbr, "BST");
        verify(dstLive[0].isDst);
        compare(dstLive[0].deltaHours, -8);
        compare(dstLive[1].timeText, "08:00");
        compare(dstLive[1].tzAbbr, "EDT");
        compare(dstLive[2].timeText, "05:00");
        compare(dstLive[2].tzAbbr, "PDT");
    }

    function test_formattersAndLapExtrema() {
        compare(ClockCal.formatMMSS(0), "00:00");
        compare(ClockCal.formatMMSS(102000), "01:42");
        compare(ClockCal.formatMMSS(3661000), "01:01:01");
        compare(ClockCal.formatCentis(252680), "04:12.68");
        compare(ClockCal.formatCentis(3661050), "01:01:01.05");

        const two = ClockCal.annotateLaps([
            { lapMs: 50000, totalMs: 50000 },
            { lapMs: 45000, totalMs: 95000 }
        ]);
        verify(!two[0].isFastest && !two[0].isSlowest);
        verify(!two[1].isFastest && !two[1].isSlowest);
        compare(two[1].deltaMs, -5000);

        const five = ClockCal.annotateLaps([
            { lapMs: 54310, totalMs: 54310 },
            { lapMs: 52080, totalMs: 106390 },
            { lapMs: 46820, totalMs: 153210 },
            { lapMs: 50470, totalMs: 203680 },
            { lapMs: 49850, totalMs: 253530 }
        ]);
        verify(five[0].isSlowest);
        verify(!five[0].isFastest);
        verify(five[2].isFastest);
        verify(!five[2].isSlowest);
    }

    function test_clockCalStringsParity() {
        const enKeys = Strings.keys("en").filter(function(k) { return k.indexOf("clockCal.") === 0; });
        const jaKeys = Strings.keys("ja").filter(function(k) { return k.indexOf("clockCal.") === 0; });
        verify(enKeys.length >= 100, "Expected comprehensive clockCal.* i18n keys");
        compare(enKeys, jaKeys);
    }
}
