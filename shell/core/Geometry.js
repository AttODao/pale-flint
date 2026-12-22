.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure layout geometry helpers for pale-flint.
// All functions are deterministic and free of Qt/Wayland side effects.

var NAV_BAR_HEIGHT = 52;
var STATUS_BAR_HEIGHT_TABLET = 36;
var STATUS_BAR_HEIGHT_PC = 32;

function navBarHeightFor(isTablet, navBarMode) {
    return (isTablet && navBarMode === "buttons") ? NAV_BAR_HEIGHT : 0;
}

// Compute bottom inset so bottom-anchored surfaces (HomeScreen, Dock, Dock Peek,
// Recents, futaba, Greeter power bar) never overlap the 52px 3-button nav bar.
function bottomInset(isTablet, navBarMode, extraMargin) {
    var margin = (typeof extraMargin === "number") ? extraMargin : 0;
    return navBarHeightFor(isTablet, navBarMode) + margin;
}

// Usable content rectangle inside a viewport after top bar and bottom nav bar.
function usableViewport(width, height, isTablet, navBarMode, topBarHeight) {
    var top = (typeof topBarHeight === "number")
        ? topBarHeight
        : (isTablet ? STATUS_BAR_HEIGHT_TABLET : STATUS_BAR_HEIGHT_PC);
    var bottom = navBarHeightFor(isTablet, navBarMode);
    var usableHeight = Math.max(0, height - top - bottom);
    return {
        x: 0,
        y: top,
        width: width,
        height: usableHeight,
        topInset: top,
        bottomInset: bottom
    };
}

// Compute floating dock / dock peek bounding box, guaranteed above navBarHeight.
function dockPeekBounds(viewportWidth, viewportHeight, itemCount, isTablet, navBarMode) {
    var count = Math.max(1, itemCount || 1);
    var itemSize = isTablet ? 56 : 44;
    var gap = isTablet ? 12 : 8;
    var padX = isTablet ? 16 : 12;
    var dockHeight = isTablet ? 76 : 60;
    var maxWidth = Math.max(itemSize + padX * 2, viewportWidth - 32);
    var desiredWidth = count * itemSize + (count - 1) * gap + padX * 2;
    var dockWidth = Math.min(maxWidth, desiredWidth);
    var bottomGap = isTablet ? 14 : 10;
    var navOffset = navBarHeightFor(isTablet, navBarMode);
    var y = Math.max(0, viewportHeight - navOffset - bottomGap - dockHeight);
    var x = Math.round((viewportWidth - dockWidth) / 2);
    return {
        x: x,
        y: y,
        width: dockWidth,
        height: dockHeight,
        bottomClearance: viewportHeight - (y + dockHeight)
    };
}

// Compute 2-split layout geometry for tablet landscape (side-by-side) or portrait (top/bottom).
function splitGeometry(viewportWidth, viewportHeight, isTablet, navBarMode, ratio, gap) {
    var area = usableViewport(viewportWidth, viewportHeight, isTablet, navBarMode);
    var r = (typeof ratio === "number") ? Math.min(0.75, Math.max(0.25, ratio)) : 0.5;
    var g = (typeof gap === "number") ? gap : 8;
    var portrait = viewportHeight > viewportWidth;

    if (portrait) {
        var topH = Math.round((area.height - g) * r);
        var botH = Math.max(0, area.height - g - topH);
        return {
            orientation: "vertical",
            primary: { x: area.x, y: area.y, width: area.width, height: topH },
            secondary: { x: area.x, y: area.y + topH + g, width: area.width, height: botH }
        };
    }

    var leftW = Math.round((area.width - g) * r);
    var rightW = Math.max(0, area.width - g - leftW);
    return {
        orientation: "horizontal",
        primary: { x: area.x, y: area.y, width: leftW, height: area.height },
        secondary: { x: area.x + leftW + g, y: area.y, width: rightW, height: area.height }
    };
}

// Responsive grid column count for HomeScreen / Launcher / Recents.
function responsiveColumns(width, isTablet, isPortrait) {
    if (isTablet) {
        if (isPortrait) {
            return width >= 900 ? 5 : 4;
        }
        return width >= 1400 ? 6 : 5;
    }
    if (width >= 1400) return 6;
    if (width >= 1000) return 5;
    return 4;
}

// Generate a 42-cell (6 weeks x 7 days) calendar month grid (Sunday-start by default,
// or Monday-start when weekStartsOn === 1).
function calendarGrid(year, month1Based, weekStartsOn, todayObj, selectedObj, eventDays) {
    var startDay = (weekStartsOn === 1) ? 1 : 0;
    var first = new Date(year, month1Based - 1, 1);
    var firstDow = first.getDay();
    var leading = (firstDow - startDay + 7) % 7;
    var daysInMonth = new Date(year, month1Based, 0).getDate();
    var daysInPrevMonth = new Date(year, month1Based - 1, 0).getDate();

    var eventSet = {};
    if (eventDays && eventDays.length) {
        for (var e = 0; e < eventDays.length; e++) {
            eventSet[eventDays[e]] = true;
        }
    }

    var cells = [];
    for (var i = 0; i < 42; i++) {
        var dayNum;
        var cellMonth = month1Based;
        var cellYear = year;
        var inCurrentMonth = true;

        if (i < leading) {
            dayNum = daysInPrevMonth - leading + i + 1;
            inCurrentMonth = false;
            cellMonth = month1Based - 1;
            if (cellMonth < 1) {
                cellMonth = 12;
                cellYear = year - 1;
            }
        } else if (i >= leading + daysInMonth) {
            dayNum = i - (leading + daysInMonth) + 1;
            inCurrentMonth = false;
            cellMonth = month1Based + 1;
            if (cellMonth > 12) {
                cellMonth = 1;
                cellYear = year + 1;
            }
        } else {
            dayNum = i - leading + 1;
        }

        var isToday = !!(todayObj
            && todayObj.year === cellYear
            && todayObj.month === cellMonth
            && todayObj.day === dayNum);
        var isSelected = !!(selectedObj
            && selectedObj.year === cellYear
            && selectedObj.month === cellMonth
            && selectedObj.day === dayNum);

        cells.push({
            year: cellYear,
            month: cellMonth,
            day: dayNum,
            inCurrentMonth: inCurrentMonth,
            isToday: isToday,
            isSelected: isSelected,
            hasEvent: inCurrentMonth && !!eventSet[dayNum]
        });
    }
    return cells;
}
