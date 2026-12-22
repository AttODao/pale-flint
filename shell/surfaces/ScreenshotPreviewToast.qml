pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"
import "../core/ScreenshotPreviewModel.js" as Model

// Floating Architectural Mineral screenshot preview toast with chamfered thumbnail frame
// and 44px touch action buttons (Copy, Annotate, Delete, Dismiss).
PanelWindow {
    id: root

    property var screenshotService: null

    property var _previewState: Model.createState()
    property real _dragStartX: 0
    property real _dragOffsetX: 0

    property bool confirmDelete: false
    property bool copiedFeedback: false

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

    implicitWidth: Math.max(272, actionRow.implicitWidth + 24)
    implicitHeight: cardCol.implicitHeight + 24

    function show(path, mode) {
        if (!previewEnabled) return;
        _dragOffsetX = 0;
        confirmDelete = false;
        confirmDeleteTimer.stop();
        copiedFeedback = false;
        copiedFeedbackTimer.stop();
        _previewState = Model.showPreview(_previewState, path, mode, Date.now(), autoHideMs);
    }

    function dismiss() {
        _dragOffsetX = 0;
        confirmDelete = false;
        confirmDeleteTimer.stop();
        copiedFeedback = false;
        copiedFeedbackTimer.stop();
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
        function onScreenshotActionCompleted(action, ok) {
            if (action === "copy" && ok) {
                root.copiedFeedback = true;
                copiedFeedbackTimer.restart();
            }
        }
    }

    Timer {
        id: copiedFeedbackTimer
        interval: 1500
        repeat: false
        onTriggered: root.copiedFeedback = false
    }

    Timer {
        id: confirmDeleteTimer
        interval: 3000
        repeat: false
        onTriggered: {
            root.confirmDelete = false;
            if (root.isVisible) {
                root.setPaused(false);
            }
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

    ChamferSurface {
        id: card
        anchors.fill: parent
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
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

            // Live thumbnail + chamfered InlayBadge mode tag
            Rectangle {
                width: parent.width
                height: 138
                radius: 0
                color: Theme.flintWell
                border.width: Theme.borderWidth
                border.color: Theme.hairlineOuter
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.imagePath ? ("file://" + root.imagePath) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }

                InlayBadge {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 8
                    text: root.captureMode
                    active: true
                    showCornerNotch: true
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(10)
                    horizontalPadding: 8
                    verticalPadding: 3
                }
            }

            // 44px touch action row: Copy, Annotate, Delete, Dismiss
            Row {
                id: actionRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                IconButton {
                    objectName: "screenshotCopyBtn"
                    iconText: root.copiedFeedback ? "󰄬" : "󰆏"
                    variant: "tonal"
                    active: root.copiedFeedback
                    radius: Theme.chamferSm
                    buttonSize: 44
                    accessibleLabel: root.copiedFeedback ? "コピーしました" : "スクリーンショットをコピー"
                    onClicked: {
                        if (root.screenshotService) {
                            root.screenshotService.copyImage(root.imagePath);
                        }
                    }
                }

                IconButton {
                    iconText: "󰏫"
                    variant: "accent"
                    radius: Theme.chamferSm
                    buttonSize: 44
                    accessibleLabel: "スクリーンショットに注釈"
                    onClicked: {
                        if (root.screenshotService) {
                            root.screenshotService.annotateExisting(root.imagePath);
                        }
                        root.dismiss();
                    }
                }

                IconButton {
                    objectName: "screenshotDeleteBtn"
                    iconText: "󰆴"
                    variant: root.confirmDelete ? "dangerConfirm" : "danger"
                    confirmLabel: "削除"
                    radius: Theme.chamferSm
                    buttonSize: 44
                    accessibleLabel: root.confirmDelete ? "削除を確定" : "スクリーンショットを削除"
                    onClicked: {
                        if (!root.confirmDelete) {
                            root.confirmDelete = true;
                            root.setPaused(true);
                            confirmDeleteTimer.restart();
                        } else {
                            root.confirmDelete = false;
                            confirmDeleteTimer.stop();
                            if (root.screenshotService) {
                                root.screenshotService.deleteScreenshot(root.imagePath);
                            }
                            root.dismiss();
                        }
                    }
                }

                IconButton {
                    iconText: "󰅖"
                    variant: "ghost"
                    radius: Theme.chamferSm
                    buttonSize: 44
                    accessibleLabel: "プレビューを閉じる"
                    onClicked: root.dismiss()
                }
            }
        }
    }
}
