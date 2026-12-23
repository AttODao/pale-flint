// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"
import "../components"

// Centered high-contrast Architectural Mineral Polkit authentication modal backed by PolkitService.
OverlayPanelWindow {
    id: root

    property var polkitService: null
    property var oskAutoService: null
    property bool showSecret: false

    readonly property bool isActive: !!(polkitService && polkitService.isActive)
    active: isActive
    panelNamespace: "pale-flint-polkit"
    onDismissRequested: dialogContent.cancel()

    function _syncOskFocus() {
        if (root.oskAutoService) {
            dialogContent._syncOskFocus();
        }
    }

    onVisibleChanged: {
        if (visible) {
            dialogContent.resetState();
        } else {
            root.showSecret = false;
            dialogContent.showSecret = false;
            dialogContent.inputText = "";
            if (root.oskAutoService) {
                root.oskAutoService.setShellInputFocused(false, "polkit", null);
            }
        }
    }

    PolkitDialogContent {
        id: dialogContent
        objectName: "polkitDialogContent"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: (Profile.isTablet && dialogContent.passwordFocused) ? -Math.round(parent.height * 0.18) : 0
        width: Math.min(parent.width - 32, Profile.isTablet ? 420 : 380)
        polkitService: root.polkitService
        oskAutoService: root.oskAutoService
        active: root.active
        showSecret: root.showSecret
        onShowSecretChanged: {
            if (root.showSecret !== showSecret) {
                root.showSecret = showSecret;
            }
        }
    }
}
