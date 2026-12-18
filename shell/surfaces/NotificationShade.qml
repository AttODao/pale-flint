pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Tablet Left Split Shade: MPRIS media card (#211E55) + grouped Linux/Android notifications
// + DND toggle + Clear All. Swipe right or tap header button to switch to Quick Settings.
PanelWindow {
    id: root

    property var notificationService: null
    property var mprisService: null

    property bool active: false
    property real _swipeStartX: 0

    signal switchToQuickSettings()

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
    WlrLayershell.namespace: "pale-flint-notification-shade"
    color: "transparent"

    function open() {
        active = true;
        if (notificationService) notificationService.markAllRead();
    }

    function close() {
        active = false;
    }

    function toggle() {
        if (active) close();
        else open();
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
            id: shade
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 48
            anchors.leftMargin: 16
            width: Math.min(parent.width - 32, 432)
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionStandard
                    easing.type: Easing.OutCubic
                }
            }
            height: Math.min(parent.height - 64 - Profile.navBarHeight, contentCol.implicitHeight + 40)
            radius: 26
            elevation: "panel"

            // Horizontal swipe right switches smoothly to QuickSettingsShade
            MouseArea {
                anchors.fill: parent
                z: -1
                onPressed: function(mouse) { root._swipeStartX = mouse.x; }
                onReleased: function(mouse) {
                    if (mouse.x - root._swipeStartX > 72) {
                        root.close();
                        root.switchToQuickSettings();
                    }
                }
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 20
                contentHeight: contentCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentCol
                    width: parent.width
                    spacing: 14

                    // Header: Title + DND + Clear All + Switch to QS
                    Item {
                        width: parent.width
                        height: 44

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Notifications"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            IconButton {
                                iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                                variant: (root.notificationService && root.notificationService.dnd) ? "accent" : "tonal"
                                buttonSize: 40
                                accessibleLabel: "Toggle Do Not Disturb"
                                onClicked: {
                                    if (root.notificationService) root.notificationService.toggleDnd();
                                }
                            }

                            IconButton {
                                iconText: "󰩺"
                                variant: "tonal"
                                buttonSize: 40
                                accessibleLabel: "Clear all notifications"
                                onClicked: {
                                    if (root.notificationService) root.notificationService.clearAll();
                                }
                            }

                            IconButton {
                                iconText: "󰒓"
                                variant: "tonal"
                                buttonSize: 40
                                accessibleLabel: "Switch to Quick Settings"
                                onClicked: {
                                    root.close();
                                    root.switchToQuickSettings();
                                }
                            }
                        }
                    }

                    // MPRIS media player card (#211E55 accent surface)
                    Rectangle {
                        visible: root.mprisService !== null && root.mprisService.hasPlayer
                        width: parent.width
                        height: 84
                        radius: 18
                        color: Theme.accent
                        border.width: 1
                        border.color: Theme.hairlineTop

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 48
                                height: 48
                                radius: 12
                                color: Theme.accentHover
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    source: root.mprisService ? root.mprisService.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                    text: "󰎈"
                                    color: Theme.accentFg
                                    font.family: Theme.fontMono
                                    font.pixelSize: 22
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(80, parent.width - 196)
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: root.mprisService ? (root.mprisService.trackTitle || "Now Playing") : ""
                                    color: Theme.accentFg
                                    font.family: Theme.fontSans
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: root.mprisService ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "") : ""
                                    color: Theme.accentFg
                                    opacity: 0.78
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                IconButton {
                                    iconText: "󰒮"
                                    variant: "ghost"
                                    buttonSize: 38
                                    accessibleLabel: "Previous track"
                                    onClicked: {
                                        if (root.mprisService) root.mprisService.previous();
                                    }
                                }

                                IconButton {
                                    iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                    variant: "ghost"
                                    buttonSize: 38
                                    accessibleLabel: "Play or pause"
                                    onClicked: {
                                        if (root.mprisService) root.mprisService.togglePlaying();
                                    }
                                }

                                IconButton {
                                    iconText: "󰒭"
                                    variant: "ghost"
                                    buttonSize: 38
                                    accessibleLabel: "Next track"
                                    onClicked: {
                                        if (root.mprisService) root.mprisService.next();
                                    }
                                }
                            }
                        }
                    }

                    // Notifications list (Linux + Android / Droidloom)
                    Column {
                        width: parent.width
                        spacing: 10

                        Repeater {
                            model: root.notificationService ? root.notificationService.history : []

                            delegate: Rectangle {
                                id: notifCard
                                required property var modelData
                                readonly property bool isAndroidNotif: !!notifCard.modelData.isAndroid
                                    || String(notifCard.modelData.desktopEntry || "").toLowerCase().indexOf("droidloom") >= 0
                                    || String(notifCard.modelData.appName || "").toLowerCase().indexOf("droidloom") >= 0
                                    || String(notifCard.modelData.appId || "").indexOf("android.") === 0

                                width: contentCol.width
                                implicitHeight: notifRow.implicitHeight + 24
                                height: implicitHeight
                                radius: 16
                                color: Theme.surfaceTonal
                                border.width: 1
                                border.color: Theme.hairline

                                Row {
                                    id: notifRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 10
                                    spacing: 12

                                    AppIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        appId: String(notifCard.modelData.appId || notifCard.modelData.appName || "")
                                        label: String(notifCard.modelData.appName || "")
                                        iconSize: 36
                                        isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && notifCard.isAndroidNotif
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(80, parent.width - 96)
                                        spacing: 3

                                        Row {
                                            width: parent.width
                                            spacing: 6

                                            Text {
                                                text: String(notifCard.modelData.appName || "Notification")
                                                color: Theme.inkMuted
                                                font.family: Theme.fontSans
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: String(notifCard.modelData.summary || "")
                                            color: Theme.inkHi
                                            font.family: Theme.fontSans
                                            font.pixelSize: 14
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: text.length > 0
                                            width: parent.width
                                            text: String(notifCard.modelData.body || "")
                                            color: Theme.inkMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            maximumLineCount: 2
                                            wrapMode: Text.Wrap
                                            elide: Text.ElideRight
                                        }
                                    }

                                    IconButton {
                                        anchors.verticalCenter: parent.verticalCenter
                                        iconText: "✕"
                                        variant: "ghost"
                                        buttonSize: 34
                                        accessibleLabel: "Dismiss notification"
                                        onClicked: {
                                            if (root.notificationService) {
                                                root.notificationService.dismissNotification(notifCard.modelData.id);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !root.notificationService || root.notificationService.history.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 18
                            bottomPadding: 18
                            text: "No notifications"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
}
