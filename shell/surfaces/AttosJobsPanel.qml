pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/AttosJobsModel.js" as AttosJobsModel
import "../components"

// attos-jobs & shutdown-hold modal panel matching pale-flint-v2.html:
// - Red shutdown-hold banner with countdown and two-step "全停止" confirmation
// - Per-job rows with two-step stop confirmation
// - Pause / Resume toggle with two-step confirmation
PanelWindow {
    id: root

    property var attosJobsService: null
    property bool active: false
    property string confirmKey: "" // "", "stop-all", "pause-toggle", or "stop:<id>"

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-attos-jobs"
    color: "transparent"

    function open() {
        confirmKey = "";
        if (attosJobsService) attosJobsService.pollNow();
        active = true;
    }

    function close() {
        confirmKey = "";
        active = false;
    }

    function toggle() {
        if (active) close();
        else open();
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

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.close()

        Surface {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 540)
            height: Math.min(parent.height - 80 - Profile.navBarHeight, contentCol.implicitHeight + 40)
            radius: 24
            elevation: "panel"

            Column {
                id: contentCol
                anchors.fill: parent
                anchors.margins: 20
                spacing: 14

                // Header
                Item {
                    width: parent.width
                    height: 36

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: "▣"
                            color: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                                ? Theme.danger
                                : Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "attos-jobs" + (root.attosJobsService && root.attosJobsService.host ? (" (" + root.attosJobsService.host + ")") : "")
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        // Pause / Resume two-step button
                        Rectangle {
                            id: pauseBtn
                            readonly property bool isPaused: !!(root.attosJobsService && root.attosJobsService.paused)
                            readonly property bool confirming: root.confirmKey === "pause-toggle"
                            height: 34
                            width: confirming ? (pauseLbl.implicitWidth + 24) : 34
                            radius: 17
                            color: confirming ? Theme.accent : (pauseArea.pressed ? Theme.surfacePress : Theme.surfaceTonal)

                            Text {
                                id: pauseLbl
                                anchors.centerIn: parent
                                text: pauseBtn.confirming
                                    ? (pauseBtn.isPaused ? "Confirm Resume" : "Confirm Pause")
                                    : (pauseBtn.isPaused ? "▶" : "⏸")
                                color: pauseBtn.confirming ? Theme.accentFg : Theme.ink
                                font.family: Theme.fontSans
                                font.pixelSize: pauseBtn.confirming ? 12 : 14
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: pauseArea
                                anchors.fill: parent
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
                            buttonSize: 34
                            onClicked: root.close()
                        }
                    }
                }

                // Red shutdown-hold banner
                Rectangle {
                    visible: !!(root.attosJobsService && root.attosJobsService.preparingForShutdown)
                    width: parent.width
                    height: 46
                    radius: 14
                    color: Theme.dangerBg

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            const sec = root.attosJobsService ? root.attosJobsService.shutdownCountdownSec : 0;
                            return sec > 0
                                ? ("電源オフ待機中 · " + AttosJobsModel.formatDuration(sec))
                                : "電源オフ待機中 (shutdown-hold)";
                        }
                        color: Theme.danger
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        id: stopAllBtn
                        readonly property bool confirming: root.confirmKey === "stop-all"
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        height: 30
                        width: stopAllLbl.implicitWidth + 24
                        radius: 15
                        color: confirming ? Theme.danger : Theme.accent

                        Text {
                            id: stopAllLbl
                            anchors.centerIn: parent
                            text: stopAllBtn.confirming ? "本当に全停止" : "全停止"
                            color: Theme.accentFg
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (!root.attosJobsService) return;
                                root._requestConfirmed("stop-all", function() {
                                    root.attosJobsService.stopAll();
                                });
                            }
                        }
                    }
                }

                // Empty state
                Text {
                    visible: !root.attosJobsService || root.attosJobsService.count === 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 12
                    bottomPadding: 12
                    text: "実行中のジョブはありません"
                    color: Theme.inkMuted
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                }

                // Running jobs list
                Flickable {
                    visible: !!(root.attosJobsService && root.attosJobsService.count > 0)
                    width: parent.width
                    height: Math.min(320, jobsCol.implicitHeight)
                    contentHeight: jobsCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: jobsCol
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.attosJobsService ? root.attosJobsService.items : []

                            Rectangle {
                                id: rowRect
                                required property var modelData
                                readonly property string key: "stop:" + modelData.id
                                readonly property bool confirming: root.confirmKey === key

                                width: jobsCol.width
                                height: Math.max(54, metaCol.implicitHeight + 22)
                                radius: 14
                                color: Theme.surfaceTonal

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 10
                                    spacing: 12

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: rowRect.modelData.kind === "session" ? "▸" : "⌘"
                                        color: Theme.inkMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: 15
                                    }

                                    Column {
                                        id: metaCol
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 36 - stopBtn.width - 24
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            text: rowRect.modelData.title
                                            color: Theme.inkHi
                                            font.family: Theme.fontSans
                                            font.pixelSize: 13.5
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            width: parent.width
                                            text: rowRect.modelData.subtitle
                                            color: Theme.inkMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        id: stopBtn
                                        visible: rowRect.modelData.stoppable
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 34
                                        width: rowRect.confirming ? (stopLbl.implicitWidth + 22) : 34
                                        radius: 17
                                        color: rowRect.confirming ? Theme.danger : (stopArea.pressed ? Theme.surfacePress : Theme.surfaceHigh)

                                        Text {
                                            id: stopLbl
                                            anchors.centerIn: parent
                                            text: rowRect.confirming ? "停止" : "✕"
                                            color: rowRect.confirming ? Theme.accentFg : Theme.ink
                                            font.family: Theme.fontSans
                                            font.pixelSize: rowRect.confirming ? 12 : 13
                                            font.weight: Font.Medium
                                        }

                                        MouseArea {
                                            id: stopArea
                                            anchors.fill: parent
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
