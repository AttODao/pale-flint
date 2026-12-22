pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/NotificationGroupModel.js" as NotificationGroupModel
import "../components"

// Tablet Left Split Shade: Architectural Mineral ChamferSurface over solid Theme.scrim (zero blur).
// Grouped Linux/Android notifications with sparkAmber unread indicator, dangerOxide critical border,
// tabular mono timestamps. Swipe right or tap header button to switch to Quick Settings.
OverlayPanelWindow {
    id: root

    property var notificationService: null
    property var mprisService: null
    property var droidloomService: null

    property real _swipeStartX: 0
    property var expandedApps: ({})
    property double nowMs: Date.now()
    property bool confirmClearAll: false

    readonly property int historyCount: (root.notificationService && root.notificationService.history)
        ? root.notificationService.history.length
        : 0

    readonly property var groupedNotifications: NotificationGroupModel.groupNotifications(
        root.notificationService ? root.notificationService.history : [],
        root.expandedApps
    )

    Timer {
        id: confirmClearAllTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmClearAll = false
    }

    onActiveChanged: {
        if (!active) {
            root.confirmClearAll = false;
            confirmClearAllTimer.stop();
        }
    }

    onHistoryCountChanged: {
        if (historyCount === 0) {
            root.confirmClearAll = false;
            confirmClearAllTimer.stop();
        }
    }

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

    function isCriticalEntry(entry) {
        if (!entry) return false;
        return entry.urgency === 2 || entry.urgency === "critical";
    }

    function isUnreadEntry(entry) {
        if (!entry) return false;
        return entry.read === false || entry.unread === true;
    }

    function open() {
        nowMs = Date.now();
        active = true;
        if (notificationService) notificationService.markAllRead();
    }

    function close() {
        active = false;
    }

    ChamferSurface {
        id: shade
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 48
        anchors.leftMargin: 16
        width: Math.min(parent.width - 32, 432)
        height: Math.min(parent.height - 64 - Profile.navBarHeight, contentCol.implicitHeight + 40)
        chamferTL: true
        chamferTR: false
        chamferBL: false
        chamferBR: true
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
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

        Flickable {
            anchors.fill: parent
            anchors.margins: 20
            contentHeight: contentCol.implicitHeight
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
                id: contentCol
                width: parent.width
                spacing: 14

                // Header: Title + DND + Clear All + Switch to QS (with horizontal DragHandler swipe)
                Item {
                    id: shadeHeader
                    objectName: "notificationShadeHeader"
                    width: parent.width
                    height: Profile.isTablet ? 48 : 44

                    DragHandler {
                        id: shadeSwipeDrag
                        objectName: "notificationShadeSwipeDrag"
                        target: null
                        enabled: root.active
                        xAxis.enabled: true
                        yAxis.enabled: false
                        dragThreshold: 28
                        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                        onActiveChanged: {
                            if (active) {
                                root._swipeStartX = centroid.pressPosition.x;
                            } else {
                                if (centroid.position.x - root._swipeStartX > 72) {
                                    root.close();
                                    root.switchToQuickSettings();
                                }
                                root._swipeStartX = 0;
                            }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "NOTIFICATIONS"
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        IconButton {
                            iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                            variant: (root.notificationService && root.notificationService.dnd) ? "accent" : "tonal"
                            radius: Theme.chamferSm
                            buttonSize: Profile.isTablet ? 48 : 40
                            accessibleLabel: "おやすみモード切替"
                            onClicked: {
                                if (root.notificationService) root.notificationService.toggleDnd();
                            }
                        }

                        IconButton {
                            objectName: "notificationClearAllBtn"
                            enabled: root.historyCount > 0
                            iconText: "󰩺"
                            variant: root.confirmClearAll ? "dangerConfirm" : "danger"
                            confirmLabel: "全消去"
                            radius: Theme.chamferSm
                            buttonSize: Profile.isTablet ? 48 : 40
                            accessibleLabel: root.confirmClearAll ? "通知の全消去を確定" : "通知をすべて消去"
                            onClicked: {
                                if (!root.confirmClearAll) {
                                    root.confirmClearAll = true;
                                    confirmClearAllTimer.restart();
                                } else {
                                    root.confirmClearAll = false;
                                    confirmClearAllTimer.stop();
                                    if (root.notificationService) root.notificationService.clearAll();
                                }
                            }
                        }

                        IconButton {
                            iconText: "󰒓"
                            variant: "tonal"
                            radius: Theme.chamferSm
                            buttonSize: Profile.isTablet ? 48 : 40
                            accessibleLabel: "クイック設定に切り替え"
                            onClicked: {
                                root.close();
                                root.switchToQuickSettings();
                            }
                        }
                    }
                }

                // MPRIS media player card (matte mineral plate)
                ChamferSurface {
                    visible: root.mprisService !== null && root.mprisService.hasPlayer
                    width: parent.width
                    height: Profile.isTablet ? 92 : 84
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferMd
                    fillColor: Theme.flintPlate
                    borderColor: Theme.hairlineOuter
                    borderWidth: Theme.borderWidth
                    insetHairline: true
                    topSparkActive: !!(root.mprisService && root.mprisService.isPlaying)
                    sparkColor: Theme.sparkAmber

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 48
                            height: 48
                            radius: 0
                            color: Theme.flintWell
                            border.width: Theme.borderWidth
                            border.color: (root.mprisService && root.mprisService.isPlaying) ? Theme.sparkAmber : Theme.hairlineOuter
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 1
                                source: root.mprisService ? root.mprisService.trackArtUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                text: "󰎈"
                                color: Theme.sparkAmber
                                font.family: Theme.fontMono
                                font.pixelSize: 22
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - (Profile.isTablet ? 216 : 196))
                            spacing: 2

                            Text {
                                width: parent.width
                                text: root.mprisService ? (root.mprisService.trackTitle || "Now Playing") : ""
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(14)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: root.mprisService ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "") : ""
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            IconButton {
                                iconText: "󰒮"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 38
                                accessibleLabel: "前の曲"
                                onClicked: {
                                    if (root.mprisService) root.mprisService.previous();
                                }
                            }

                            IconButton {
                                iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                variant: "accent"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 38
                                accessibleLabel: "再生 / 一時停止"
                                onClicked: {
                                    if (root.mprisService) root.mprisService.togglePlaying();
                                }
                            }

                            IconButton {
                                iconText: "󰒭"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 38
                                accessibleLabel: "次の曲"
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

                    component NotificationRowCard: ChamferSurface {
                        id: cardRoot
                        required property var notifData

                        property real swipeX: 0
                        property bool swiping: false

                        readonly property bool isAndroidNotif: root.isAndroidEntry(cardRoot.notifData)
                        readonly property bool isCritical: root.isCriticalEntry(cardRoot.notifData)
                        readonly property bool isUnread: root.isUnreadEntry(cardRoot.notifData)
                        readonly property string relTime: NotificationGroupModel.formatRelativeTime(
                            cardRoot.notifData ? cardRoot.notifData.timestampMs : 0,
                            root.nowMs
                        )

                        x: swipeX
                        width: notifListCol.width
                        implicitHeight: cardRow.implicitHeight + 24
                        height: implicitHeight
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferMd
                        fillColor: Theme.flintPlate
                        borderColor: cardRoot.isCritical ? Theme.dangerOxide : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        opacity: Math.max(0.15, 1.0 - Math.max(0, swipeX) / 180.0)

                        Behavior on swipeX {
                            enabled: !cardRoot.swiping
                            NumberAnimation {
                                duration: Theme.motionFast
                                easing.type: Easing.OutCubic
                            }
                        }

                        // Left unread / critical indicator bar (2px)
                        Rectangle {
                            visible: cardRoot.isUnread || cardRoot.isCritical
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 1
                            anchors.bottomMargin: 1
                            width: Theme.sparkLineWidth
                            color: cardRoot.isCritical ? Theme.dangerOxide : Theme.sparkAmber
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
                                        text: String((cardRoot.notifData && cardRoot.notifData.appName) || "通知")
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    InlayBadge {
                                        objectName: "notifCriticalBadge"
                                        visible: cardRoot.isCritical
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "緊急"
                                        uppercase: false
                                        active: false
                                        showCornerNotch: false
                                        chamferSize: Theme.chamferSm
                                        fontPixelSize: Theme.px(9)
                                        horizontalPadding: 6
                                        verticalPadding: 1
                                        inactiveFillColor: Theme.dangerFill
                                        inactiveTextColor: Theme.dangerFg
                                        borderColor: Theme.dangerOxide
                                    }

                                    Text {
                                        text: "· " + cardRoot.relTime
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(10)
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: String((cardRoot.notifData && cardRoot.notifData.summary) || "")
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(14)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: text.length > 0
                                    width: parent.width
                                    text: String((cardRoot.notifData && cardRoot.notifData.body) || "")
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(12)
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideRight
                                }
                            }

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconText: "✕"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 34
                                accessibleLabel: "通知を閉じる"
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
                            readonly property bool isCritical: root.isCriticalEntry(groupDelegate.modelData.latest)
                            readonly property bool isUnread: root.isUnreadEntry(groupDelegate.modelData.latest)

                            width: notifListCol.width
                            spacing: 6

                            // Single ungrouped notification card
                            NotificationRowCard {
                                visible: !groupDelegate.isGrouped
                                notifData: groupDelegate.modelData.latest
                            }

                            // Collapsed multi-notification group card
                            ChamferSurface {
                                visible: groupDelegate.isGrouped && !groupDelegate.isExpanded
                                width: notifListCol.width
                                implicitHeight: collapsedRow.implicitHeight + 24
                                height: implicitHeight
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferMd
                                fillColor: Theme.flintPlate
                                borderColor: groupDelegate.isCritical ? Theme.dangerOxide : Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Rectangle {
                                    visible: groupDelegate.isUnread || groupDelegate.isCritical
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.topMargin: 1
                                    anchors.bottomMargin: 1
                                    width: Theme.sparkLineWidth
                                    color: groupDelegate.isCritical ? Theme.dangerOxide : Theme.sparkAmber
                                }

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
                                        width: Math.max(80, parent.width - 118)
                                        spacing: 3

                                        Row {
                                            width: parent.width
                                            spacing: 6

                                            Text {
                                                text: String(groupDelegate.modelData.appName || "通知")
                                                color: Theme.flintTextMuted
                                                font.family: Theme.fontSans
                                                font.pixelSize: Theme.px(12)
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            InlayBadge {
                                                objectName: "notifGroupCriticalBadge"
                                                visible: groupDelegate.isCritical
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "緊急"
                                                uppercase: false
                                                active: false
                                                showCornerNotch: false
                                                chamferSize: Theme.chamferSm
                                                fontPixelSize: Theme.px(9)
                                                horizontalPadding: 6
                                                verticalPadding: 1
                                                inactiveFillColor: Theme.dangerFill
                                                inactiveTextColor: Theme.dangerFg
                                                borderColor: Theme.dangerOxide
                                            }

                                            Text {
                                                text: "· " + NotificationGroupModel.formatRelativeTime(
                                                    groupDelegate.modelData.latest ? groupDelegate.modelData.latest.timestampMs : 0,
                                                    root.nowMs
                                                )
                                                color: Theme.flintTextMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.px(10)
                                                font.features: ({ "tnum": 1 })
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: String((groupDelegate.modelData.latest && groupDelegate.modelData.latest.summary) || "")
                                            color: Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(14)
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: text.length > 0
                                            width: parent.width
                                            text: String((groupDelegate.modelData.latest && groupDelegate.modelData.latest.body) || "")
                                            color: Theme.flintTextMuted
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(12)
                                            maximumLineCount: 2
                                            wrapMode: Text.Wrap
                                            elide: Text.ElideRight
                                        }
                                    }

                                    InlayBadge {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(groupDelegate.modelData.count) + "件"
                                        uppercase: false
                                        active: false
                                        showCornerNotch: false
                                        chamferSize: Theme.chamferSm
                                        fontPixelSize: Theme.px(11)
                                        horizontalPadding: 8
                                        verticalPadding: 3
                                        inactiveFillColor: Theme.flintWell
                                        inactiveTextColor: Theme.chalkText
                                        borderColor: Theme.hairlineOuter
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
                                    height: Profile.isTablet ? 44 : 30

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
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.DemiBold
                                    }

                                    InlayBadge {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(groupDelegate.modelData.count) + "件 󰅃"
                                        uppercase: false
                                        active: false
                                        showCornerNotch: false
                                        chamferSize: Theme.chamferSm
                                        fontPixelSize: Theme.px(11)
                                        horizontalPadding: 8
                                        verticalPadding: 3
                                        inactiveFillColor: Theme.flintWell
                                        inactiveTextColor: Theme.chalkText
                                        borderColor: Theme.hairlineOuter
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
                        text: "通知はありません"
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                    }
                }
            }
        }
    }
}
