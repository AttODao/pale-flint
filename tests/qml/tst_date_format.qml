import QtQuick
import QtTest
import "../../shell/core/DateFormat.js" as DateFormat

TestCase {
    id: testCase
    name: "DateFormatTests"

    function test_formatTimePadsZeroes() {
        const d1 = new Date(2026, 11, 18, 5, 7, 0);
        compare(DateFormat.formatTime(d1), "05:07");

        const d2 = new Date(2026, 11, 18, 23, 59, 0);
        compare(DateFormat.formatTime(d2), "23:59");
    }

    function test_formatJaWeekdaysIndependentOfLocale() {
        // 2026-12-13 is Sunday (日) through 2026-12-19 Saturday (土)
        const expected = ["日", "月", "火", "水", "木", "金", "土"];
        for (let i = 0; i < 7; i++) {
            const d = new Date(2026, 11, 13 + i, 9, 30, 0);
            compare(DateFormat.formatJaWeekday(d), expected[i]);
            compare(DateFormat.formatJaDate(d), "12月" + (13 + i) + "日 (" + expected[i] + ")");
        }
    }

    function test_formatJaDateTimeCombinesDateAndTime() {
        const d = new Date(2026, 11, 18, 19, 45, 0);
        compare(DateFormat.formatJaDateTime(d), "12月18日 (金) 19:45");
    }

    function test_formatShortDayDate() {
        const d = new Date(2026, 11, 21, 9, 5, 0);
        compare(DateFormat.formatShortDayDate(d), "MON 21 DEC");
    }
}
