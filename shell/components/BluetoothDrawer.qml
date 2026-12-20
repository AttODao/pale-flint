pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/BluetoothDeviceModel.js" as BluetoothDeviceModel

// Touch-friendly inline Bluetooth drawer shared by QuickSettingsShade and ControlCenter.
// Uses Qt6 TapHandler (ReleaseWithinBounds) with >=48px touch targets on tablet.
Surface {
    id: root

    property var bluetoothService: null

    signal scanToggled(bool discovering)
    signal pairConnectRequested(var device)
    signal disconnectRequested(var device)
    signal forgetRequested(var device)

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
    radius: Theme.radiusMd
    implicitHeight: drawerCol.implicitHeight + 20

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

    Column {
        id: drawerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        // Header + Scan/Stop button
        Item {
            width: parent.width
            height: Profile.isTablet ? 48 : 36

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                text: "Bluetooth"
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Rectangle {
                id: scanBtn
                objectName: "btScanBtn"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Profile.isTablet ? 40 : 30
                width: Math.max(Profile.isTablet ? 78 : 64, scanLabel.implicitWidth + 24)
                radius: Math.round(height / 2)
                color: scanTap.pressed
                    ? Theme.surfacePress
                    : (root.discovering ? Theme.accent : Theme.surfaceSolid)
                border.width: root.discovering ? 0 : 1
                border.color: Theme.hairline

                Text {
                    id: scanLabel
                    anchors.centerIn: parent
                    text: root.discovering ? "停止" : "スキャン"
                    color: root.discovering ? Theme.accentFg : Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 12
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
            font.pixelSize: 12
            wrapMode: Text.WordWrap
        }

        Text {
            visible: root.busyAddress.length > 0 && root.errorText.length === 0
            width: parent.width
            text: "処理中: " + root.busyAddress
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 12
            elide: Text.ElideRight
        }

        // Scrollable device list
        Flickable {
            width: parent.width
            height: Math.min(Profile.isTablet ? 260 : 220, btListCol.implicitHeight)
            contentHeight: btListCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.DragAndOvershootBounds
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

                    delegate: Rectangle {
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
                        radius: Theme.radiusSm
                        color: btCard.isConnected
                            ? Theme.accent
                            : (devTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && devHover.hovered) ? Theme.surfaceHigh : "transparent"))
                        border.width: btCard.isConnected ? 0 : 1
                        border.color: Theme.hairline

                        Item {
                            id: devHit
                            objectName: "btRow_" + btCard.index
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: (btCard.isPaired || btCard.isConnected) ? forgetBtn.left : parent.right

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: btBadge.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Text {
                                    objectName: "btIcon_" + btCard.index
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: btCard.devIcon
                                    color: btCard.isConnected ? Theme.accentFg : Theme.inkMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - 28)
                                    text: btCard.devName
                                    color: btCard.isConnected ? Theme.accentFg : Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    font.weight: btCard.isConnected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                id: btBadge
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                height: 20
                                width: btBadgeText.implicitWidth + 12
                                radius: 10
                                color: btCard.isConnected
                                    ? Qt.rgba(Theme.accentFg.r, Theme.accentFg.g, Theme.accentFg.b, 0.2)
                                    : Theme.surfaceHigh

                                Text {
                                    id: btBadgeText
                                    anchors.centerIn: parent
                                    text: btCard.badgeText
                                    color: btCard.isConnected ? Theme.accentFg : Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }
                            }

                            HoverHandler {
                                id: devHover
                                enabled: !Profile.isTablet
                            }

                            TapHandler {
                                id: devTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._handleDeviceTap(btCard.modelData)
                            }
                        }

                        Rectangle {
                            id: forgetBtn
                            objectName: "btForgetBtn_" + btCard.index
                            visible: btCard.isPaired || btCard.isConnected
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Profile.isTablet ? 48 : 38
                            height: parent.height
                            topRightRadius: Theme.radiusSm
                            bottomRightRadius: Theme.radiusSm
                            color: forgetTap.pressed
                                ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.24)
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰆴"
                                color: btCard.isConnected ? Theme.accentFg : Theme.inkMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            TapHandler {
                                id: forgetTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    if (root.bluetoothService) {
                                        root.bluetoothService.forgetDevice(btCard.modelData);
                                    }
                                    root.forgetRequested(btCard.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: root.devices.length === 0
            text: root.discovering ? "デバイスを検索中..." : "Bluetooth デバイスが見つかりません"
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 12
        }

        Item {
            visible: !!root.bluetoothService && (root.hiddenUnnamedCount > 0 || root.showUnnamedDevices)
            width: parent.width
            height: unnamedToggleBtn.height

            Rectangle {
                id: unnamedToggleBtn
                objectName: "btToggleUnnamedBtn"
                anchors.left: parent.left
                height: Profile.isTablet ? 36 : 28
                width: Math.min(parent.width, unnamedToggleLabel.implicitWidth + 24)
                radius: Math.round(height / 2)
                color: unnamedToggleTap.pressed
                    ? Theme.surfacePress
                    : (root.showUnnamedDevices ? Theme.surfaceHigh : Theme.surfaceSolid)
                border.width: 1
                border.color: Theme.hairline

                Text {
                    id: unnamedToggleLabel
                    objectName: "btToggleUnnamedLabel"
                    anchors.centerIn: parent
                    text: root.showUnnamedDevices
                        ? "名前なしを隠す"
                        : ("名前なしを表示 (+" + root.hiddenUnnamedCount + ")")
                    color: Theme.inkMuted
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    font.weight: Font.Medium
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
