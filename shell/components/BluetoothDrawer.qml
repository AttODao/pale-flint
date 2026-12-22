pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/BluetoothDeviceModel.js" as BluetoothDeviceModel

// Touch-friendly inline Bluetooth drawer shared by QuickSettingsShade and ControlCenter.
// Uses Qt6 TapHandler (ReleaseWithinBounds) with >=48px touch targets on tablet.
Surface {
    id: root

    property var bluetoothService: null
    property bool showHeader: true
    property bool fillHeight: false
    property int listMaxHeight: Profile.isTablet ? 260 : 220
    property string _confirmForgetKey: ""

    signal scanToggled(bool discovering)
    signal pairConnectRequested(var device)
    signal disconnectRequested(var device)
    signal forgetRequested(var device)

    Timer {
        id: confirmForgetTimer
        interval: 3000
        repeat: false
        onTriggered: root._confirmForgetKey = ""
    }

    onVisibleChanged: {
        if (!visible) {
            root._confirmForgetKey = "";
            confirmForgetTimer.stop();
        }
    }

    function _requestForget(device, key) {
        const k = String(key || "");
        if (!k) return;
        if (root._confirmForgetKey === k) {
            root._confirmForgetKey = "";
            confirmForgetTimer.stop();
            if (root.bluetoothService) {
                root.bluetoothService.forgetDevice(device);
            }
            root.forgetRequested(device);
        } else {
            root._confirmForgetKey = k;
            confirmForgetTimer.restart();
        }
    }

    readonly property var devices: BluetoothDeviceModel.toList(
        bluetoothService ? bluetoothService.devices : null
    )
    readonly property int hiddenUnnamedCount: (bluetoothService && typeof bluetoothService.hiddenUnnamedCount === "number")
        ? Math.max(0, Math.round(bluetoothService.hiddenUnnamedCount))
        : 0
    readonly property bool showUnnamedDevices: !!(bluetoothService && bluetoothService.showUnnamedDevices)
    readonly property bool discovering: !!(bluetoothService && bluetoothService.discovering)
    readonly property string busyAddress: (bluetoothService && bluetoothService.busyAddress)
        ? String(bluetoothService.busyAddress)
        : ""
    readonly property string errorText: (bluetoothService && bluetoothService.lastError)
        ? String(bluetoothService.lastError)
        : ""
    readonly property int rowHeight: Profile.isTablet ? 48 : 38

    elevation: "tonal"
    radius: Theme.chamferMd
    clip: true
    implicitHeight: topFixedCol.implicitHeight
        + (topFixedCol.implicitHeight > 0 ? 8 : 0)
        + Math.min(root.listMaxHeight, btListCol.implicitHeight)
        + (root.devices.length === 0 ? (emptyText.implicitHeight + 8) : 0)
        + (unnamedWrap.visible ? (unnamedWrap.implicitHeight + 8) : 0)
        + 20

    function _handleDeviceTap(dev) {
        if (!dev) return;
        if (dev.connected) {
            if (root.bluetoothService) {
                root.bluetoothService.disconnectDevice(dev);
            }
            root.disconnectRequested(dev);
        } else if (dev.paired) {
            if (root.bluetoothService) {
                root.bluetoothService.connectDevice(dev);
            }
            root.pairConnectRequested(dev);
        } else {
            if (root.bluetoothService) {
                root.bluetoothService.pairAndConnect(dev);
            }
            root.pairConnectRequested(dev);
        }
    }

    Item {
        id: drawerCol
        anchors.fill: parent
        anchors.margins: 10

        Column {
            id: topFixedCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8

            // Header + Scan/Stop button
            Item {
                visible: root.showHeader
                width: parent.width
                height: Profile.isTablet ? 48 : 36

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: "BLUETOOTH"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                }

                ChamferSurface {
                    id: scanBtn
                    objectName: "btScanBtn"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 48 : 30
                    width: Math.min(Math.max(48, parent.width - 90), Math.max(Profile.isTablet ? 88 : 64, scanLabel.implicitWidth + 24))
                    clip: true
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: scanTap.pressed
                        ? Theme.surfacePress
                        : (root.discovering ? Theme.chalkSurface : Theme.flintWell)
                    borderColor: root.discovering ? Theme.chalkSurface : Theme.hairlineOuter
                    borderWidth: Theme.borderWidth
                    cornerNotch: root.discovering
                    sparkColor: Theme.sparkAmber

                    Text {
                        id: scanLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, Math.max(0, parent.width - 12))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.discovering ? "停止" : "スキャン"
                        color: root.discovering ? Theme.inkOnChalk : Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Medium
                    }

                    TapHandler {
                        id: scanTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            const next = !root.discovering;
                            if (root.bluetoothService) {
                                if (next) root.bluetoothService.startDiscovery();
                                else root.bluetoothService.stopDiscovery();
                            }
                            root.scanToggled(next);
                        }
                    }
                }
            }

            Text {
                visible: root.errorText.length > 0
                width: parent.width
                text: root.errorText
                color: Theme.danger
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                wrapMode: Text.WordWrap
            }

            Text {
                visible: root.busyAddress.length > 0 && root.errorText.length === 0
                width: parent.width
                text: "処理中: " + root.busyAddress
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                elide: Text.ElideRight
            }
        }

        // Scrollable device list (single Flickable in sub-view mode)
        Flickable {
            id: btFlick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topFixedCol.bottom
            anchors.topMargin: topFixedCol.height > 0 ? 8 : 0
            height: root.devices.length === 0
                ? 0
                : (root.fillHeight
                    ? Math.max(48, parent.height - (topFixedCol.height + (topFixedCol.height > 0 ? 8 : 0)) - (unnamedWrap.visible ? (unnamedWrap.height + 8) : 0))
                    : Math.min(root.listMaxHeight, btListCol.implicitHeight))
            contentHeight: btListCol.implicitHeight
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
                id: btListCol
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.devices

                    delegate: ChamferSurface {
                        id: btCard
                        required property var modelData
                        required property int index

                        readonly property string devName: String(modelData.name || modelData.deviceName || modelData.address || "Unknown")
                        readonly property string devIcon: BluetoothDeviceModel.deviceIcon(modelData)
                        readonly property bool isConnected: !!modelData.connected
                        readonly property bool isPaired: !!modelData.paired
                        readonly property string badgeText: isConnected ? "接続済み" : (isPaired ? "ペア済み" : "未ペア")

                        width: btListCol.width
                        height: root.rowHeight
                        clip: true
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: btCard.isConnected
                            ? Theme.chalkSurface
                            : (devTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && devHover.hovered) ? Theme.surfaceHigh : Theme.flintWell))
                        borderColor: btCard.isConnected ? Theme.chalkSurface : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        cornerNotch: btCard.isConnected
                        sparkColor: Theme.sparkAmber

                        Item {
                            id: devHit
                            objectName: "btRow_" + btCard.index
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: (btCard.isPaired || btCard.isConnected) ? forgetBtn.left : parent.right
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: btCard.devName + " (" + btCard.badgeText + ")"

                            Keys.onReturnPressed: function(event) {
                                root._handleDeviceTap(btCard.modelData);
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: function(event) {
                                root._handleDeviceTap(btCard.modelData);
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: function(event) {
                                root._handleDeviceTap(btCard.modelData);
                                event.accepted = true;
                            }

                            Rectangle {
                                anchors.fill: parent
                                visible: devHit.activeFocus
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.sparkAmber
                                z: 2
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: btBadge.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                clip: true
                                spacing: 8

                                Text {
                                    objectName: "btIcon_" + btCard.index
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: btCard.devIcon
                                    color: btCard.isConnected ? Theme.inkOnChalk : Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(0, parent.width - 26)
                                    text: btCard.devName
                                    color: btCard.isConnected ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(13)
                                    font.weight: btCard.isConnected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                            }

                            InlayBadge {
                                id: btBadge
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                maxWidth: Math.max(50, Math.floor(devHit.width * 0.45))
                                text: btCard.badgeText
                                uppercase: false
                                active: btCard.isConnected
                                showCornerNotch: false
                                chamferSize: Theme.chamferSm
                                fontPixelSize: Theme.px(10)
                                horizontalPadding: 6
                                verticalPadding: 2
                                activeFillColor: Theme.flintBase
                                activeTextColor: Theme.chalkSurface
                                inactiveFillColor: Theme.flintPlate
                                inactiveTextColor: Theme.flintTextMuted
                                borderColor: btCard.isConnected ? Theme.flintBase : Theme.hairlineOuter
                            }

                            HoverHandler {
                                id: devHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: devTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._handleDeviceTap(btCard.modelData)
                            }
                        }

                        Rectangle {
                            id: forgetBtn
                            readonly property string devKey: String((btCard.modelData && (btCard.modelData.address || btCard.modelData.name)) || btCard.index)
                            readonly property bool confirming: root._confirmForgetKey === devKey
                            objectName: "btForgetBtn_" + btCard.index
                            visible: btCard.isPaired || btCard.isConnected
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: confirming ? (btForgetConfirmLbl.implicitWidth + 20) : (Profile.isTablet ? 48 : 38)
                            height: parent.height
                            radius: 0
                            activeFocusOnTab: visible
                            Accessible.role: Accessible.Button
                            Accessible.name: confirming ? "ペアリング削除を確定" : "ペアリングを削除"
                            color: confirming
                                ? Theme.dangerFill
                                : (forgetTap.pressed
                                    ? Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.24)
                                    : "transparent")
                            border.width: forgetBtn.activeFocus ? 2 : 0
                            border.color: Theme.focusRing

                            Keys.onReturnPressed: function(event) { root._requestForget(btCard.modelData, forgetBtn.devKey); event.accepted = true; }
                            Keys.onEnterPressed: function(event) { root._requestForget(btCard.modelData, forgetBtn.devKey); event.accepted = true; }
                            Keys.onSpacePressed: function(event) { root._requestForget(btCard.modelData, forgetBtn.devKey); event.accepted = true; }

                            Text {
                                visible: !forgetBtn.confirming
                                anchors.centerIn: parent
                                text: "󰆴"
                                color: btCard.isConnected ? Theme.dangerFill : Theme.dangerOxide
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                id: btForgetConfirmLbl
                                visible: forgetBtn.confirming
                                anchors.centerIn: parent
                                text: "削除を確定"
                                color: Theme.dangerFg
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.Bold
                            }

                            TapHandler {
                                id: forgetTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._requestForget(btCard.modelData, forgetBtn.devKey)
                            }
                        }
                    }
                }
            }
        }

        Text {
            id: emptyText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: btFlick.bottom
            anchors.topMargin: 8
            visible: root.devices.length === 0
            text: root.discovering ? "デバイスを検索中..." : "Bluetooth デバイスが見つかりません"
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }

        Item {
            id: unnamedWrap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: root.devices.length === 0 ? emptyText.bottom : btFlick.bottom
            anchors.topMargin: 8
            visible: !!root.bluetoothService && (root.hiddenUnnamedCount > 0 || root.showUnnamedDevices)
            implicitHeight: unnamedToggleBtn.height
            height: unnamedToggleBtn.height

            ChamferSurface {
                id: unnamedToggleBtn
                objectName: "btToggleUnnamedBtn"
                anchors.left: parent.left
                height: Profile.isTablet ? 48 : 30
                width: Math.min(parent.width, unnamedToggleLabel.implicitWidth + 24)
                clip: true
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: unnamedToggleTap.pressed
                    ? Theme.surfacePress
                    : (root.showUnnamedDevices
                        ? Theme.surfaceHigh
                        : ((!Profile.isTablet && unnamedToggleHover.hovered) ? Theme.surfaceHigh : Theme.flintWell))
                borderColor: unnamedToggleBtn.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                borderWidth: unnamedToggleBtn.activeFocus ? 2 : Theme.borderWidth
                activeFocusOnTab: unnamedWrap.visible
                Accessible.role: Accessible.Button
                Accessible.name: root.showUnnamedDevices ? "名前なしを隠す" : "名前なしを表示"

                Keys.onReturnPressed: function(event) {
                    if (root.bluetoothService) {
                        root.bluetoothService.showUnnamedDevices = !root.bluetoothService.showUnnamedDevices;
                    }
                    event.accepted = true;
                }
                Keys.onEnterPressed: function(event) {
                    if (root.bluetoothService) {
                        root.bluetoothService.showUnnamedDevices = !root.bluetoothService.showUnnamedDevices;
                    }
                    event.accepted = true;
                }
                Keys.onSpacePressed: function(event) {
                    if (root.bluetoothService) {
                        root.bluetoothService.showUnnamedDevices = !root.bluetoothService.showUnnamedDevices;
                    }
                    event.accepted = true;
                }

                Text {
                    id: unnamedToggleLabel
                    objectName: "btToggleUnnamedLabel"
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, parent.width - 16))
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.showUnnamedDevices
                        ? "名前なしを隠す"
                        : ("名前なしを表示 (+" + root.hiddenUnnamedCount + ")")
                    color: root.showUnnamedDevices ? Theme.chalkText : Theme.flintTextMuted
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.Medium
                }

                HoverHandler {
                    id: unnamedToggleHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: unnamedToggleTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        if (root.bluetoothService) {
                            root.bluetoothService.showUnnamedDevices = !root.bluetoothService.showUnnamedDevices;
                        }
                    }
                }
            }
        }
    }
}
