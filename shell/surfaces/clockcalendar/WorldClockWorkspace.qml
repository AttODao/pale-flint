pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// World Clock Workspace (Owner Refinement #3):
// - Unified 144px Hero Card with 112px live MineralAnalogClock
// - Per-city 46px MineralAnalogClock on every city card (synced to live/scrubbed time + day/night tone)
// - Unified 320px Right Context Pane with 24h Time-Scrubber + Schedule Event handoff CTA
Item {
    id: root

    property var service: null
    property string layoutMode: "desktop"
    property real baseUtcMs: Date.now()
    property string localTz: ""
    property bool hasLocalOffsetMin: false
    property int localOffsetMin: -new Date().getTimezoneOffset()
    property int scrubOffsetMin: 0
    property var _scrubCitiesOverride: null
    property int _scrubLocalOffsetOverride: 0
    property bool _hasScrubOverride: false

    signal scheduleAtTimeRequested(string startTime, string endTime)

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property string _refTz: {
        if (root.localTz && root.localTz.length > 0) return root.localTz;
        if (root.service && root.service.localTz && String(root.service.localTz).length > 0) return String(root.service.localTz);
        try {
            const z = Intl.DateTimeFormat().resolvedOptions().timeZone;
            if (z) return String(z);
        } catch (e) {
            // Fallback below
        }
        return "Etc/UTC";
    }
    readonly property bool _useDaemonLocalOff: root._hasScrubOverride || root.hasLocalOffsetMin || !!(root.service && root.service.hasLocalOffsetMin)
    readonly property int _effectiveLocalOffMin: {
        if (root._hasScrubOverride) return root._scrubLocalOffsetOverride;
        if (root.hasLocalOffsetMin) return root.localOffsetMin;
        if (root.service && root.service.hasLocalOffsetMin) return Number(root.service.localOffsetMin);
        return -new Date(root.baseUtcMs).getTimezoneOffset();
    }
    readonly property var _rawCities: (root.scrubOffsetMin !== 0 && root._scrubCitiesOverride)
        ? ListUtil.toArray(root._scrubCitiesOverride)
        : (root.service ? ListUtil.toArray(root.service.cities) : [])
    readonly property var _cityTimes: ClockCal.computeCityTimes(
        root._rawCities,
        root.baseUtcMs,
        root._refTz,
        root.scrubOffsetMin,
        root._useDaemonLocalOff ? root._effectiveLocalOffMin : undefined
    )
    readonly property var _heroCity: {
        if (root._cityTimes.length > 0) return root._cityTimes[0];
        const effMs = root.baseUtcMs + root.scrubOffsetMin * 60000;
        const locOff = root._effectiveLocalOffMin;
        const shifted = new Date(effMs + locOff * 60000);
        const hh = shifted.getUTCHours();
        const mm = shifted.getUTCMinutes();
        const tone = (hh >= 8 && hh < 18) ? "day" : (((hh >= 6 && hh < 8) || (hh >= 18 && hh < 20)) ? "twilight" : "night");
        return {
            labelJa: Strings.t("clockCal.world.heroLocal", Config.locale),
            labelEn: Strings.t("clockCal.world.heroLocal", Config.locale),
            timeText: ClockCal.pad2(hh) + ":" + ClockCal.pad2(mm),
            hour: hh,
            minute: mm,
            tzAbbr: "",
            offsetLabel: ClockCal.formatOffsetLabel(locOff),
            dateKey: ClockCal.formatDateKey(shifted.getUTCFullYear(), shifted.getUTCMonth() + 1, shifted.getUTCDate()),
            tone: tone,
            isWorkHours: (hh >= 9 && hh < 18)
        };
    }
    readonly property int _secNow: Math.floor(root.baseUtcMs / 1000) % 60

    onScrubOffsetMinChanged: {
        if (root.scrubOffsetMin === 0) {
            root._scrubCitiesOverride = null;
            root._hasScrubOverride = false;
            return;
        }
        if (root.service && root.service.connected && typeof root.service.fetchWorldOffsets === "function") {
            const targetShift = root.scrubOffsetMin;
            root.service.fetchWorldOffsets(root.baseUtcMs + targetShift * 60000, function(data, ok) {
                if (ok && data && root.scrubOffsetMin === targetShift) {
                    if (data.cities) root._scrubCitiesOverride = data.cities;
                    if (typeof data.localOffsetMin === "number") {
                        root._scrubLocalOffsetOverride = Math.round(data.localOffsetMin);
                        root._hasScrubOverride = true;
                    }
                }
            });
        }
    }

    // 44px Unified Workspace Toolbar
    Rectangle {
        id: toolbar
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 44; color: Theme.flintPlate
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairlineOuter }

        Row {
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Text {
                text: Strings.t("clockCal.world.title", Config.locale)
                color: Theme.chalkText; font.pixelSize: Theme.px(14); font.weight: Font.DemiBold
            }
            Text {
                visible: root.scrubOffsetMin !== 0 && !root._isSlide
                text: Strings.t("clockCal.world.scrubberPreview", Config.locale, { time: root._heroCity.timeText })
                color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }
        }

        MineralButton {
            visible: root.scrubOffsetMin !== 0
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            compact: true
            text: Strings.t("clockCal.world.scrubberReset", Config.locale)
            onClicked: root.scrubOffsetMin = 0
        }
    }

    // Body area
    Item {
        anchors.top: toolbar.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true

        Flickable {
            anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
            width: root._mainW
            contentWidth: width
            contentHeight: mainCol.implicitHeight + 24
            clip: true

            Column {
                id: mainCol
                x: 12; y: 12
                width: Math.max(80, parent.width - 24)
                spacing: 12

                // Unified 144px Hero Card with 112px Live MineralAnalogClock
                ChamferSurface {
                    objectName: "worldHeroCard"
                    width: parent.width
                    height: root._isSlide ? 124 : 144
                    chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                    fillColor: Theme.flintPlate
                    borderColor: root.scrubOffsetMin !== 0 ? Theme.sparkAmber : Theme.hairlineOuter

                    Row {
                        anchors.fill: parent; anchors.margins: root._isSlide ? 10 : 16; spacing: root._isSlide ? 12 : 20

                        MineralAnalogClock {
                            objectName: "worldHeroAnalogClock"
                            width: root._isSlide ? 84 : 112
                            height: root._isSlide ? 84 : 112
                            hour: root._heroCity.hour
                            minute: root._heroCity.minute
                            second: root._secNow
                            showSeconds: root.scrubOffsetMin === 0
                            dialTone: root._heroCity.tone || "neutral"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            width: Math.max(80, parent.width - (root._isSlide ? 96 : 132))
                            Text {
                                text: (Config.locale === "ja" ? root._heroCity.labelJa : root._heroCity.labelEn) + " · " + (root._heroCity.tzAbbr ? (root._heroCity.tzAbbr + " ") : "") + root._heroCity.offsetLabel
                                color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); elide: Text.ElideRight; width: parent.width
                            }
                            Text {
                                text: root._heroCity.timeText + ":" + ClockCal.pad2(root._secNow)
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(root._isSlide ? 28 : 42); font.weight: Font.Medium; font.features: ({ "tnum": 1 }); elide: Text.ElideRight; width: parent.width
                            }
                            Text {
                                text: root._heroCity.dateKey
                                color: Theme.sparkAmber; font.family: Theme.fontMono; font.pixelSize: Theme.px(11); font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                // 2-col City Cards (1-col on Slide Over) — each with a 46px MineralAnalogClock!
                Grid {
                    width: parent.width
                    columns: root._isSlide ? 1 : 2
                    spacing: 10

                    Repeater {
                        model: root._cityTimes
                        delegate: ChamferSurface {
                            required property var modelData
                            width: root._isSlide ? mainCol.width : Math.max(120, (mainCol.width - 10) / 2)
                            height: 98
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 10
                            fillColor: Theme.flintPlate
                            borderColor: modelData.isWorkHours ? ClockCal.mineralColor("safeChalk") : Theme.hairlineOuter

                            Column {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8

                                Row {
                                    width: parent.width; spacing: 10

                                    MineralAnalogClock {
                                        objectName: "worldCityAnalogClock"
                                        width: 46; height: 46
                                        compact: true
                                        showSeconds: false
                                        hour: modelData.hour
                                        minute: modelData.minute
                                        dialTone: modelData.tone || "neutral"
                                        workHoursRim: !!modelData.isWorkHours
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Column {
                                        width: Math.max(60, parent.width - 130)
                                        anchors.verticalCenter: parent.verticalCenter
                                        Text {
                                            text: Config.locale === "ja" ? modelData.labelJa : modelData.labelEn
                                            color: Theme.chalkText; font.pixelSize: Theme.px(13); font.weight: Font.DemiBold; elide: Text.ElideRight; width: parent.width
                                        }
                                        Text {
                                            text: (modelData.tzAbbr ? (modelData.tzAbbr + " ") : "") + modelData.offsetLabel + (modelData.dayDiff < 0 ? (" · " + Strings.t("clockCal.world.prevDay", Config.locale)) : (modelData.dayDiff > 0 ? (" · " + Strings.t("clockCal.world.nextDay", Config.locale)) : ""))
                                            color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); elide: Text.ElideRight; width: parent.width
                                        }
                                    }

                                    Column {
                                        width: 64
                                        anchors.verticalCenter: parent.verticalCenter
                                        Text {
                                            text: modelData.timeText
                                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(20); font.weight: Font.Medium; font.features: ({ "tnum": 1 }); horizontalAlignment: Text.AlignRight; width: parent.width
                                        }
                                        Text {
                                            visible: !!modelData.isWorkHours
                                            text: Strings.t("clockCal.world.workHours", Config.locale)
                                            color: ClockCal.mineralColor("safeChalk"); font.pixelSize: Theme.px(9); horizontalAlignment: Text.AlignRight; width: parent.width; elide: Text.ElideRight
                                        }
                                    }
                                }

                                // 24h Day/Night Horizon Bar
                                Rectangle {
                                    width: parent.width; height: 8; color: Theme.flintWell; border.color: Theme.hairlineInner; border.width: 1; clip: true
                                    Rectangle { x: parent.width * (6 / 24); width: parent.width * (2 / 24); height: parent.height; color: Theme.sparkDim }
                                    Rectangle { x: parent.width * (8 / 24); width: parent.width * (10 / 24); height: parent.height; color: ClockCal.mineralDimColor("steelBlue") }
                                    Rectangle { x: parent.width * (18 / 24); width: parent.width * (2 / 24); height: parent.height; color: Theme.sparkDim }
                                    Rectangle {
                                        x: Math.max(0, Math.min(parent.width - 2, parent.width * ((modelData.hour + modelData.minute / 60.0) / 24.0)))
                                        width: 2; height: parent.height; color: Theme.sparkAmber
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Unified 320px Right Context Pane (Time-Scrubber + Work Hours + Event Handoff)
        Rectangle {
            visible: root._rightPaneW > 0
            anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
            width: root._rightPaneW
            color: Theme.flintPlate
            clip: true
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 1; color: Theme.hairlineOuter }

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 12

                Text { text: Strings.t("clockCal.world.scrubberTitle", Config.locale); color: Theme.chalkText; font.pixelSize: Theme.px(13); font.weight: Font.DemiBold }
                Text {
                    text: root._heroCity.timeText + " (" + root._heroCity.offsetLabel + ")"
                    color: root.scrubOffsetMin !== 0 ? Theme.sparkAmber : Theme.chalkText
                    font.family: Theme.fontMono; font.pixelSize: Theme.px(18); font.features: ({ "tnum": 1 })
                }

                Slider {
                    id: scrubSlider
                    objectName: "worldScrubSlider"
                    width: parent.width
                    height: 28
                    padding: 0
                    from: -720
                    to: 720
                    stepSize: 15
                    value: root.scrubOffsetMin
                    onMoved: root.scrubOffsetMin = Math.round(value)

                    background: Item {
                        x: scrubSlider.leftPadding
                        y: scrubSlider.topPadding + (scrubSlider.availableHeight - 8) / 2
                        implicitWidth: 200
                        implicitHeight: 8
                        width: scrubSlider.availableWidth
                        height: 8

                        Rectangle {
                            anchors.fill: parent
                            radius: 0
                            color: Theme.flintWell
                            border.color: Theme.hairlineOuter
                            border.width: 1

                            Rectangle {
                                x: Math.min(parent.width * 0.5, parent.width * scrubSlider.visualPosition)
                                width: Math.abs(parent.width * scrubSlider.visualPosition - parent.width * 0.5)
                                height: parent.height
                                radius: 0
                                color: Theme.sparkDim
                            }
                            Rectangle {
                                x: Math.round(parent.width * 0.5)
                                width: 1
                                height: parent.height
                                radius: 0
                                color: Theme.chalkText
                                opacity: 0.45
                            }
                        }
                    }

                    handle: ChamferSurface {
                        x: scrubSlider.leftPadding + scrubSlider.visualPosition * (scrubSlider.availableWidth - width)
                        y: scrubSlider.topPadding + (scrubSlider.availableHeight - height) / 2
                        implicitWidth: 14
                        implicitHeight: 22
                        width: 14
                        height: 22
                        chamferTL: false
                        chamferBL: false
                        chamferBR: false
                        chamferTR: true
                        chamferSize: 4
                        fillColor: Theme.sparkAmber
                        borderColor: Theme.chalkSurface
                        borderWidth: 1
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

                Column {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: root._cityTimes
                        delegate: Row {
                            required property var modelData
                            width: parent ? parent.width : 280; height: 26
                            Text { width: Math.max(60, parent.width - 100); text: Config.locale === "ja" ? modelData.labelJa : modelData.labelEn; color: Theme.chalkText; font.pixelSize: Theme.px(12); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter }
                            Text { width: 52; text: modelData.timeText; color: modelData.isWorkHours ? ClockCal.mineralColor("safeChalk") : Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(12); font.features: ({ "tnum": 1 }); anchors.verticalCenter: parent.verticalCenter }
                            Rectangle { width: 40; height: 16; color: modelData.isWorkHours ? ClockCal.mineralDimColor("safeChalk") : "transparent"; anchors.verticalCenter: parent.verticalCenter
                                Text { anchors.centerIn: parent; visible: !!modelData.isWorkHours; text: Strings.t("clockCal.world.confirmOk", Config.locale); color: ClockCal.mineralColor("safeChalk"); font.family: Theme.fontMono; font.pixelSize: Theme.px(9); font.weight: Font.Bold }
                            }
                        }
                    }
                }

                Item { width: 1; height: Math.max(12, parent.height - 340) }

                MineralButton {
                    width: parent.width
                    primary: true
                    glyphName: "calendar"
                    text: Strings.t("clockCal.world.scheduleAtTime", Config.locale, { time: root._heroCity.timeText })
                    onClicked: {
                        const sh = root._heroCity.hour;
                        const sm = root._heroCity.minute;
                        const endT = ClockCal.pad2((sh + 1) % 24) + ":" + ClockCal.pad2(sm);
                        root.scheduleAtTimeRequested(root._heroCity.timeText, endT);
                    }
                }
            }
        }
    }
}
