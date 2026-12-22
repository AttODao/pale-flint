pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../components"
import "../core/AppLaunchFeedbackModel.js" as Model

// Inner content of AppLaunchOverlay, decoupled from PanelWindow/WlrLayershell
// so qmltestrunner can verify launch display, tap dismiss, timeout, and toplevelOpened.
Item {
    id: root

    property var launchState: Model.createInitialState()
    property int timeoutMs: Model.DEFAULT_TIMEOUT_MS

    readonly property bool active: !!(launchState && launchState.active)
    readonly property string appId: launchState ? String(launchState.appId || "") : ""
    readonly property string appName: launchState ? String(launchState.appName || "") : ""
    readonly property string iconSource: launchState ? String(launchState.iconSource || "") : ""
    readonly property bool isAndroid: !!(launchState && launchState.isAndroid)
    readonly property string subtitle: launchState ? String(launchState.subtitle || "起動中...") : "起動中..."

    implicitWidth: 280
    implicitHeight: 74

    function showLaunch(appInfo) {
        const next = Model.startLaunch(launchState, appInfo);
        launchState = next;
        if (next.active) {
            safetyTimer.expectedGeneration = next.generation;
            safetyTimer.restart();
        }
    }

    function dismiss() {
        launchState = Model.dismiss(launchState);
        safetyTimer.stop();
    }

    function handleToplevelOpened(toplevel) {
        const next = Model.handleToplevelOpened(launchState, toplevel);
        launchState = next;
        if (!next.active) {
            safetyTimer.stop();
        }
    }

    Timer {
        id: safetyTimer
        property int expectedGeneration: 0
        interval: root.timeoutMs
        repeat: false
        onTriggered: {
            root.launchState = Model.handleTimeout(root.launchState, expectedGeneration);
        }
    }

    ChamferSurface {
        id: pill
        objectName: "appLaunchPill"
        anchors.fill: parent
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }

        TapHandler {
            id: dismissTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.dismiss()
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                appId: root.appId
                label: root.appName
                iconSource: root.iconSource
                isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && root.isAndroid
                iconSize: 40
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(80, parent.width - 52)
                spacing: 4

                Text {
                    objectName: "appLaunchNameText"
                    width: parent.width
                    text: root.appName
                    color: Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(14)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    objectName: "appLaunchSubtitleText"
                    width: parent.width
                    text: root.subtitle
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.letterSpacing: 0.4
                    elide: Text.ElideRight
                }

                RecessedWell {
                    id: progressTrack
                    width: parent.width
                    height: 4
                    fillColor: Theme.flintWell
                    clip: true

                    Rectangle {
                        id: progressIndicator
                        objectName: "appLaunchProgressBar"
                        width: Math.max(24, Math.round(progressTrack.width * 0.36))
                        height: progressTrack.height
                        radius: 0
                        color: Theme.sparkAmber
                        x: Theme.reducedMotion
                            ? Math.round((progressTrack.width - width) / 2)
                            : -width

                        SequentialAnimation on x {
                            id: progressAnim
                            objectName: "appLaunchProgressAnim"
                            running: root.active && !Theme.reducedMotion
                            loops: Animation.Infinite

                            NumberAnimation {
                                from: -progressIndicator.width
                                to: progressTrack.width
                                duration: 1100
                                easing.type: Easing.InOutCubic
                            }
                            PauseAnimation {
                                duration: 160
                            }
                        }
                    }
                }
            }
        }
    }
}
