pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../core"
import "../../core/ClockCalendarModel.js" as ClockCal

// Geometric octagonal Mineral Analog Clock (zero blur, zero gradients, crisp ticks).
// Supports optional second hand, amber next-alarm bezel marker, day/night dial tone,
// and safeChalk work-hours rim highlight.
Canvas {
    id: root

    property int hour: 14
    property int minute: 35
    property int second: 0
    property bool showSeconds: true
    property int alarmMarkerHour: -1
    property int alarmMarkerMin: 0
    property string dialTone: "neutral" // "neutral" | "day" | "twilight" | "night"
    property bool workHoursRim: false
    property bool compact: false
    property bool nightDim: false

    width: 112
    height: 112
    implicitWidth: 112
    implicitHeight: 112

    onHourChanged: requestPaint()
    onMinuteChanged: requestPaint()
    onSecondChanged: requestPaint()
    onShowSecondsChanged: requestPaint()
    onAlarmMarkerHourChanged: requestPaint()
    onAlarmMarkerMinChanged: requestPaint()
    onDialToneChanged: requestPaint()
    onWorkHoursRimChanged: requestPaint()
    onNightDimChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        const w = root.width;
        const h = root.height;
        if (w <= 0 || h <= 0) return;
        ctx.reset();

        const cx = w / 2;
        const cy = h / 2;
        const r = Math.min(w, h) / 2 - 2;
        const ch = Math.max(4, Math.round(r * 0.24));

        // Octagonal Mineral dial path
        function traceOctagon(rad, cut) {
            ctx.beginPath();
            ctx.moveTo(cx - rad + cut, cy - rad);
            ctx.lineTo(cx + rad - cut, cy - rad);
            ctx.lineTo(cx + rad, cy - rad + cut);
            ctx.lineTo(cx + rad, cy + rad - cut);
            ctx.lineTo(cx + rad - cut, cy + rad);
            ctx.lineTo(cx - rad + cut, cy + rad);
            ctx.lineTo(cx - rad, cy + rad - cut);
            ctx.lineTo(cx - rad, cy - rad + cut);
            ctx.closePath();
        }

        let fill = "#141619";
        let rim = "#383E47";
        if (root.dialTone === "day") {
            fill = "#1D2835";
            rim = "#8FB1D4";
        } else if (root.dialTone === "twilight") {
            fill = "#26211B";
            rim = "#5A462F";
        } else if (root.dialTone === "night") {
            fill = "#101214";
            rim = "#2D323A";
        }
        if (root.workHoursRim) {
            rim = "#9EC4A6";
        }
        if (root.nightDim) {
            fill = "#101214";
            rim = "#5A462F";
        }

        traceOctagon(r, ch);
        ctx.fillStyle = fill;
        ctx.fill();
        ctx.lineWidth = 1.5;
        ctx.strokeStyle = rim;
        ctx.stroke();

        // Inner hairline frame
        if (!root.compact && r > 32) {
            traceOctagon(r - 4, Math.max(3, ch - 2));
            ctx.lineWidth = 1;
            ctx.strokeStyle = "#2D323A";
            ctx.stroke();
        }

        // Hour ticks (12) and subtle minute ticks (60 on non-compact dials)
        const tickOuter = r - (root.compact ? 4 : 7);
        if (!root.compact && r >= 40) {
            ctx.strokeStyle = "#383E47";
            ctx.lineWidth = 1;
            for (let m = 0; m < 60; m++) {
                if (m % 5 === 0) continue;
                const ang = (m * 6 - 90) * Math.PI / 180;
                ctx.beginPath();
                ctx.moveTo(cx + Math.cos(ang) * (tickOuter - 3), cy + Math.sin(ang) * (tickOuter - 3));
                ctx.lineTo(cx + Math.cos(ang) * tickOuter, cy + Math.sin(ang) * tickOuter);
                ctx.stroke();
            }
        }
        for (let i = 0; i < 12; i++) {
            const major = (i % 3 === 0);
            const ang = (i * 30 - 90) * Math.PI / 180;
            const len = root.compact ? (major ? 5 : 3) : (major ? 8 : 5);
            ctx.strokeStyle = major ? (root.nightDim ? "#E0A35C" : "#EAE9E4") : "#6B7380";
            ctx.lineWidth = major ? 1.5 : 1;
            ctx.beginPath();
            ctx.moveTo(cx + Math.cos(ang) * (tickOuter - len), cy + Math.sin(ang) * (tickOuter - len));
            ctx.lineTo(cx + Math.cos(ang) * tickOuter, cy + Math.sin(ang) * tickOuter);
            ctx.stroke();
        }

        // Optional next-alarm amber bezel marker (Hero Alarms analog clock)
        if (root.alarmMarkerHour >= 0 && root.alarmMarkerHour <= 23) {
            const ah = (root.alarmMarkerHour % 12) + (root.alarmMarkerMin / 60.0);
            const aAng = (ah * 30 - 90) * Math.PI / 180;
            const mr = r - (root.compact ? 4 : 6);
            const mx = cx + Math.cos(aAng) * mr;
            const my = cy + Math.sin(aAng) * mr;
            ctx.save();
            ctx.translate(mx, my);
            ctx.rotate(Math.PI / 4);
            ctx.fillStyle = "#E0A35C";
            ctx.fillRect(-3.5, -3.5, 7, 7);
            ctx.restore();
        }

        // Hands
        const h12 = (root.hour % 12) + root.minute / 60.0;
        const hAng = (h12 * 30 - 90) * Math.PI / 180;
        const mAng = ((root.minute + root.second / 60.0) * 6 - 90) * Math.PI / 180;
        const sAng = (root.second * 6 - 90) * Math.PI / 180;

        // Hour hand
        ctx.strokeStyle = root.nightDim ? "#B8854C" : "#E6E5E0";
        ctx.lineWidth = root.compact ? 2.2 : 3.0;
        ctx.beginPath();
        ctx.moveTo(cx, cy);
        ctx.lineTo(cx + Math.cos(hAng) * (r * 0.48), cy + Math.sin(hAng) * (r * 0.48));
        ctx.stroke();

        // Minute hand
        ctx.strokeStyle = root.nightDim ? "#E0A35C" : "#EAE9E4";
        ctx.lineWidth = root.compact ? 1.5 : 2.0;
        ctx.beginPath();
        ctx.moveTo(cx, cy);
        ctx.lineTo(cx + Math.cos(mAng) * (r * 0.70), cy + Math.sin(mAng) * (r * 0.70));
        ctx.stroke();

        // Second hand (Spark Amber)
        if (root.showSeconds) {
            ctx.strokeStyle = "#E0A35C";
            ctx.lineWidth = 1.0;
            ctx.beginPath();
            ctx.moveTo(cx - Math.cos(sAng) * (r * 0.16), cy - Math.sin(sAng) * (r * 0.16));
            ctx.lineTo(cx + Math.cos(sAng) * (r * 0.78), cy + Math.sin(sAng) * (r * 0.78));
            ctx.stroke();
        }

        // Center square mineral pin
        const pin = root.compact ? 2 : 3;
        ctx.fillStyle = "#E0A35C";
        ctx.fillRect(cx - pin, cy - pin, pin * 2, pin * 2);
    }
}
