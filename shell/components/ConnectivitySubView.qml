pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel

// In-card drill-down sub-view container shared by ControlCenter and QuickSettingsShade.
// Structure: sticky top back header -> pinned body (WPA password input stays pinned at top
// above the futaba OSK zone) with a single non-nested Flickable -> sticky "設定で開く ›" footer.
Item {
    id: root

    property string activeSubView: "" // "" | "wifi" | "bluetooth" | "audio" | "tailscale"
    property var networkService: null
    property var bluetoothService: null
    property var audioService: null
    property var brightnessService: null
    property var tailscaleService: null
    property var oskAutoService: null

    signal backRequested()
    signal openSettingsPageRequested(string pageId)

    readonly property bool isOpen: activeSubView.length > 0
    readonly property int headerHeight: Profile.isTablet ? 48 : 36
    readonly property int footerHeight: Profile.isTablet ? 48 : 40
    readonly property string titleText: {
        if (activeSubView === "wifi") return "Wi-Fi";
        if (activeSubView === "bluetooth") return "Bluetooth";
        if (activeSubView === "audio") return "オーディオ";
        if (activeSubView === "tailscale") return "Tailscale";
        return "";
    }
    readonly property bool hasHeaderAction: activeSubView === "wifi" || activeSubView === "bluetooth" || activeSubView === "tailscale"
    readonly property string headerActionLabel: {
        if (activeSubView === "wifi") {
            return (networkService && networkService.scanning) ? "スキャン中..." : "スキャン";
        }
        if (activeSubView === "bluetooth") {
            return (bluetoothService && bluetoothService.discovering) ? "停止" : "スキャン";
        }
        if (activeSubView === "tailscale") {
            return (tailscaleService && (tailscaleService.refreshing || tailscaleService.busy)) ? "更新中..." : "更新";
        }
        return "";
    }
    readonly property bool headerActionActive: activeSubView === "bluetooth" && !!(bluetoothService && bluetoothService.discovering)
    readonly property int preferredHeight: {
        let bodyH = 260;
        if (activeSubView === "wifi") bodyH = wifiView.implicitHeight;
        else if (activeSubView === "bluetooth") bodyH = btView.implicitHeight;
        else if (activeSubView === "tailscale") bodyH = tsView.implicitHeight;
        else if (activeSubView === "audio") bodyH = Math.min(480, audioContent.implicitHeight + 8);
        return headerHeight + footerHeight + 24 + Math.max(200, bodyH);
    }

    implicitHeight: preferredHeight

    Keys.onEscapePressed: function(event) {
        if (root.isOpen) {
            root.backRequested();
            event.accepted = true;
        }
    }

    // Sticky top header
    Item {
        id: subHeader
        objectName: "subViewHeader"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.headerHeight

        ChamferSurface {
            id: backBtn
            objectName: "subViewBackBtn"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: root.headerHeight
            width: Math.max(Profile.isTablet ? 120 : 108, backLabel.implicitWidth + 20)
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: backTap.pressed
                ? Theme.surfacePress
                : ((!Profile.isTablet && backHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
            borderColor: backBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
            borderWidth: backBtn.activeFocus ? 2 : Theme.borderWidth
            activeFocusOnTab: root.isOpen
            Accessible.role: Accessible.Button
            Accessible.name: "クイック設定に戻る"

            Keys.onReturnPressed: function(event) {
                root.backRequested();
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                root.backRequested();
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                root.backRequested();
                event.accepted = true;
            }

            Text {
                id: backLabel
                anchors.centerIn: parent
                text: "‹ クイック設定"
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.Medium
            }

            HoverHandler {
                id: backHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: backTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.backRequested()
            }
        }

        Text {
            anchors.left: backBtn.right
            anchors.leftMargin: 10
            anchors.right: root.hasHeaderAction ? actionBtn.left : parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.titleText
            color: Theme.chalkText
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(13)
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        ChamferSurface {
            id: actionBtn
            objectName: "subViewActionBtn"
            visible: root.hasHeaderAction
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: root.headerHeight
            width: Math.max(Profile.isTablet ? 76 : 60, actionLabel.implicitWidth + 20)
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: actionTap.pressed
                ? Theme.surfacePress
                : (root.headerActionActive
                    ? Theme.chalkSurface
                    : ((!Profile.isTablet && actionHover.hovered) ? Theme.surfaceHigh : Theme.flintWell))
            borderColor: actionBtn.activeFocus
                ? Theme.sparkAmber
                : (root.headerActionActive ? Theme.chalkSurface : Theme.hairlineOuter)
            borderWidth: actionBtn.activeFocus ? 2 : Theme.borderWidth
            cornerNotch: root.headerActionActive
            sparkColor: Theme.sparkAmber
            activeFocusOnTab: root.isOpen && root.hasHeaderAction
            Accessible.role: Accessible.Button
            Accessible.name: root.headerActionLabel

            Keys.onReturnPressed: function(event) {
                if (root.activeSubView === "wifi" && root.networkService) {
                    root.networkService.scan();
                } else if (root.activeSubView === "bluetooth" && root.bluetoothService) {
                    if (root.bluetoothService.discovering) root.bluetoothService.stopDiscovery();
                    else root.bluetoothService.startDiscovery();
                } else if (root.activeSubView === "tailscale" && root.tailscaleService) {
                    root.tailscaleService.refresh(true);
                }
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                if (root.activeSubView === "wifi" && root.networkService) {
                    root.networkService.scan();
                } else if (root.activeSubView === "bluetooth" && root.bluetoothService) {
                    if (root.bluetoothService.discovering) root.bluetoothService.stopDiscovery();
                    else root.bluetoothService.startDiscovery();
                } else if (root.activeSubView === "tailscale" && root.tailscaleService) {
                    root.tailscaleService.refresh(true);
                }
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                if (root.activeSubView === "wifi" && root.networkService) {
                    root.networkService.scan();
                } else if (root.activeSubView === "bluetooth" && root.bluetoothService) {
                    if (root.bluetoothService.discovering) root.bluetoothService.stopDiscovery();
                    else root.bluetoothService.startDiscovery();
                } else if (root.activeSubView === "tailscale" && root.tailscaleService) {
                    root.tailscaleService.refresh(true);
                }
                event.accepted = true;
            }

            Text {
                id: actionLabel
                anchors.centerIn: parent
                text: root.headerActionLabel
                color: root.headerActionActive ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.Medium
            }

            HoverHandler {
                id: actionHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: actionTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    if (root.activeSubView === "wifi" && root.networkService) {
                        root.networkService.scan();
                    } else if (root.activeSubView === "bluetooth" && root.bluetoothService) {
                        if (root.bluetoothService.discovering) root.bluetoothService.stopDiscovery();
                        else root.bluetoothService.startDiscovery();
                    } else if (root.activeSubView === "tailscale" && root.tailscaleService) {
                        root.tailscaleService.refresh(true);
                    }
                }
            }
        }
    }

    // Body region: each branch hosts at most ONE vertical Flickable (no nested scrolling).
    Item {
        id: bodyArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: subHeader.bottom
        anchors.topMargin: 12
        anchors.bottom: subFooter.top
        anchors.bottomMargin: 12

        WifiDrawer {
            id: wifiView
            objectName: "subViewWifi"
            anchors.fill: parent
            visible: root.activeSubView === "wifi"
            showHeader: false
            fillHeight: true
            networkService: root.networkService
            oskAutoService: root.oskAutoService
        }

        BluetoothDrawer {
            id: btView
            objectName: "subViewBluetooth"
            anchors.fill: parent
            visible: root.activeSubView === "bluetooth"
            showHeader: false
            fillHeight: true
            bluetoothService: root.bluetoothService
        }

        TailscaleDrawer {
            id: tsView
            objectName: "subViewTailscale"
            anchors.fill: parent
            visible: root.activeSubView === "tailscale"
            fillHeight: true
            tailscaleService: root.tailscaleService
        }

        Flickable {
            id: audioFlick
            objectName: "subViewAudio"
            anchors.fill: parent
            visible: root.activeSubView === "audio"
            contentHeight: audioContent.implicitHeight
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

            QuickSlidersAndMixer {
                id: audioContent
                width: audioFlick.width
                audioService: root.audioService
                brightnessService: root.brightnessService
                showSliders: true
                showMixerToggle: false
                showAudioDetailsLink: false
                mixerExpanded: true
                sliderSpacing: 12
            }
        }
    }

    // Sticky bottom footer deep-link
    ChamferSurface {
        id: subFooter
        objectName: "subViewOpenSettingsBtn"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.footerHeight
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: footerTap.pressed
            ? Theme.surfacePress
            : ((!Profile.isTablet && footerHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
        borderColor: subFooter.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
        borderWidth: subFooter.activeFocus ? 2 : Theme.borderWidth
        activeFocusOnTab: root.isOpen
        Accessible.role: Accessible.Button
        Accessible.name: "設定で開く"

        Keys.onReturnPressed: function(event) {
            const page = QuickSettingsLayoutModel.settingsPageForSubView(root.activeSubView);
            root.openSettingsPageRequested(page);
            event.accepted = true;
        }
        Keys.onEnterPressed: function(event) {
            const page = QuickSettingsLayoutModel.settingsPageForSubView(root.activeSubView);
            root.openSettingsPageRequested(page);
            event.accepted = true;
        }
        Keys.onSpacePressed: function(event) {
            const page = QuickSettingsLayoutModel.settingsPageForSubView(root.activeSubView);
            root.openSettingsPageRequested(page);
            event.accepted = true;
        }

        Row {
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰒓"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 14
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "設定で開く ›"
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.Medium
            }
        }

        HoverHandler {
            id: footerHover
            enabled: !Profile.isTablet
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: footerTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                const page = QuickSettingsLayoutModel.settingsPageForSubView(root.activeSubView);
                root.openSettingsPageRequested(page);
            }
        }
    }
}
