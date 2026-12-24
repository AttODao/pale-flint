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
    property real baseUtcMs: Date.UTC(2026, 11, 24, 5, 35, 0)
    property int scrubOffsetMin: 0

    signal scheduleAtTimeRequested(string startTime, string endTime)

    clip: true

    readonly property bool _isDesktop: root.layoutMode === "desktop"
    readonly property bool _isSlide: root.layoutMode === "slideover"
    readonly property int _rightPaneW: root._isDesktop ? 320 : 0
    readonly property int _mainW: Math.max(120, root.width - root._rightPaneW)

    readonly property var _rawCities: root.service ? ListUtil.toArray(root.service.cities) : []
    readonly property var _cityTimes: ClockCal.computeCityTimes(root._rawCities, root.baseUtcMs, "Asia/Tokyo", root.scrubOffsetMin)
    readonly property var _heroCity: root._cityTimes.length > 0
        ? root._cityTimes[0]
        : ({ labelJa: "東京", labelEn: "Tokyo", timeText: "14:35", hour: 14, minute: 35, offsetLabel: "UTC+9", dateKey: "2026-12-24", tone: "day", isWorkHours: true })
    readonly property int _secNow: Math.floor(root.baseUtcMs / 1000) % 60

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
                                text: (Config.locale === "ja" ? root._heroCity.labelJa : root._heroCity.labelEn) + " · " + root._heroCity.offsetLabel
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
                                            text: modelData.offsetLabel + (modelData.dayDiff < 0 ? (" · " + Strings.t("clockCal.world.prevDay", Config.locale)) : (modelData.dayDiff > 0 ? (" · " + Strings.t("clockCal.world.nextDay", Config.locale)) : ""))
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
                    width: parent.width
                    from: -720
                    to: 720
                    stepSize: 15
                    value: root.scrubOffsetMin
                    onMoved: root.scrubOffsetMin = Math.round(value)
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
                                Text { anchors.centerIn: parent; visible: !!modelData.isWorkHours; text: "OK"; color: ClockCal.mineralColor("safeChalk"); font.family: Theme.fontMono; font.pixelSize: Theme.px(9); font.weight: Font.Bold }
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
