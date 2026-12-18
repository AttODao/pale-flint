pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import "../core"
import "../core/PrivacyModel.js" as PrivacyModel
import "../core/DateFormat.js" as DateFormat
import "../core/BarLayoutModel.js" as BarLayoutModel
import "../core/MonitorLayoutModel.js" as MonitorLayout
import "../core/GestureBindingsModel.js" as GestureBindings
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
    property var customBarModuleService: null

    // Wave 5 integration indicators (attos-jobs, recording, Tailscale).
    property int attosJobsCount: 0
    property bool attosJobsPreparingForShutdown: false
    property bool recordingActive: false
    property string recordingElapsedText: ""
    property bool tailscaleConnected: false
    property bool isHomeVisible: false

    readonly property var customModuleNames: (Config.bar && Config.bar.customModules && typeof Config.bar.customModules === "object")
        ? Object.keys(Config.bar.customModules)
        : []

    readonly property var pcLeftModules: BarLayoutModel.resolveSlotModules(
        (Config.bar && Config.bar.modules) ? Config.bar.modules.left : null,
        BarLayoutModel.DEFAULT_LEFT,
        customModuleNames,
        { isTabletFullscreen: false }
    )

    readonly property var pcCenterModules: BarLayoutModel.resolveSlotModules(
        (Config.bar && Config.bar.modules) ? Config.bar.modules.center : null,
        BarLayoutModel.DEFAULT_CENTER,
        customModuleNames,
        { isTabletFullscreen: false }
    )

    readonly property var pcRightModules: BarLayoutModel.resolveSlotModules(
        (Config.bar && Config.bar.modules) ? Config.bar.modules.right : null,
        BarLayoutModel.DEFAULT_RIGHT,
        customModuleNames,
        { isTabletFullscreen: false }
    )

    readonly property var tabletCustomModules: {
        const all = [];
        const slots = [
            (Config.bar && Config.bar.modules) ? Config.bar.modules.left : null,
            (Config.bar && Config.bar.modules) ? Config.bar.modules.center : null,
            (Config.bar && Config.bar.modules) ? Config.bar.modules.right : null
        ];
        for (let s = 0; s < slots.length; s++) {
            const resolved = BarLayoutModel.resolveSlotModules(
                slots[s], [], customModuleNames, { isTabletFullscreen: true }
            );
            for (let i = 0; i < resolved.length; i++) {
                if (resolved[i].indexOf("custom:") === 0 && all.indexOf(resolved[i]) === -1) {
                    all.push(resolved[i]);
                }
            }
        }
        return all;
    }

    function _componentForModule(modId) {
        if (modId === "launcher") return modLauncherComp;
        if (modId === "workspaces") return modWorkspacesComp;
        if (modId === "windowTitle") return modWindowTitleComp;
        if (modId === "clock") return modClockComp;
        if (modId === "attosJobs") return modAttosJobsComp;
        if (modId === "mpris") return modMprisComp;
        if (modId === "recording") return modRecordingComp;
        if (modId === "tailscale") return modTailscaleComp;
        if (modId === "tray") return modTrayComp;
        if (modId === "privacy") return modPrivacyComp;
        if (modId === "notifications") return modNotificationsComp;
        if (modId === "systemCluster") return modSystemClusterComp;
        if (modId === "osk") return modOskComp;
        if (modId === "power") return modPowerComp;
        return null;
    }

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

    readonly property string outputName: (screen && screen.name) ? String(screen.name) : ""
    readonly property var monitorLayout: MonitorLayout.resolveMonitorConfig(
        outputName,
        Config.monitors,
        { showBar: true, showDock: true, workspaceFilter: "all", compactBar: false }
    )
    readonly property var filteredWorkspaces: MonitorLayout.filterWorkspacesForMonitor(
        CompositorAdapter.workspaces,
        root.outputName,
        root.monitorLayout.workspaceFilter
    )

    visible: monitorLayout.showBar

    readonly property bool privacyIndicatorEnabled: !Config.bar || Config.bar.privacyIndicator !== false
    readonly property var privacyState: PrivacyModel.evaluatePrivacy(
        root.audioService ? root.audioService.captureStreams : [],
        root.recordingActive
    )
    readonly property bool showPrivacyDot: privacyIndicatorEnabled && privacyState.active
    property bool privacyPopoverOpen: false

    readonly property int configuredBarHeight: (Config.bar && typeof Config.bar.height === "number" && Config.bar.height > 0)
        ? Config.bar.height
        : 36
    implicitHeight: Profile.isTablet
        ? 40
        : (monitorLayout.compactBar ? Math.max(28, configuredBarHeight - 8) : configuredBarHeight)
    exclusiveZone: visible ? implicitHeight : 0

    readonly property var resolvedHotCorners: GestureBindings.resolveHotCorners(Config.bar ? Config.bar.hotCorners : null)
    readonly property int hotCornerDelayMs: (Config.bar && Config.bar.hotCorners && typeof Config.bar.hotCorners.delayMs === "number")
        ? Math.max(0, Math.round(Config.bar.hotCorners.delayMs))
        : 150
    readonly property string topLeftHotCornerAction: Profile.isTablet ? "none" : resolvedHotCorners.topLeft
    readonly property string topRightHotCornerAction: Profile.isTablet ? "none" : resolvedHotCorners.topRight
    readonly property string bottomLeftHotCornerAction: Profile.isTablet ? "none" : resolvedHotCorners.bottomLeft
    readonly property string bottomRightHotCornerAction: Profile.isTablet ? "none" : resolvedHotCorners.bottomRight
    readonly property bool topLeftHotCornerEnabled: !Profile.isTablet && GestureBindings.resolveAction(topLeftHotCornerAction).kind !== "none"
    readonly property bool topRightHotCornerEnabled: !Profile.isTablet && GestureBindings.resolveAction(topRightHotCornerAction).kind !== "none"
    readonly property bool bottomLeftHotCornerEnabled: !Profile.isTablet && GestureBindings.resolveAction(bottomLeftHotCornerAction).kind !== "none"
    readonly property bool bottomRightHotCornerEnabled: !Profile.isTablet && GestureBindings.resolveAction(bottomRightHotCornerAction).kind !== "none"

    readonly property bool hideClockOnHome: !Config.bar || Config.bar.hideClockOnHome !== false
    readonly property bool showTabletHomeClock: !(Profile.isTabletFullscreen && root.isHomeVisible && hideClockOnHome)

    property string clockText: ""
    property string dateClockText: ""

    function _updateClock() {
        const now = new Date();
        clockText = DateFormat.formatTime(now);
        dateClockText = DateFormat.formatJaDateTime(now);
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

        // Top-left hot corner (pointer-only, configurable dwell).
        MouseArea {
            id: topLeftHotCornerArea
            anchors.left: parent.left
            anchors.top: parent.top
            width: 4
            height: 4
            hoverEnabled: true
            enabled: root.topLeftHotCornerEnabled
            onEntered: topLeftHotCornerTimer.restart()
            onExited: topLeftHotCornerTimer.stop()
        }

        Timer {
            id: topLeftHotCornerTimer
            interval: root.hotCornerDelayMs
            repeat: false
            onTriggered: {
                if (root.topLeftHotCornerEnabled) {
                    root.hotCornerTriggered(root.topLeftHotCornerAction);
                }
            }
        }

        // Top-right hot corner (pointer-only, configurable dwell).
        MouseArea {
            id: topRightHotCornerArea
            anchors.right: parent.right
            anchors.top: parent.top
            width: 4
            height: 4
            hoverEnabled: true
            enabled: root.topRightHotCornerEnabled
            onEntered: topRightHotCornerTimer.restart()
            onExited: topRightHotCornerTimer.stop()
        }

        Timer {
            id: topRightHotCornerTimer
            interval: root.hotCornerDelayMs
            repeat: false
            onTriggered: {
                if (root.topRightHotCornerEnabled) {
                    root.hotCornerTriggered(root.topRightHotCornerAction);
                }
            }
        }

        // Left: Dynamic modules from Config.bar.modules.left (default: launcher, workspaces, windowTitle).
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: root.pcLeftModules
                delegate: barModuleSlotDelegate
            }
        }

        // Center: Dynamic modules from Config.bar.modules.center (default: clock).
        Row {
            anchors.centerIn: parent
            spacing: 8

            Repeater {
                model: root.pcCenterModules
                delegate: barModuleSlotDelegate
            }
        }

        // Right: Dynamic modules from Config.bar.modules.right.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: root.pcRightModules
                delegate: barModuleSlotDelegate
            }
        }
    }

    // ==================== MODULAR BAR SLOT DELEGATE & COMPONENTS ====================
    Component {
        id: barModuleSlotDelegate

        Item {
            id: modSlot
            required property string modelData
            readonly property bool isCustom: modelData.indexOf("custom:") === 0
            readonly property string customName: isCustom ? modelData.slice(7) : ""
            readonly property var customData: (isCustom && root.customBarModuleService)
                ? root.customBarModuleService.moduleOutput(customName)
                : null
            readonly property bool customVisible: isCustom && customData !== null
                && (String(customData.text || "").length > 0 || String(customData.icon || "").length > 0)
            readonly property real loadedW: modLoader.item
                ? (modLoader.item.implicitWidth > 0 ? modLoader.item.implicitWidth : modLoader.item.width)
                : 0
            readonly property real loadedH: modLoader.item
                ? (modLoader.item.implicitHeight > 0 ? modLoader.item.implicitHeight : modLoader.item.height)
                : 0

            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            visible: isCustom ? customVisible : (modLoader.item ? modLoader.item.visible : false)
            implicitWidth: isCustom ? (customVisible ? customPill.implicitWidth : 0) : loadedW
            implicitHeight: isCustom ? (customVisible ? customPill.implicitHeight : 0) : loadedH
            width: visible ? implicitWidth : 0
            height: visible ? implicitHeight : 0

            Loader {
                id: modLoader
                active: !modSlot.isCustom
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: modSlot.isCustom ? null : root._componentForModule(modSlot.modelData)
            }

            Rectangle {
                id: customPill
                visible: modSlot.customVisible
                anchors.verticalCenter: parent.verticalCenter
                height: 24
                implicitWidth: customPillRow.implicitWidth + 16
                implicitHeight: 24
                width: implicitWidth
                radius: 12
                color: customPillArea.pressed
                    ? Theme.surfacePress
                    : (customPillArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
                border.width: 1
                border.color: customPillArea.containsMouse ? Theme.hairlineStrong : Theme.hairline

                Row {
                    id: customPillRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        visible: !!(modSlot.customData && String(modSlot.customData.icon || "").length > 0)
                        text: modSlot.customData ? String(modSlot.customData.icon || "") : ""
                        color: Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(12)
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: !!(modSlot.customData && String(modSlot.customData.text || "").length > 0)
                        text: modSlot.customData ? String(modSlot.customData.text || "") : ""
                        color: Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: customPillArea
                    anchors.fill: parent
                    hoverEnabled: !Profile.isTablet
                    enabled: !!(modSlot.customData && modSlot.customData.clickable)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.customBarModuleService) {
                            root.customBarModuleService.triggerClick(modSlot.customName);
                        }
                    }
                }
            }
        }
    }

    Component {
        id: modLauncherComp
        IconButton {
            iconText: "󰀻"
            variant: "ghost"
            buttonSize: 28
            implicitWidth: 28
            implicitHeight: 28
            accessibleLabel: "Launcher"
            onClicked: root.launcherRequested()
        }
    }

    Component {
        id: modWorkspacesComp
        Row {
            spacing: 5
            height: 20

            Repeater {
                model: root.filteredWorkspaces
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

                    Behavior on width { NumberAnimation { duration: Theme.motionFast } }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        onClicked: CompositorAdapter.focusWorkspace(pcWsDot.modelData.id)
                    }
                }
            }
        }
    }

    Component {
        id: modWindowTitleComp
        Text {
            text: CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.title || "") : ""
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 260)
            visible: text.length > 0
        }
    }

    Component {
        id: modClockComp
        Rectangle {
            height: 26
            implicitHeight: 26
            implicitWidth: pcClockLabel.implicitWidth + 20
            width: implicitWidth
            radius: Theme.radiusPill
            color: pcClockArea.pressed ? Theme.surfacePress : (pcClockArea.containsMouse ? Theme.surfaceTonal : "transparent")

            Text {
                id: pcClockLabel
                anchors.centerIn: parent
                text: root.dateClockText
                color: Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                font.weight: Font.Medium
            }

            MouseArea {
                id: pcClockArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.calendarRequested()
            }
        }
    }

    Component {
        id: modAttosJobsComp
        Rectangle {
            visible: root.attosJobsCount > 0 || root.attosJobsPreparingForShutdown
            height: 22
            implicitHeight: 22
            implicitWidth: jobsRow.implicitWidth + 14
            width: implicitWidth
            radius: Theme.radiusPill
            color: root.attosJobsPreparingForShutdown ? Theme.danger : Theme.accent

            Row {
                id: jobsRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: "󰑓"
                    color: Theme.accentFg
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                }
                Text {
                    text: String(root.attosJobsCount)
                    color: Theme.accentFg
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.attosJobsRequested()
            }
        }
    }

    Component {
        id: modMprisComp
        Rectangle {
            visible: !!(root.mprisService && root.mprisService.hasPlayer && root.mprisService.trackTitle.length > 0)
            height: 24
            implicitHeight: 24
            implicitWidth: Math.min(180, mprisRow.implicitWidth + 16)
            width: implicitWidth
            radius: Theme.radiusPill
            color: Theme.surfaceTonal
            border.width: 1
            border.color: Theme.hairline

            Row {
                id: mprisRow
                anchors.centerIn: parent
                spacing: 5
                Text {
                    text: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                    color: Theme.inkHi
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: root.mprisService ? root.mprisService.trackTitle : ""
                    color: Theme.ink
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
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
    }

    Component {
        id: modRecordingComp
        Rectangle {
            visible: root.recordingActive
            height: 22
            implicitHeight: 22
            implicitWidth: recRow.implicitWidth + 14
            width: implicitWidth
            radius: Theme.radiusPill
            color: Theme.dangerBg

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
                    font.pixelSize: Theme.px(11)
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.recorderToggleRequested()
            }
        }
    }

    Component {
        id: modTailscaleComp
        Item {
            visible: root.tailscaleConnected
            width: 24
            height: 24
            implicitWidth: 24
            implicitHeight: 24

            Text {
                anchors.centerIn: parent
                text: "󰖂"
                color: Theme.ok
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(13)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.tailscaleRequested()
            }
        }
    }

    Component {
        id: modTrayComp
        Row {
            spacing: 4
            height: 22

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
    }

    Component {
        id: modPrivacyComp
        Item {
            visible: root.showPrivacyDot
            width: 28
            height: 28
            implicitWidth: 28
            implicitHeight: 28

            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: root.privacyState.dotColor || "#D97706"
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.privacyPopoverOpen = !root.privacyPopoverOpen
            }
        }
    }

    Component {
        id: modNotificationsComp
        Rectangle {
            height: 26
            implicitHeight: 26
            implicitWidth: bellRow.implicitWidth + 14
            width: implicitWidth
            radius: Theme.radiusPill
            color: bellArea.pressed ? Theme.surfacePress : (bellArea.containsMouse ? Theme.surfaceTonal : "transparent")

            Row {
                id: bellRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                    color: (root.notificationService && root.notificationService.unreadCount > 0) ? Theme.inkHi : Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    visible: !!(root.notificationService && root.notificationService.unreadCount > 0)
                    text: root.notificationService ? String(root.notificationService.unreadCount) : ""
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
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
    }

    Component {
        id: modSystemClusterComp
        Rectangle {
            height: 26
            implicitHeight: 26
            implicitWidth: qsClusterRow.implicitWidth + 20
            width: implicitWidth
            radius: 13
            color: qsClusterArea.pressed
                ? Theme.surfacePress
                : (qsClusterArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
            border.width: 1
            border.color: qsClusterArea.containsMouse ? Theme.hairlineStrong : Theme.hairline

            Behavior on color {
                ColorAnimation { duration: Theme.motionFast }
            }

            Row {
                id: qsClusterRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: "󰤨"
                    color: Theme.ink
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "󰂯"
                    color: Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                    color: Theme.ink
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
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
                        font.pixelSize: Theme.px(13)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.powerService ? (root.powerService.percentage + "%") : ""
                        color: Theme.inkMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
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
    }

    Component {
        id: modOskComp
        IconButton {
            iconText: "󰌌"
            variant: "ghost"
            buttonSize: 28
            implicitWidth: 28
            implicitHeight: 28
            accessibleLabel: "On-Screen Keyboard"
            onClicked: CompositorAdapter.oskCommand("toggle")
        }
    }

    Component {
        id: modPowerComp
        IconButton {
            iconText: "󰐥"
            variant: "ghost"
            buttonSize: 28
            implicitWidth: 28
            implicitHeight: 28
            accessibleLabel: "Session"
            onClicked: root.sessionMenuRequested()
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
                    visible: root.showTabletHomeClock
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

        // Right: custom bar pills + futaba OSK toggle + status cluster (Tailscale, Wi-Fi, BT, Volume, Battery %).
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: root.tabletCustomModules
                delegate: barModuleSlotDelegate
            }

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

            // Privacy indicator dot (Mic / Screen Recording active).
            Item {
                visible: root.showPrivacyDot
                width: 40
                height: 40
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 4
                    color: root.privacyState.dotColor || "#D97706"
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: root.privacyPopoverOpen = !root.privacyPopoverOpen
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

        // Right: custom bar pills + compact mode toggle pill (returns to Fullscreen) + futaba OSK + status cluster.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: root.tabletCustomModules
                delegate: barModuleSlotDelegate
            }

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

            // Privacy indicator dot (Mic / Screen Recording active).
            Item {
                visible: root.showPrivacyDot
                width: 40
                height: 40
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 4
                    color: root.privacyState.dotColor || "#D97706"
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: false
                    onClicked: root.privacyPopoverOpen = !root.privacyPopoverOpen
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

    // Minimal privacy indicator popover listing active mic/recording sources with quick actions.
    PanelWindow {
        id: privacyPopover
        visible: root.privacyPopoverOpen && root.showPrivacyDot

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-privacy-popover"
        color: "transparent"

        PopupScrim {
            anchors.fill: parent
            active: privacyPopover.visible
            onDismissed: root.privacyPopoverOpen = false
        }

        Item {
            anchors.fill: parent
            focus: privacyPopover.visible
            Keys.onEscapePressed: root.privacyPopoverOpen = false

            Surface {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: root.implicitHeight + 8
                anchors.rightMargin: 16
                width: 280
                height: privacyCol.implicitHeight + 28
                radius: Theme.radiusLg
                elevation: "panel"

                Column {
                    id: privacyCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    Row {
                        spacing: 8

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: root.privacyState.dotColor || "#D97706"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: root.privacyState.screenActive ? "Recording Active" : "Microphone Active"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Repeater {
                        model: root.privacyState.entries || []

                        delegate: Rectangle {
                            id: privEntry
                            required property var modelData
                            width: privacyCol.width
                            height: 34
                            radius: Theme.radiusSm
                            color: Theme.surfaceTonal

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: privEntry.modelData.kind === "screen" ? "󰑋" : "󰍬"
                                    color: privEntry.modelData.kind === "screen" ? "#DC2626" : "#D97706"
                                    font.family: Theme.fontMono
                                    font.pixelSize: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: String(privEntry.modelData.label || "")
                                    color: Theme.ink
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    width: parent.width - 28
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            visible: root.privacyState.micActive && root.audioService !== null
                            height: 36
                            width: root.privacyState.screenActive ? Math.floor((parent.width - 8) / 2) : parent.width
                            radius: Theme.radiusPill
                            color: muteMicArea.pressed ? Theme.surfacePress : Theme.surfaceTonal
                            border.width: 1
                            border.color: Theme.hairline

                            Text {
                                anchors.centerIn: parent
                                text: (root.audioService && root.audioService.sourceMuted) ? "Unmute Mic" : "Mute Mic"
                                color: Theme.inkHi
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: muteMicArea
                                anchors.fill: parent
                                onClicked: {
                                    if (root.audioService) root.audioService.toggleMicMute();
                                }
                            }
                        }

                        Rectangle {
                            visible: root.privacyState.screenActive
                            height: 36
                            width: (root.privacyState.micActive && root.audioService !== null) ? Math.floor((parent.width - 8) / 2) : parent.width
                            radius: Theme.radiusPill
                            color: stopRecArea.pressed ? Theme.surfacePress : "#DC2626"

                            Text {
                                anchors.centerIn: parent
                                text: "Stop Recording"
                                color: "#FFFFFF"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: stopRecArea
                                anchors.fill: parent
                                onClicked: {
                                    root.privacyPopoverOpen = false;
                                    root.recorderToggleRequested();
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom-left hot corner (pointer-only, configurable dwell, C6).
    PanelWindow {
        id: bottomLeftHotCornerWindow
        screen: root.screen
        visible: root.bottomLeftHotCornerEnabled
        anchors {
            bottom: true
            left: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-bl"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.bottomLeftHotCornerEnabled
            onEntered: bottomLeftHotCornerTimer.restart()
            onExited: bottomLeftHotCornerTimer.stop()
        }

        Timer {
            id: bottomLeftHotCornerTimer
            interval: root.hotCornerDelayMs
            repeat: false
            onTriggered: {
                if (root.bottomLeftHotCornerEnabled) {
                    root.hotCornerTriggered(root.bottomLeftHotCornerAction);
                }
            }
        }
    }

    // Bottom-right hot corner (pointer-only, configurable dwell, C6).
    PanelWindow {
        id: bottomRightHotCornerWindow
        screen: root.screen
        visible: root.bottomRightHotCornerEnabled
        anchors {
            bottom: true
            right: true
        }
        implicitWidth: 4
        implicitHeight: 4
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pale-flint-hotcorner-br"
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.bottomRightHotCornerEnabled
            onEntered: bottomRightHotCornerTimer.restart()
            onExited: bottomRightHotCornerTimer.stop()
        }

        Timer {
            id: bottomRightHotCornerTimer
            interval: root.hotCornerDelayMs
            repeat: false
            onTriggered: {
                if (root.bottomRightHotCornerEnabled) {
                    root.hotCornerTriggered(root.bottomRightHotCornerAction);
                }
            }
        }
    }
}
