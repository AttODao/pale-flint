import QtQuick
import QtTest
import "../../shell/core/CalendarModel.js" as CalendarModel

TestCase {
    name: "CalendarModelTests"

    function test_december_2026_grid_alignment() {
        // Dec 1, 2026 is a Tuesday (dow = 2).
        const events = [
            { date: "2026-12-18", startTime: "14:00", title: "Release Sync" },
            { date: "2026-12-18", startTime: "09:30", title: "Standup" },
            { date: "2026-12-25", startTime: "10:00", title: "Holiday" }
        ];
        const grid = CalendarModel.buildMonthGrid(2026, 12, {
            weekStartsOn: 0,
            today: { year: 2026, month: 12, day: 18 },
            selected: { year: 2026, month: 12, day: 20 },
            events: events
        });

        compare(grid.length, 42);
        // Leading out: Nov 29 (Sun), Nov 30 (Mon)
        compare(grid[0].year, 2026);
        compare(grid[0].month, 11);
        compare(grid[0].day, 29);
        verify(grid[0].leadingOut);
        verify(!grid[0].inMonth);
        verify(grid[0].isSunday);

        compare(grid[1].month, 11);
        compare(grid[1].day, 30);
        verify(grid[1].leadingOut);

        // Dec 1 is index 2
        compare(grid[2].month, 12);
        compare(grid[2].day, 1);
        verify(grid[2].inMonth);
        verify(!grid[2].leadingOut);
        verify(!grid[2].trailingOut);

        // Dec 18 is index 2 + 17 = 19 (Today + 2 sorted events)
        const dec18 = grid[19];
        compare(dec18.day, 18);
        verify(dec18.isToday);
        verify(!dec18.isSelected);
        verify(dec18.hasEvents);
        compare(dec18.events.length, 2);
        compare(dec18.events[0].startTime, "09:30");
        compare(dec18.events[1].startTime, "14:00");

        // Dec 20 is index 2 + 19 = 21 (Selected)
        const dec20 = grid[21];
        compare(dec20.day, 20);
        verify(dec20.isSelected);
        verify(!dec20.isToday);
        verify(!dec20.hasEvents);

        // Trailing out starts at index 2 + 31 = 33 (Jan 1, 2027)
        const jan1 = grid[33];
        compare(jan1.year, 2027);
        compare(jan1.month, 1);
        compare(jan1.day, 1);
        verify(jan1.trailingOut);
        verify(!jan1.inMonth);
    }

    function test_leap_year_february_2024_and_non_leap_2026() {
        const leapGrid = CalendarModel.buildMonthGrid(2024, 2, { weekStartsOn: 0 });
        compare(leapGrid.length, 42);
        // Feb 1, 2024 is Thursday (index 4), Feb 29 is index 4 + 28 = 32
        compare(leapGrid[4].day, 1);
        verify(leapGrid[4].inMonth);
        compare(leapGrid[32].month, 2);
        compare(leapGrid[32].day, 29);
        verify(leapGrid[32].inMonth);
        compare(leapGrid[33].month, 3);
        compare(leapGrid[33].day, 1);
        verify(leapGrid[33].trailingOut);

        const nonLeap = CalendarModel.buildMonthGrid(2026, 2, { weekStartsOn: 0 });
        // Feb 1, 2026 is Sunday (index 0), Feb 28 is index 27, Mar 1 is index 28
        compare(nonLeap[0].day, 1);
        compare(nonLeap[27].day, 28);
        verify(nonLeap[27].inMonth);
        compare(nonLeap[28].month, 3);
        compare(nonLeap[28].day, 1);
        verify(nonLeap[28].trailingOut);
    }

    function test_stepMonth_and_eventsForDay() {
        const nextJan = CalendarModel.stepMonth(2026, 12, 1);
        compare(nextJan.year, 2027);
        compare(nextJan.month, 1);

        const prevDec = CalendarModel.stepMonth(2026, 1, -1);
        compare(prevDec.year, 2025);
        compare(prevDec.month, 12);

        const evs = CalendarModel.eventsForDay([
            { date: "2026-12-18", startTime: "15:00", title: "B" },
            { date: "2026-12-18", startTime: "08:00", title: "A" },
            { date: "2026-12-19", startTime: "09:00", title: "C" }
        ], 2026, 12, 18);
        compare(evs.length, 2);
        compare(evs[0].title, "A");
        compare(evs[1].title, "B");
    }

    function test_stepDay_boundaries() {
        // Year boundary forward (Dec 31 -> Jan 1)
        const nextYear = CalendarModel.stepDay(2026, 12, 31, 1);
        compare(nextYear.year, 2027);
        compare(nextYear.month, 1);
        compare(nextYear.day, 1);

        // Year boundary backward (Jan 1 -> Dec 31)
        const prevYear = CalendarModel.stepDay(2026, 1, 1, -1);
        compare(prevYear.year, 2025);
        compare(prevYear.month, 12);
        compare(prevYear.day, 31);

        // Leap year Feb 28 + 1 -> Feb 29 -> Mar 1
        const leap29 = CalendarModel.stepDay(2024, 2, 28, 1);
        compare(leap29.year, 2024);
        compare(leap29.month, 2);
        compare(leap29.day, 29);

        const leapMar1 = CalendarModel.stepDay(2024, 2, 29, 1);
        compare(leapMar1.year, 2024);
        compare(leapMar1.month, 3);
        compare(leapMar1.day, 1);

        // Non-leap year Feb 28 + 1 -> Mar 1
        const nonLeapMar1 = CalendarModel.stepDay(2026, 2, 28, 1);
        compare(nonLeapMar1.year, 2026);
        compare(nonLeapMar1.month, 3);
        compare(nonLeapMar1.day, 1);

        // Week step (+7 / -7) across month boundary
        const plusWeek = CalendarModel.stepDay(2026, 1, 28, 7);
        compare(plusWeek.year, 2026);
        compare(plusWeek.month, 2);
        compare(plusWeek.day, 4);

        const minusWeek = CalendarModel.stepDay(2026, 3, 3, -7);
        compare(minusWeek.year, 2026);
        compare(minusWeek.month, 2);
        compare(minusWeek.day, 24);
    }
}
