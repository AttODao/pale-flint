import QtQuick
import QtTest
import "../../shell/core/Geometry.js" as Geometry

TestCase {
    id: testCase
    name: "GeometryTests"

    function test_navBarHeight_tabletButtons() {
        compare(Geometry.navBarHeightFor(true, "buttons"), 52);
        compare(Geometry.bottomInset(true, "buttons", 0), 52);
        compare(Geometry.bottomInset(true, "buttons", 12), 64);
    }

    function test_navBarHeight_gesturesAndDesktop() {
        compare(Geometry.navBarHeightFor(true, "gestures"), 0);
        compare(Geometry.navBarHeightFor(false, "buttons"), 0);
        compare(Geometry.navBarHeightFor(false, "gestures"), 0);
        compare(Geometry.bottomInset(true, "gestures", 12), 12);
        compare(Geometry.bottomInset(false, "buttons", 12), 12);
    }

    function test_usableViewport_clearances() {
        var tabButtons = Geometry.usableViewport(1600, 1068, true, "buttons");
        compare(tabButtons.topInset, 36);
        compare(tabButtons.bottomInset, 52);
        compare(tabButtons.height, 1068 - 36 - 52);

        var tabGestures = Geometry.usableViewport(1600, 1068, true, "gestures");
        compare(tabGestures.bottomInset, 0);
        compare(tabGestures.height, 1068 - 36);

        var desktop = Geometry.usableViewport(1600, 900, false, "buttons");
        compare(desktop.topInset, 32);
        compare(desktop.bottomInset, 0);
        compare(desktop.height, 900 - 32);
    }

    function test_dockPeekBounds_noOverlapWithNavBar() {
        var tabBtnDock = Geometry.dockPeekBounds(1600, 1068, 7, true, "buttons");
        // Bottom edge of dock must sit at least 52 + 14 = 66px above viewport bottom.
        compare(tabBtnDock.bottomClearance, 66);
        verify(tabBtnDock.y + tabBtnDock.height <= 1068 - 52);

        var tabGestDock = Geometry.dockPeekBounds(1600, 1068, 7, true, "gestures");
        compare(tabGestDock.bottomClearance, 14);

        var pcDock = Geometry.dockPeekBounds(1600, 900, 7, false, "buttons");
        compare(pcDock.bottomClearance, 10);
    }

    function test_splitGeometry_landscapeAndPortrait() {
        var land = Geometry.splitGeometry(1600, 1068, true, "buttons", 0.5, 8);
        compare(land.orientation, "horizontal");
        compare(land.primary.y, 36);
        compare(land.primary.height, 1068 - 36 - 52);
        compare(land.primary.width + land.secondary.width + 8, 1600);

        var port = Geometry.splitGeometry(1068, 1600, true, "buttons", 0.5, 8);
        compare(port.orientation, "vertical");
        compare(port.primary.width, 1068);
        compare(port.primary.height + port.secondary.height + 8, 1600 - 36 - 52);
    }

    function test_calendarGrid_states() {
        var cells = Geometry.calendarGrid(
            2026,
            12,
            0,
            { year: 2026, month: 12, day: 18 },
            { year: 2026, month: 12, day: 20 },
            [5, 18, 25]
        );
        compare(cells.length, 42);

        var foundToday = null;
        var foundSelected = null;
        var eventCount = 0;
        for (var i = 0; i < cells.length; i++) {
            if (cells[i].isToday) foundToday = cells[i];
            if (cells[i].isSelected) foundSelected = cells[i];
            if (cells[i].hasEvent) eventCount += 1;
        }
        verify(foundToday !== null);
        compare(foundToday.day, 18);
        verify(foundToday.hasEvent);
        verify(foundSelected !== null);
        compare(foundSelected.day, 20);
        compare(eventCount, 3);
    }

    function test_responsiveColumns() {
        compare(Geometry.responsiveColumns(1600, true, false), 6);
        compare(Geometry.responsiveColumns(1068, true, true), 5);
        compare(Geometry.responsiveColumns(800, true, true), 4);
        compare(Geometry.responsiveColumns(1600, false, false), 6);
    }
}
