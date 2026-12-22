.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure Calendar grid and agenda model for CalendarPopover.
// Produces a deterministic 6-row x 7-column (42-cell) month grid.

function pad2(n) {
    return n < 10 ? ("0" + n) : String(n);
}

function dateKey(year, month1Based, day) {
    return String(year) + "-" + pad2(month1Based) + "-" + pad2(day);
}

function formatMonthTitle(year, month1Based) {
    return String(year) + "年 " + String(month1Based) + "月";
}

function weekdayHeaders(weekStartsOn) {
    if (weekStartsOn === 1) {
        return [
            { label: "月", isSunday: false },
            { label: "火", isSunday: false },
            { label: "水", isSunday: false },
            { label: "木", isSunday: false },
            { label: "金", isSunday: false },
            { label: "土", isSunday: false },
            { label: "日", isSunday: true }
        ];
    }
    return [
        { label: "日", isSunday: true },
        { label: "月", isSunday: false },
        { label: "火", isSunday: false },
        { label: "水", isSunday: false },
        { label: "木", isSunday: false },
        { label: "金", isSunday: false },
        { label: "土", isSunday: false }
    ];
}

function stepMonth(year, month1Based, delta) {
    var total = (year * 12 + (month1Based - 1)) + delta;
    var nextYear = Math.floor(total / 12);
    var nextMonth = ((total % 12) + 12) % 12 + 1;
    return { year: nextYear, month: nextMonth };
}

function stepDay(year, month1Based, day, deltaDays) {
    var d = new Date(year, month1Based - 1, day + deltaDays);
    return {
        year: d.getFullYear(),
        month: d.getMonth() + 1,
        day: d.getDate()
    };
}

function _eventDateKey(ev) {
    if (!ev) return "";
    if (typeof ev.date === "string" && ev.date.length >= 10) {
        return ev.date.slice(0, 10);
    }
    if (typeof ev.year === "number" && typeof ev.month === "number" && typeof ev.day === "number") {
        return dateKey(ev.year, ev.month, ev.day);
    }
    return "";
}

function eventsForDay(events, year, month1Based, day) {
    if (!events || !events.length) return [];
    var key = dateKey(year, month1Based, day);
    var matched = [];
    for (var i = 0; i < events.length; i++) {
        if (_eventDateKey(events[i]) === key) {
            matched.push(events[i]);
        }
    }
    matched.sort(function(a, b) {
        var ta = String((a && a.startTime) || "99:99");
        var tb = String((b && b.startTime) || "99:99");
        if (ta < tb) return -1;
        if (ta > tb) return 1;
        return 0;
    });
    return matched;
}

function buildMonthGrid(year, month1Based, options) {
    var opts = options || {};
    var startDay = (opts.weekStartsOn === 1) ? 1 : 0;
    var todayObj = opts.today || null;
    var selectedObj = opts.selected || null;
    var allEvents = Array.isArray(opts.events) ? opts.events : [];
    var extraEventDays = Array.isArray(opts.eventDays) ? opts.eventDays : [];

    var extraDaySet = {};
    for (var d = 0; d < extraEventDays.length; d++) {
        extraDaySet[extraEventDays[d]] = true;
    }

    var eventsByKey = {};
    for (var e = 0; e < allEvents.length; e++) {
        var ek = _eventDateKey(allEvents[e]);
        if (!ek) continue;
        if (!eventsByKey[ek]) eventsByKey[ek] = [];
        eventsByKey[ek].push(allEvents[e]);
    }

    var first = new Date(year, month1Based - 1, 1);
    var firstDow = first.getDay();
    var leading = (firstDow - startDay + 7) % 7;
    var daysInMonth = new Date(year, month1Based, 0).getDate();
    var daysInPrevMonth = new Date(year, month1Based - 1, 0).getDate();

    var cells = [];
    for (var i = 0; i < 42; i++) {
        var dayNum;
        var cellMonth = month1Based;
        var cellYear = year;
        var leadingOut = false;
        var trailingOut = false;
        var inMonth = true;

        if (i < leading) {
            dayNum = daysInPrevMonth - leading + i + 1;
            leadingOut = true;
            inMonth = false;
            cellMonth = month1Based - 1;
            if (cellMonth < 1) {
                cellMonth = 12;
                cellYear = year - 1;
            }
        } else if (i >= leading + daysInMonth) {
            dayNum = i - (leading + daysInMonth) + 1;
            trailingOut = true;
            inMonth = false;
            cellMonth = month1Based + 1;
            if (cellMonth > 12) {
                cellMonth = 1;
                cellYear = year + 1;
            }
        } else {
            dayNum = i - leading + 1;
        }

        var key = dateKey(cellYear, cellMonth, dayNum);
        var dow = new Date(cellYear, cellMonth - 1, dayNum).getDay();
        var dayEvents = eventsByKey[key] ? eventsByKey[key].slice() : [];
        if (dayEvents.length > 1) {
            dayEvents.sort(function(a, b) {
                var ta = String((a && a.startTime) || "99:99");
                var tb = String((b && b.startTime) || "99:99");
                if (ta < tb) return -1;
                if (ta > tb) return 1;
                return 0;
            });
        }

        var isToday = !!(todayObj
            && todayObj.year === cellYear
            && todayObj.month === cellMonth
            && todayObj.day === dayNum);
        var isSelected = !!(selectedObj
            && selectedObj.year === cellYear
            && selectedObj.month === cellMonth
            && selectedObj.day === dayNum);
        var hasEvents = dayEvents.length > 0 || (inMonth && !!extraDaySet[dayNum]);
        var eventColor = (dayEvents.length > 0 && dayEvents[0] && dayEvents[0].color)
            ? String(dayEvents[0].color)
            : "";

        cells.push({
            year: cellYear,
            month: cellMonth,
            day: dayNum,
            dateKey: key,
            leadingOut: leadingOut,
            inMonth: inMonth,
            trailingOut: trailingOut,
            isToday: isToday,
            isSelected: isSelected,
            isSunday: dow === 0,
            isSaturday: dow === 6,
            hasEvents: hasEvents,
            eventColor: eventColor,
            events: dayEvents
        });
    }

    return cells;
}
