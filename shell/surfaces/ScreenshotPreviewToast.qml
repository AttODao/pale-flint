pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"
import "../core/ScreenshotPreviewModel.js" as Model

// Floating monochrome screenshot preview toast with live thumbnail and
// 44px touch action buttons (Copy, Annotate, Delete, Dismiss).
PanelWindow {
    id: root

    property var screenshotService: null

    property var _previewState: Model.createState()
    property real _dragStartX: 0
    property real _dragOffsetX: 0

    readonly property bool previewEnabled: !Config.integrations || !Config.integrations.screenshot || Config.integrations.screenshot.previewToast !== false
    readonly property int autoHideMs: (Config.integrations && Config.integrations.screenshot && typeof Config.integrations.screenshot.previewAutoHideMs === "number")
        ? Config.integrations.screenshot.previewAutoHideMs
        : Model.DEFAULT_AUTO_HIDE_MS
    readonly property bool isVisible: !!(_previewState && _previewState.visible && _previewState.path)
    readonly property string imagePath: _previewState ? String(_previewState.path || "") : ""
    readonly property string captureMode: _previewState ? String(_previewState.mode || "region") : "region"

    visible: isVisible

    anchors {
        bottom: true
        left: Profile.isTablet
        right: !Profile.isTablet
    }
    margins.bottom: Model.computeToastMarginBottom(Profile.navBarHeight, 16)
    margins.left: Profile.isTablet ? 16 : 0
    margins.right: !Profile.isTablet ? 16 : 0
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-screenshot-preview"
    color: "transparent"

    implicitWidth: 272
    implicitHeight: cardCol.implicitHeight + 24

    function show(path, mode) {
        if (!previewEnabled) return;
        _dragOffsetX = 0;
        _previewState = Model.showPreview(_previewState, path, mode, Date.now(), autoHideMs);
    }

    function dismiss() {
        _dragOffsetX = 0;
        _previewState = Model.dismissPreview(_previewState);
    }

    function setPaused(paused) {
        _previewState = Model.pauseAutoHide(_previewState, paused, Date.now());
    }

    Connections {
        target: root.screenshotService
        function onScreenshotSaved(path, mode) {
            root.show(path, mode);
        }
    }

    Timer {
        interval: 250
        running: root.isVisible
        repeat: true
        onTriggered: {
            if (Model.shouldAutoHide(root._previewState, Date.now())) {
                root.dismiss();
            }
        }
    }

    Surface {
        id: card
        anchors.fill: parent
        radius: 18
        elevation: "panel"
        opacity: root.isVisible ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }

        transform: Translate {
            x: root._dragOffsetX
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            hoverEnabled: !Profile.isTablet
            onEntered: {
                if (!Profile.isTablet) root.setPaused(true);
            }
            onExited: {
                if (!Profile.isTablet) root.setPaused(false);
            }
            onPressed: function(mouse) {
                root._dragStartX = mouse.x;
                root.setPaused(true);
            }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    root._dragOffsetX = mouse.x - root._dragStartX;
                }
            }
            onReleased: function() {
                if (Math.abs(root._dragOffsetX) > 72) {
                    root.dismiss();
                } else {
                    root._dragOffsetX = 0;
                    root.setPaused(false);
                }
            }
            onCanceled: {
                root._dragOffsetX = 0;
                root.setPaused(false);
            }
        }

        Column {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            // Live thumbnail + mode badge
            Rectangle {
                width: parent.width
                height: 138
                radius: 12
                color: Theme.surfaceTonal
                border.width: 1
                border.color: Theme.hairline
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.imagePath ? ("file://" + root.imagePath) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 8
                    height: 22
                    width: badgeLabel.implicitWidth + 14
                    radius: 11
                    color: Theme.accent

                    Text {
                        id: badgeLabel
                        anchors.centerIn: parent
                        text: root.captureMode.toUpperCase()
                        color: Theme.accentFg
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }
            }

            // 44px touch action row: Copy, Annotate, Delete, Dismiss
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                IconButton {
                    iconText: "󰆏"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Copy screenshot"
                    onClicked: {
                        if (root.screenshotService) {
                            root.screenshotService.copyImage(root.imagePath);
                        }
                    }
                }

                IconButton {
                    iconText: "󰏫"
                    variant: "accent"
                    buttonSize: 44
                    accessibleLabel: "Annotate screenshot"
                    onClicked: {
                        if (root.screenshotService) {
                            root.screenshotService.annotateExisting(root.imagePath);
                        }
                        root.dismiss();
                    }
                }

                IconButton {
                    iconText: "󰆴"
                    variant: "tonal"
                    buttonSize: 44
                    accessibleLabel: "Delete screenshot"
                    onClicked: {
                        if (root.screenshotService) {
                            root.screenshotService.deleteScreenshot(root.imagePath);
                        }
                        root.dismiss();
                    }
                }

                IconButton {
                    iconText: "󰅖"
                    variant: "ghost"
                    buttonSize: 44
                    accessibleLabel: "Dismiss preview"
                    onClicked: root.dismiss()
                }
            }
        }
    }
}
