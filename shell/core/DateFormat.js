.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

var WEEKDAYS_JA = ["日", "月", "火", "水", "木", "金", "土"];

function pad2(n) {
    var v = Math.floor(Number(n) || 0);
    return v < 10 ? ("0" + v) : String(v);
}

function _resolveDate(date) {
    if (date && typeof date.getHours === "function" && !isNaN(date.getTime())) {
        return date;
    }
    return new Date();
}

function formatTime(date) {
    var d = _resolveDate(date);
    return pad2(d.getHours()) + ":" + pad2(d.getMinutes());
}

function formatJaWeekday(date) {
    var d = _resolveDate(date);
    var idx = d.getDay();
    return WEEKDAYS_JA[(idx >= 0 && idx < 7) ? idx : 0];
}

function formatJaDate(date) {
    var d = _resolveDate(date);
    return (d.getMonth() + 1) + "月" + d.getDate() + "日 (" + formatJaWeekday(d) + ")";
}

function formatShortDayDate(date) {
    var d = _resolveDate(date);
    var wd = (d.getDay() >= 0 && d.getDay() < 7) ? d.getDay() : 0;
    var monIdx = (d.getMonth() >= 0 && d.getMonth() < 12) ? d.getMonth() : 0;
    return WEEKDAYS_SHORT[wd].toUpperCase() + " " + pad2(d.getDate()) + " " + MONTHS_SHORT[monIdx].toUpperCase();
}

function formatJaDateTime(date) {
    var d = _resolveDate(date);
    return formatJaDate(d) + " " + formatTime(d);
}

var MONTHS_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
var WEEKDAYS_SHORT = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
var WEEKDAYS_LONG = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

function formatWithPattern(date, pattern) {
    var fmt = String(pattern || "").trim();
    var d = _resolveDate(date);
    if (fmt.length === 0) {
        return formatJaDateTime(d);
    }
    var yyyy = String(d.getFullYear());
    var yy = yyyy.slice(-2);
    var M = String(d.getMonth() + 1);
    var MM = pad2(d.getMonth() + 1);
    var dd = pad2(d.getDate());
    var dayNum = String(d.getDate());
    var HH = pad2(d.getHours());
    var H = String(d.getHours());
    var mm = pad2(d.getMinutes());
    var m = String(d.getMinutes());
    var ss = pad2(d.getSeconds());
    var s = String(d.getSeconds());
    var wd = (d.getDay() >= 0 && d.getDay() < 7) ? d.getDay() : 0;
    var monIdx = (d.getMonth() >= 0 && d.getMonth() < 12) ? d.getMonth() : 0;

    if (fmt.indexOf("%") !== -1) {
        return fmt.replace(/%[YymdaAbBHMS%]/g, function(tok) {
            switch (tok) {
            case "%Y": return yyyy;
            case "%y": return yy;
            case "%m": return MM;
            case "%d": return dd;
            case "%a": return WEEKDAYS_SHORT[wd];
            case "%A": return WEEKDAYS_LONG[wd];
            case "%b": return MONTHS_SHORT[monIdx];
            case "%B": return MONTHS_SHORT[monIdx];
            case "%H": return HH;
            case "%M": return mm;
            case "%S": return ss;
            case "%%": return "%";
            default: return tok;
            }
        });
    }

    return fmt.replace(/yyyy|yy|dddd|ddd|MM|M|dd|d|HH|H|mm|m|ss|s/g, function(tok) {
        switch (tok) {
        case "yyyy": return yyyy;
        case "yy": return yy;
        case "dddd": return WEEKDAYS_LONG[wd];
        case "ddd": return WEEKDAYS_JA[wd];
        case "MM": return MM;
        case "M": return M;
        case "dd": return dd;
        case "d": return dayNum;
        case "HH": return HH;
        case "H": return H;
        case "mm": return mm;
        case "m": return m;
        case "ss": return ss;
        case "s": return s;
        default: return tok;
        }
    });
}
