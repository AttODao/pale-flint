pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import "../core"
import "../compositor"
import "../components"

// Adaptive top StatusBar:
// - Desktop/Laptop: GNOME 48 Adwaita full-bleed top bar (default 36px, exclusiveZone = height)
//   with hot-corner, workspace pill dots, active window title, center date/clock pill,
//   attos-jobs/recording/Tailscale slots, MPRIS pill, SystemTray, notification bell, quick settings, power.
// - Tablet: iPadOS / Pixel Tablet 40px top bar (exclusiveZone = 40, transparent on HomeScreen,
//   tonal solid over apps) with left clock+notifications tap zone, center workspace dots,
//   right futaba OSK toggle + status cluster.
PanelWindow {
    id: root

    property var audioService: null
    property var mprisService: null
    property var powerService: null
    property var notificationService: null

    // Wave 5 integration indicators (attos-jobs, recording, Tailscale).
    property int attosJobsCount: 0
    property bool attosJobsPreparingForShutdown: false
    property bool recordingActive: false
    property string recordingElapsedText: ""
    property bool tailscaleConnected: false
    property bool isHomeVisible: false

    signal launcherRequested()
    signal calendarRequested()
    signal notificationsRequested()
    signal quickSettingsRequested()
    signal controlCenterRequested()
    signal sessionMenuRequested()
    signal attosJobsRequested()
    signal tailscaleRequested()
    signal recorderToggleRequested()
    signal homeRequested()
    signal hotCornerTriggered(string action)

    anchors {
        top: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "pale-flint-statusbar"
    color: "transparent"

    readonly property int configuredBarHeight: (Config.bar && typeof Config.bar.height === "number" && Config.bar.height > 0)
        ? Config.bar.height
        : 36
    implicitHeight: Profile.isTablet ? 40 : configuredBarHeight
    exclusiveZone: implicitHeight

    readonly property string topLeftHotCornerAction: {
        if (Profile.isTablet) return "";
        if (Config.bar && Config.bar.hotCorners && typeof Config.bar.hotCorners.topLeft === "string") {
            return Config.bar.hotCorners.topLeft;
        }
        return "launcher";
    }

    property string clockText: ""
    property string dateClockText: ""

    function _updateClock() {
        const now = new Date();
        const pad2 = function(n) { return n < 10 ? ("0" + n) : String(n); };
        const weekdays = ["日", "月", "火", "水", "木", "金", "土"];
        const hhmm = pad2(now.getHours()) + ":" + pad2(now.getMinutes());
        clockText = hhmm;
        dateClockText = (now.getMonth() + 1) + "月" + now.getDate() + "日 (" + weekdays[now.getDay()] + ") " + hhmm;
    }

    Component.onCompleted: _updateClock()

    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: root._updateClock()
    }

    // Background: transparent on Tablet Fullscreen HomeScreen, tonal solid over apps / Windowed, soft panel on PC.
    Rectangle {
        anchors.fill: parent
        color: {
            if (Profile.isTabletFullscreen) {
                return root.isHomeVisible ? "transparent" : Theme.surfaceSolid;
            }
            if (Profile.isTabletWindowed) {
                return Theme.surfaceSolid;
            }
            return Theme.surface;
        }

        Rectangle {
            visible: !(Profile.isTabletFullscreen && root.isHomeVisible)
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.hairline
        }
    }

    // ==================== DESKTOP / LAPTOP LAYOUT (GNOME 48) ====================
    Item {
        id: pcLayout
        anchors.fill: parent
        visible: !Profile.isTablet

        // Top-left hot corner (pointer-only, 150ms dwell).
        MouseArea {
            id: hotCornerArea
            anchors.left: parent.left
            anchors.top: parent.top
            width: 4
            height: 4
            hoverEnabled: true
            enabled: root.topLeftHotCornerAction.length > 0
            onEntered: hotCornerTimer.restart()
            onExited: hotCornerTimer.stop()
        }

        Timer {
            id: hotCornerTimer
            interval: 150
            repeat: false
            onTriggered: {
                if (root.topLeftHotCornerAction.length > 0) {
                    root.hotCornerTriggered(root.topLeftHotCornerAction);
                }
            }
        }

        // Left: Launcher button + GNOME workspace pill dots + active window title.
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            IconButton {
                iconText: "󰀻"
                variant: "ghost"
                buttonSize: 28
                accessibleLabel: "Launcher"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.launcherRequested()
            }

            // Minimal GNOME workspace pill dots.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Repeater {
                    model: CompositorAdapter.workspaces
                    delegate: Rectangle {
                        id: pcWsDot
                        required property var modelData
                        readonly property bool isActive: !!(CompositorAdapter.activeWorkspace
                            && CompositorAdapter.activeWorkspace.id === pcWsDot.modelData.id)

                        width: isActive ? 20 : 7
                        height: 7
                        radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: isActive ? Theme.inkHi : Theme.inkFaint

                        Behavior on width { NumberAnimation { duration: 140 } }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            onClicked: CompositorAdapter.focusWorkspace(pcWsDot.modelData.id)
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.title || "") : ""
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 12
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 260)
                visible: text.length > 0
            }
        }

        // Center: Clickable date/clock pill (opens Calendar popover).
        Rectangle {
            anchors.centerIn: parent
            height: 26
            width: pcClockLabel.implicitWidth + 20
            radius: Theme.radiusPill
            color: pcClockArea.pressed ? Theme.surfacePress : (pcClockArea.containsMouse ? Theme.surfaceTonal : "transparent")

            Text {
                id: pcClockLabel
                anchors.centerIn: parent
                text: root.dateClockText
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            MouseArea {
                id: pcClockArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.calendarRequested()
            }
        }

        // Right: attos-jobs slot, MPRIS pill, recording slot, Tailscale slot, SystemTray,
        // Notification bell, Quick Settings cluster, Power button.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Reserved attos-jobs badge slot (wired in Wave 5).
            Rectangle {
                visible: root.attosJobsCount > 0 || root.attosJobsPreparingForShutdown
                height: 22
                width: jobsRow.implicitWidth + 14
                radius: Theme.radiusPill
                color: root.attosJobsPreparingForShutdown ? Theme.danger : Theme.accent
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: jobsRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: "󰑓"
                        color: Theme.accentFg
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                    }
                    Text {
                        text: String(root.attosJobsCount)
                        color: Theme.accentFg
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.attosJobsRequested()
                }
            }

            // Compact MPRIS track pill.
            Rectangle {
                visible: !!(root.mprisService && root.mprisService.hasPlayer && root.mprisService.trackTitle.length > 0)
                height: 24
                width: Math.min(180, mprisRow.implicitWidth + 16)
                radius: Theme.radiusPill
                color: Theme.surfaceTonal
                border.width: 1
                border.color: Theme.hairline
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: mprisRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.mprisService ? root.mprisService.trackTitle : ""
                        color: Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, 136)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.mprisService) root.mprisService.togglePlaying();
                    }
                }
            }

            // Active recording indicator pill (dot + elapsed timer).
            Rectangle {
                visible: root.recordingActive
                height: 22
                width: recRow.implicitWidth + 14
                radius: Theme.radiusPill
                color: Theme.dangerBg
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.danger
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: root.recordingElapsedText.length > 0
                        text: root.recordingElapsedText
                        color: Theme.danger
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.recorderToggleRequested()
                }
            }

            // Tailscale dot/icon button.
            Item {
                visible: root.tailscaleConnected
                width: 24
                height: 24
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰖂"
                    color: Theme.ok
                    font.family: Theme.fontMono
                    font.pixelSize: 13
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.tailscaleRequested()
                }
            }

            // SystemTray (Quickshell.Services.SystemTray).
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: SystemTray.items
                    delegate: Item {
                        id: trayDelegate
                        required property SystemTrayItem modelData
                        width: 22
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: trayDelegate.modelData.icon || ""
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            visible: status === Image.Ready
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    if (trayDelegate.modelData.hasMenu) {
                                        trayDelegate.modelData.display(root, mapToItem(null, mouse.x, mouse.y).x, root.implicitHeight);
                                    } else {
                                        trayDelegate.modelData.secondaryActivate();
                                    }
                                } else {
                                    trayDelegate.modelData.activate();
                                }
                            }
                        }
                    }
                }
            }

            // Notification bell + unread count.
            Rectangle {
                height: 26
                width: bellRow.implicitWidth + 14
                radius: Theme.radiusPill
                color: bellArea.pressed ? Theme.surfacePress : (bellArea.containsMouse ? Theme.surfaceTonal : "transparent")
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: bellRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                        color: (root.notificationService && root.notificationService.unreadCount > 0) ? Theme.inkHi : Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        visible: !!(root.notificationService && root.notificationService.unreadCount > 0)
                        text: root.notificationService ? String(root.notificationService.unreadCount) : ""
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: bellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.notificationsRequested()
                }
            }

            // Quick Settings cluster (Wi-Fi / Volume / Battery on laptop).
            Rectangle {
                height: 26
                width: qsClusterRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: qsClusterArea.pressed ? Theme.surfacePress : (qsClusterArea.containsMouse ? Theme.surfaceTonal : "transparent")
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: qsClusterRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰤨"
                        color: Theme.ink
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                        color: Theme.ink
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Row {
                        visible: !!(root.powerService && root.powerService.hasBattery)
                        spacing: 3
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                            color: Theme.ink
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.powerService ? (root.powerService.percentage + "%") : ""
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                MouseArea {
                    id: qsClusterArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.controlCenterRequested()
                }
            }

            // Power button (opens SessionMenu).
            IconButton {
                iconText: "󰐥"
                variant: "ghost"
                buttonSize: 28
                accessibleLabel: "Session"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.sessionMenuRequested()
            }
        }
    }

    // ==================== TABLET FULLSCREEN LAYOUT (Android / iPadOS) ====================
    Item {
        id: tabletLayout
        anchors.fill: parent
        visible: Profile.isTabletFullscreen

        // Left tap zone: clock + date + notification indicator dot/bell (opens NotificationShade).
        Item {
            id: tabLeftZone
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(180, tabLeftRow.implicitWidth + 24)

            Row {
                id: tabLeftRow
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: root.dateClockText
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    visible: !!(root.notificationService && root.notificationService.unreadCount > 0)
                    width: 7
                    height: 7
                    radius: 4
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                    color: Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 13
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                onClicked: root.notificationsRequested()
            }
        }

        // Center: NO workspace switcher in Tablet Fullscreen mode.
        // Shows subtle active app title when over an app, empty on HomeScreen.
        Text {
            anchors.centerIn: parent
            visible: !root.isHomeVisible && !!(CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.title)
            width: Math.min(implicitWidth, parent.width * 0.4)
            text: CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.title || "") : ""
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 13
            font.weight: Font.Medium
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }

        // Right: futaba OSK toggle + status cluster (Tailscale, Wi-Fi, BT, Volume, Battery %).
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // futaba OSK toggle icon button.
            Rectangle {
                width: 36
                height: 32
                radius: Theme.radiusPill
                color: oskArea.pressed ? Theme.surfacePress : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰌌"
                    color: Theme.inkHi
                    font.family: Theme.fontMono
                    font.pixelSize: 16
                }

                MouseArea {
                    id: oskArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: CompositorAdapter.oskCommand("toggle")
                }
            }

            // Status cluster tap zone -> opens QuickSettingsShade.
            Rectangle {
                height: 32
                width: tabStatusRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: tabStatusArea.pressed ? Theme.surfacePress : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: tabStatusRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        visible: root.tailscaleConnected
                        text: "󰖂"
                        color: Theme.ok
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "󰤨"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "󰂯"
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Row {
                        spacing: 4
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                            color: Theme.inkHi
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.powerService ? (root.powerService.percentage + "%") : "100%"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                MouseArea {
                    id: tabStatusArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: root.quickSettingsRequested()
                }
            }
        }
    }

    // ==================== TABLET WINDOWED LAYOUT (Workstation Bar) ====================
    Item {
        id: tabletWindowedLayout
        anchors.fill: parent
        visible: Profile.isTabletWindowed

        // Left: Launcher button + interactive workspace switcher pill dots + active window title.
        Row {
            id: winLeftRow
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            // Launcher icon button.
            Rectangle {
                width: 34
                height: 30
                radius: Theme.radiusPill
                color: winLauncherArea.pressed ? Theme.surfacePress : Theme.surfaceTonal
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰀻"
                    color: Theme.inkHi
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                }

                MouseArea {
                    id: winLauncherArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: root.launcherRequested()
                }
            }

            // Interactive workspace switcher pill dots.
            Rectangle {
                height: 28
                width: winWsRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: Theme.surfaceTonal
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: winWsRow
                    anchors.centerIn: parent
                    spacing: 8

                    Repeater {
                        model: CompositorAdapter.workspaces
                        delegate: Rectangle {
                            id: winWsDot
                            required property var modelData
                            readonly property bool isActive: !!(CompositorAdapter.activeWorkspace
                                && CompositorAdapter.activeWorkspace.id === winWsDot.modelData.id)

                            width: isActive ? 20 : 8
                            height: 8
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: isActive ? Theme.accent : Theme.inkFaint

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -8
                                hoverEnabled: false
                                onClicked: CompositorAdapter.focusWorkspace(winWsDot.modelData.id)
                            }
                        }
                    }
                }
            }

            // Active window title.
            Text {
                visible: !!(CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.title)
                width: Math.min(implicitWidth, 240)
                text: CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.title || "") : ""
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.Medium
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Center: clock + date button (opens CalendarPopover).
        Rectangle {
            anchors.centerIn: parent
            height: 30
            width: winClockText.implicitWidth + 20
            radius: Theme.radiusPill
            color: winClockArea.pressed ? Theme.surfacePress : "transparent"

            Text {
                id: winClockText
                anchors.centerIn: parent
                text: root.dateClockText
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: winClockArea
                anchors.fill: parent
                hoverEnabled: false
                onClicked: root.calendarRequested()
            }
        }

        // Right: compact mode toggle pill (returns to Fullscreen) + futaba OSK + status cluster.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Compact mode toggle pill -> returns to Tablet Fullscreen mode in one tap.
            Rectangle {
                height: 28
                width: modePillRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: modePillArea.pressed ? Theme.accent : Theme.surfaceTonal
                border.width: 1
                border.color: Theme.hairline
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: modePillRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: "󰖲"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "Windowed"
                        color: Theme.inkHi
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: modePillArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: Profile.setTabletDisplayMode("fullscreen")
                }
            }

            // futaba OSK toggle icon button.
            Rectangle {
                width: 36
                height: 32
                radius: Theme.radiusPill
                color: winOskArea.pressed ? Theme.surfacePress : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰌌"
                    color: Theme.inkHi
                    font.family: Theme.fontMono
                    font.pixelSize: 16
                }

                MouseArea {
                    id: winOskArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: CompositorAdapter.oskCommand("toggle")
                }
            }

            // Status cluster tap zone -> opens QuickSettingsShade.
            Rectangle {
                height: 32
                width: winStatusRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: winStatusArea.pressed ? Theme.surfacePress : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    id: winStatusRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        visible: root.tailscaleConnected
                        text: "󰖂"
                        color: Theme.ok
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "󰤨"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "󰂯"
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Row {
                        spacing: 4
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                            color: Theme.inkHi
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.powerService ? (root.powerService.percentage + "%") : "100%"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                MouseArea {
                    id: winStatusArea
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: root.quickSettingsRequested()
                }
            }
        }
    }
}
