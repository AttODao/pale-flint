pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/NotificationGroupModel.js" as NotificationGroupModel
import "../components"

// Tablet Left Split Shade: MPRIS media card (#211E55) + grouped Linux/Android notifications
// + DND toggle + Clear All. Swipe right or tap header button to switch to Quick Settings.
OverlayPanelWindow {
    id: root

    property var notificationService: null
    property var mprisService: null
    property var droidloomService: null

    property real _swipeStartX: 0
    property var expandedApps: ({})
    property double nowMs: Date.now()

    readonly property var groupedNotifications: NotificationGroupModel.groupNotifications(
        root.notificationService ? root.notificationService.history : [],
        root.expandedApps
    )

    signal switchToQuickSettings()

    panelNamespace: "pale-flint-notification-shade"
    fadeOutDuration: Theme.motionEmphasized
    onDismissRequested: root.close()

    Timer {
        id: relativeTimeTimer
        interval: 60000
        repeat: true
        running: root.active
        onTriggered: root.nowMs = Date.now()
    }

    function toggleGroup(appKey) {
        const key = String(appKey || "");
        if (!key) return;
        const next = Object.assign({}, expandedApps);
        next[key] = !next[key];
        expandedApps = next;
    }

    function isAndroidEntry(entry) {
        if (!entry) return false;
        if (entry.isAndroid) return true;
        return !!(droidloomService && droidloomService.isAndroidNotification(entry));
    }

    function open() {
        nowMs = Date.now();
        active = true;
        if (notificationService) notificationService.markAllRead();
    }

    function close() {
        active = false;
    }

    Surface {
        id: shade
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 48
            anchors.leftMargin: 16
            width: Math.min(parent.width - 32, 432)
            opacity: root.active ? 1.0 : 0.0

            transform: Translate {
                y: root.active ? 0 : -28

                Behavior on y {
                    NumberAnimation {
                        duration: Theme.motionEmphasized
                        easing.type: Easing.OutQuint
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionEmphasized
                    easing.type: Easing.OutQuint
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

                    // Notifications list (Linux + Android / Droidloom, grouped by app)
                    Column {
                        id: notifListCol
                        width: parent.width
                        spacing: 10

                        component NotificationRowCard: Rectangle {
                            id: cardRoot
                            required property var notifData

                            property real swipeX: 0
                            property bool swiping: false

                            readonly property bool isAndroidNotif: root.isAndroidEntry(cardRoot.notifData)
                            readonly property string relTime: NotificationGroupModel.formatRelativeTime(
                                cardRoot.notifData ? cardRoot.notifData.timestampMs : 0,
                                root.nowMs
                            )

                            x: swipeX
                            width: notifListCol.width
                            implicitHeight: cardRow.implicitHeight + 24
                            height: implicitHeight
                            radius: 16
                            color: Theme.surfaceTonal
                            border.width: 1
                            border.color: Theme.hairline
                            opacity: Math.max(0.15, 1.0 - Math.max(0, swipeX) / 180.0)

                            Behavior on swipeX {
                                enabled: !cardRoot.swiping
                                NumberAnimation {
                                    duration: Theme.motionFast
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Individual horizontal right-swipe dismiss (preserves vertical Flickable scroll).
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: false

                                property real startGlobalX: 0
                                property real startGlobalY: 0
                                property bool lockingHorizontal: false

                                onPressed: function(mouse) {
                                    startGlobalX = mapToItem(contentCol, mouse.x, 0).x;
                                    startGlobalY = mapToItem(contentCol, 0, mouse.y).y;
                                    lockingHorizontal = false;
                                    preventStealing = false;
                                }
                                onPositionChanged: function(mouse) {
                                    if (!pressed) return;
                                    const gx = mapToItem(contentCol, mouse.x, 0).x;
                                    const gy = mapToItem(contentCol, 0, mouse.y).y;
                                    const dx = gx - startGlobalX;
                                    const dy = gy - startGlobalY;
                                    if (!lockingHorizontal && dx > 14 && dx > Math.abs(dy) * 1.3) {
                                        lockingHorizontal = true;
                                        preventStealing = true;
                                        cardRoot.swiping = true;
                                    }
                                    if (lockingHorizontal) {
                                        cardRoot.swipeX = dx > 0 ? dx : 0;
                                    }
                                }
                                onReleased: {
                                    const shouldDismiss = lockingHorizontal && cardRoot.swipeX >= 80;
                                    cardRoot.swiping = false;
                                    lockingHorizontal = false;
                                    preventStealing = false;
                                    if (shouldDismiss) {
                                        if (root.notificationService && cardRoot.notifData) {
                                            root.notificationService.dismissNotification(cardRoot.notifData.id);
                                        }
                                    } else {
                                        cardRoot.swipeX = 0;
                                    }
                                }
                                onCanceled: {
                                    cardRoot.swiping = false;
                                    lockingHorizontal = false;
                                    preventStealing = false;
                                    cardRoot.swipeX = 0;
                                }
                            }

                            Row {
                                id: cardRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 10

                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    appId: String((cardRoot.notifData && (cardRoot.notifData.desktopEntry || cardRoot.notifData.appId || cardRoot.notifData.appName)) || "")
                                    label: String((cardRoot.notifData && cardRoot.notifData.appName) || "")
                                    iconSize: 36
                                    isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false) && cardRoot.isAndroidNotif
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(80, parent.width - 96)
                                    spacing: 3

                                    Row {
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            text: String((cardRoot.notifData && cardRoot.notifData.appName) || "Notification")
                                            color: Theme.inkMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: "· " + cardRoot.relTime
                                            color: Theme.inkFaint
                                            font.family: Theme.fontSans
                                            font.pixelSize: 11
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        text: String((cardRoot.notifData && cardRoot.notifData.summary) || "")
                                        color: Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: text.length > 0
                                        width: parent.width
                                        text: String((cardRoot.notifData && cardRoot.notifData.body) || "")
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
                                        if (root.notificationService && cardRoot.notifData) {
                                            root.notificationService.dismissNotification(cardRoot.notifData.id);
                                        }
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: root.groupedNotifications

                            delegate: Column {
                                id: groupDelegate
                                required property var modelData
                                readonly property bool isGrouped: !!groupDelegate.modelData.grouped
                                readonly property bool isExpanded: !!groupDelegate.modelData.expanded

                                width: notifListCol.width
                                spacing: 6

                                // Single ungrouped notification card
                                NotificationRowCard {
                                    visible: !groupDelegate.isGrouped
                                    notifData: groupDelegate.modelData.latest
                                }

                                // Collapsed multi-notification group card
                                Rectangle {
                                    visible: groupDelegate.isGrouped && !groupDelegate.isExpanded
                                    width: notifListCol.width
                                    implicitHeight: collapsedRow.implicitHeight + 24
                                    height: implicitHeight
                                    radius: 16
                                    color: Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: false
                                        onClicked: root.toggleGroup(groupDelegate.modelData.appKey)
                                    }

                                    Row {
                                        id: collapsedRow
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        AppIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            appId: String((groupDelegate.modelData.latest && (groupDelegate.modelData.latest.desktopEntry || groupDelegate.modelData.latest.appId || groupDelegate.modelData.latest.appName)) || "")
                                            label: String(groupDelegate.modelData.appName || "")
                                            iconSize: 36
                                            isAndroid: (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false)
                                                && root.isAndroidEntry(groupDelegate.modelData.latest)
                                        }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(80, parent.width - 116)
                                            spacing: 3

                                            Row {
                                                width: parent.width
                                                spacing: 6

                                                Text {
                                                    text: String(groupDelegate.modelData.appName || "Notification")
                                                    color: Theme.inkMuted
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: "· " + NotificationGroupModel.formatRelativeTime(
                                                        groupDelegate.modelData.latest ? groupDelegate.modelData.latest.timestampMs : 0,
                                                        root.nowMs
                                                    )
                                                    color: Theme.inkFaint
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: String((groupDelegate.modelData.latest && groupDelegate.modelData.latest.summary) || "")
                                                color: Theme.inkHi
                                                font.family: Theme.fontSans
                                                font.pixelSize: 14
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: text.length > 0
                                                width: parent.width
                                                text: String((groupDelegate.modelData.latest && groupDelegate.modelData.latest.body) || "")
                                                color: Theme.inkMuted
                                                font.family: Theme.fontSans
                                                font.pixelSize: 12
                                                maximumLineCount: 2
                                                wrapMode: Text.Wrap
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Monochrome N件 count pill
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 26
                                            width: collapsedCountText.implicitWidth + 16
                                            radius: 13
                                            color: Theme.surfaceHigh
                                            border.width: 1
                                            border.color: Theme.hairline

                                            Text {
                                                id: collapsedCountText
                                                anchors.centerIn: parent
                                                text: String(groupDelegate.modelData.count) + "件"
                                                color: Theme.inkHi
                                                font.family: Theme.fontSans
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }

                                // Expanded multi-notification group header + individual cards
                                Column {
                                    visible: groupDelegate.isGrouped && groupDelegate.isExpanded
                                    width: notifListCol.width
                                    spacing: 6

                                    Item {
                                        width: parent.width
                                        height: 30

                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: false
                                            onClicked: root.toggleGroup(groupDelegate.modelData.appKey)
                                        }

                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 4
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: String(groupDelegate.modelData.appName || "Notification")
                                            color: Theme.inkMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 24
                                            width: expandedPillRow.implicitWidth + 14
                                            radius: 12
                                            color: Theme.surfaceHigh
                                            border.width: 1
                                            border.color: Theme.hairline

                                            Row {
                                                id: expandedPillRow
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Text {
                                                    text: String(groupDelegate.modelData.count) + "件"
                                                    color: Theme.inkHi
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                }

                                                Text {
                                                    text: "󰅃"
                                                    color: Theme.inkMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                }
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: (groupDelegate.isGrouped && groupDelegate.isExpanded)
                                            ? groupDelegate.modelData.items
                                            : []

                                        delegate: NotificationRowCard {
                                            required property var modelData
                                            notifData: modelData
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
