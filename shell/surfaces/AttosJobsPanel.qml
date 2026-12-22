pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/AttosJobsModel.js" as AttosJobsModel
import "../components"

// attos-jobs & shutdown-hold modal panel (Architectural Mineral):
// - dangerOxide shutdown-hold banner with tabular countdown and two-step "全停止" confirmation
// - RecessedWell job rows with sparkAmber active dots and two-step stop confirmation
// - Pause / Resume toggle with two-step confirmation
OverlayPanelWindow {
    id: root

    property var attosJobsService: null
    property string confirmKey: "" // "", "stop-all", "pause-toggle", or "stop:<id>"
    readonly property bool loading: !!(attosJobsService && (attosJobsService.loading || attosJobsService.refreshing))
    readonly property string errorText: (attosJobsService && attosJobsService.lastError)
        ? String(attosJobsService.lastError)
        : ""

    panelNamespace: "pale-flint-attos-jobs"
    onDismissRequested: root.close()

    function open() {
        confirmKey = "";
        if (attosJobsService) attosJobsService.pollNow();
        active = true;
    }

    function close() {
        confirmKey = "";
        active = false;
    }

    function _requestConfirmed(key, actionFn) {
        if (confirmKey === key) {
            confirmKey = "";
            actionFn();
        } else {
            confirmKey = key;
            confirmResetTimer.restart();
        }
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root.confirmKey = ""
    }

    ChamferSurface {
        anchors.centerIn: parent
        width: Math.min(parent.width - 32, 540)
        height: Math.min(parent.height - 80 - Profile.navBarHeight, contentCol.implicitHeight + 40)
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
            ? Theme.dangerOxide
            : Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
            ? Theme.dangerOxide
            : Theme.sparkAmber

        Column {
            id: contentCol
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // Header
            Item {
                width: parent.width
                height: Profile.isTablet ? 44 : 36

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 0
                        anchors.verticalCenter: parent.verticalCenter
                        color: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                            ? Theme.dangerOxide
                            : ((root.attosJobsService && root.attosJobsService.count > 0) ? Theme.sparkAmber : Theme.flintTextMuted)
                    }

                    Text {
                        text: ((root.attosJobsService && root.attosJobsService.source === "systemd-inhibit") ? "SHUTDOWN INHIBITORS" : "ATTOS-JOBS")
                            + (root.attosJobsService && root.attosJobsService.host ? (" // " + String(root.attosJobsService.host).toUpperCase()) : "")
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // Pause / Resume two-step button (attos-jobs only; read-only in systemd-inhibit mode)
                    ChamferSurface {
                        id: pauseBtn
                        readonly property bool isPaused: !!(root.attosJobsService && root.attosJobsService.paused)
                        readonly property bool confirming: root.confirmKey === "pause-toggle"
                        visible: !!(root.attosJobsService && root.attosJobsService.enabled)
                        height: Profile.isTablet ? 44 : 34
                        width: confirming ? (pauseLbl.implicitWidth + 24) : (Profile.isTablet ? 44 : 34)
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: confirming
                            ? Theme.chalkSurface
                            : (pauseArea.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && pauseArea.containsMouse) ? Theme.surfaceHigh : Theme.flintPlate))
                        borderColor: pauseBtn.activeFocus
                            ? Theme.sparkAmber
                            : (confirming ? Theme.chalkSurface : Theme.hairlineOuter)
                        borderWidth: pauseBtn.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: confirming
                        sparkColor: Theme.sparkAmber
                        activeFocusOnTab: !!(root.attosJobsService && root.attosJobsService.enabled)
                        Accessible.role: Accessible.Button
                        Accessible.name: pauseBtn.confirming
                            ? (pauseBtn.isPaused ? "再開を確定" : "一時停止を確定")
                            : (pauseBtn.isPaused ? "再開" : "一時停止")

                        Keys.onReturnPressed: function(event) {
                            if (!root.attosJobsService) return;
                            root._requestConfirmed("pause-toggle", function() {
                                if (pauseBtn.isPaused) root.attosJobsService.resume();
                                else root.attosJobsService.pause();
                            });
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: function(event) {
                            if (!root.attosJobsService) return;
                            root._requestConfirmed("pause-toggle", function() {
                                if (pauseBtn.isPaused) root.attosJobsService.resume();
                                else root.attosJobsService.pause();
                            });
                            event.accepted = true;
                        }
                        Keys.onSpacePressed: function(event) {
                            if (!root.attosJobsService) return;
                            root._requestConfirmed("pause-toggle", function() {
                                if (pauseBtn.isPaused) root.attosJobsService.resume();
                                else root.attosJobsService.pause();
                            });
                            event.accepted = true;
                        }

                        Text {
                            id: pauseLbl
                            anchors.centerIn: parent
                            text: pauseBtn.confirming
                                ? (pauseBtn.isPaused ? "再開を確定" : "一時停止を確定")
                                : (pauseBtn.isPaused ? "▶" : "⏸")
                            color: pauseBtn.confirming ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: pauseBtn.confirming ? Theme.px(10) : 14
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: pauseArea
                            anchors.fill: parent
                            hoverEnabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.attosJobsService) return;
                                root._requestConfirmed("pause-toggle", function() {
                                    if (pauseBtn.isPaused) root.attosJobsService.resume();
                                    else root.attosJobsService.pause();
                                });
                            }
                        }
                    }

                    IconButton {
                        iconText: "✕"
                        radius: Theme.chamferSm
                        buttonSize: Profile.isTablet ? 44 : 34
                        accessibleLabel: "閉じる"
                        onClicked: root.close()
                    }
                }
            }

            // dangerOxide shutdown-hold banner
            ChamferSurface {
                visible: !!(root.attosJobsService && root.attosJobsService.preparingForShutdown)
                width: parent.width
                height: Profile.isTablet ? 52 : 46
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.dangerBg
                borderColor: Theme.dangerOxide
                borderWidth: Theme.borderWidth
                topSparkActive: true
                sparkColor: Theme.dangerOxide

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: stopAllBtn.visible ? (stopAllBtn.width + 18) : 14
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: {
                        const sec = root.attosJobsService ? root.attosJobsService.shutdownCountdownSec : 0;
                        return sec > 0
                            ? ("電源オフ待機中 · " + AttosJobsModel.formatDuration(sec))
                            : "電源オフ待機中 (shutdown-hold)";
                    }
                    color: Theme.dangerOxide
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }

                ChamferSurface {
                    id: stopAllBtn
                    readonly property bool confirming: root.confirmKey === "stop-all"
                    visible: !!(root.attosJobsService && root.attosJobsService.enabled)
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 44 : 30
                    width: stopAllLbl.implicitWidth + 24
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: confirming ? Theme.dangerFill : Theme.chalkSurface
                    borderColor: stopAllBtn.activeFocus
                        ? Theme.sparkAmber
                        : (confirming ? Theme.dangerFill : Theme.chalkSurface)
                    borderWidth: stopAllBtn.activeFocus ? 2 : Theme.borderWidth
                    activeFocusOnTab: !!(root.attosJobsService && root.attosJobsService.enabled && root.attosJobsService.preparingForShutdown)
                    Accessible.role: Accessible.Button
                    Accessible.name: stopAllBtn.confirming ? "本当に全停止" : "全停止"

                    Keys.onReturnPressed: function(event) {
                        if (!root.attosJobsService) return;
                        root._requestConfirmed("stop-all", function() {
                            root.attosJobsService.stopAll();
                        });
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        if (!root.attosJobsService) return;
                        root._requestConfirmed("stop-all", function() {
                            root.attosJobsService.stopAll();
                        });
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        if (!root.attosJobsService) return;
                        root._requestConfirmed("stop-all", function() {
                            root.attosJobsService.stopAll();
                        });
                        event.accepted = true;
                    }

                    Text {
                        id: stopAllLbl
                        anchors.centerIn: parent
                        text: stopAllBtn.confirming ? "本当に全停止" : "全停止"
                        color: stopAllBtn.confirming ? Theme.dangerFg : Theme.inkOnChalk
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.attosJobsService) return;
                            root._requestConfirmed("stop-all", function() {
                                root.attosJobsService.stopAll();
                            });
                        }
                    }
                }
            }

            // Error status line
            Text {
                objectName: "attosJobsErrorText"
                visible: root.errorText.length > 0
                width: parent.width
                text: root.errorText
                color: Theme.dangerOxide
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                wrapMode: Text.Wrap
            }

            // Empty / Loading state
            Text {
                visible: !root.attosJobsService || root.attosJobsService.count === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 12
                bottomPadding: 12
                text: root.loading ? "ジョブを取得中..." : "実行中のジョブはありません"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(13)
            }

            // Running jobs list inside RecessedWell
            RecessedWell {
                visible: !!(root.attosJobsService && root.attosJobsService.count > 0)
                width: parent.width
                height: Math.min(336, jobsCol.implicitHeight + 16)
                fillColor: Theme.flintWell

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentHeight: jobsCol.implicitHeight
                    clip: true
                    boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                    boundsMovement: Flickable.FollowBoundsBehavior
                    flickDeceleration: Theme.flickDeceleration
                    maximumFlickVelocity: Theme.flickMaxVelocity
                    rebound: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.elasticReboundMs
                            easing.type: Easing.OutQuint
                        }
                    }

                    Column {
                        id: jobsCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.attosJobsService ? root.attosJobsService.items : []

                            ChamferSurface {
                                id: rowRect
                                required property var modelData
                                readonly property string key: "stop:" + modelData.id
                                readonly property bool confirming: root.confirmKey === key

                                width: jobsCol.width
                                height: Math.max(54, metaCol.implicitHeight + 20)
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: Theme.flintPlate
                                borderColor: rowRect.confirming ? Theme.dangerOxide : Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 12

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6
                                        height: 6
                                        radius: 0
                                        color: Theme.sparkAmber
                                    }

                                    Column {
                                        id: metaCol
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 28 - stopBtn.width - 24
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            text: rowRect.modelData.title
                                            color: Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(13)
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            width: parent.width
                                            text: rowRect.modelData.subtitle
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.px(11)
                                            font.features: ({ "tnum": 1 })
                                            elide: Text.ElideRight
                                        }
                                    }

                                    ChamferSurface {
                                        id: stopBtn
                                        visible: rowRect.modelData.stoppable
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: Profile.isTablet ? 44 : 34
                                        width: rowRect.confirming ? (stopLbl.implicitWidth + 22) : (Profile.isTablet ? 44 : 34)
                                        chamferTL: false
                                        chamferTR: true
                                        chamferBL: false
                                        chamferBR: false
                                        chamferSize: Theme.chamferSm
                                        fillColor: rowRect.confirming
                                            ? Theme.dangerFill
                                            : (stopArea.pressed
                                                ? Theme.surfacePress
                                                : ((!Profile.isTablet && stopArea.containsMouse) ? Theme.surfaceHigh : Theme.flintWell))
                                        borderColor: stopBtn.activeFocus
                                            ? Theme.sparkAmber
                                            : (rowRect.confirming ? Theme.dangerFill : Theme.hairlineOuter)
                                        borderWidth: stopBtn.activeFocus ? 2 : Theme.borderWidth
                                        activeFocusOnTab: rowRect.modelData.stoppable
                                        Accessible.role: Accessible.Button
                                        Accessible.name: rowRect.confirming ? "停止を確定" : "ジョブを停止"

                                        Keys.onReturnPressed: function(event) {
                                            if (!root.attosJobsService) return;
                                            root._requestConfirmed(rowRect.key, function() {
                                                root.attosJobsService.stopJob(rowRect.modelData.id);
                                            });
                                            event.accepted = true;
                                        }
                                        Keys.onEnterPressed: function(event) {
                                            if (!root.attosJobsService) return;
                                            root._requestConfirmed(rowRect.key, function() {
                                                root.attosJobsService.stopJob(rowRect.modelData.id);
                                            });
                                            event.accepted = true;
                                        }
                                        Keys.onSpacePressed: function(event) {
                                            if (!root.attosJobsService) return;
                                            root._requestConfirmed(rowRect.key, function() {
                                                root.attosJobsService.stopJob(rowRect.modelData.id);
                                            });
                                            event.accepted = true;
                                        }

                                        Text {
                                            id: stopLbl
                                            anchors.centerIn: parent
                                            text: rowRect.confirming ? "停止" : "✕"
                                            color: rowRect.confirming ? Theme.dangerFg : Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: rowRect.confirming ? Theme.px(12) : 13
                                            font.weight: Font.Medium
                                        }

                                        MouseArea {
                                            id: stopArea
                                            anchors.fill: parent
                                            hoverEnabled: !Profile.isTablet
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!root.attosJobsService) return;
                                                root._requestConfirmed(rowRect.key, function() {
                                                    root.attosJobsService.stopJob(rowRect.modelData.id);
                                                });
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
