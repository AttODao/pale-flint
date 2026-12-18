.pragma library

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

function formatJaDateTime(date) {
    var d = _resolveDate(date);
    return formatJaDate(d) + " " + formatTime(d);
}
