pragma ComponentBehavior: Bound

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

    Surface {
        id: pill
        objectName: "appLaunchPill"
        anchors.fill: parent
        radius: Theme.radiusLg
        elevation: "high"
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
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    objectName: "appLaunchSubtitleText"
                    width: parent.width
                    text: root.subtitle
                    color: Theme.inkMuted
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: progressTrack
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.trackBg
                    clip: true

                    Rectangle {
                        id: progressIndicator
                        objectName: "appLaunchProgressBar"
                        width: Math.max(24, Math.round(progressTrack.width * 0.36))
                        height: progressTrack.height
                        radius: 2
                        color: Theme.accent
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
