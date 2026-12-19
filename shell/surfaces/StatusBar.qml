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
import "../core/SysmonModel.js" as SysmonModel
import "../compositor"
import "../components"
import "bar"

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
    property var brightnessService: null
    property var mprisService: null
    property var powerService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var customBarModuleService: null
    property var sysmonService: null

    // Wave 5 integration indicators (attos-jobs, recording, Tailscale).
    property int attosJobsCount: 0
    property bool attosJobsPreparingForShutdown: false
    property bool recordingActive: false
    property string recordingElapsedText: ""
    property bool tailscaleConnected: false
    property bool isHomeVisible: false
    property bool tabletPeekActive: false
    property bool anyShadeOpen: false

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
        if (modId === "sysmon") return modSysmonComp;
        if (modId === "clipboard") return modClipboardComp;
        if (modId === "brightness") return modBrightnessComp;
        if (modId === "osk") return modOskComp;
        if (modId === "power") return modPowerComp;
        return null;
    }

    signal launcherRequested()
    signal calendarRequested()
    signal notificationsRequested()
    signal quickSettingsRequested()
    signal controlCenterRequested()
    signal systemTabRequested()
    signal clipboardRequested()
    signal sessionMenuRequested()
    signal attosJobsRequested()
    signal tailscaleRequested()
    signal recorderToggleRequested()
    signal homeRequested()
    signal hotCornerTriggered(string action)

    readonly property bool barAtBottom: !Profile.isTablet && Config.bar && String(Config.bar.position || "top") === "bottom"

    anchors {
        top: !barAtBottom
        bottom: barAtBottom
        left: true
        right: true
    }

    readonly property var barState: BarLayoutModel.computeStatusBarState({
        showBar: monitorLayout.showBar,
        isTabletFullscreen: Profile.isTabletFullscreen,
        isHomeVisible: root.isHomeVisible,
        tabletPeekActive: root.tabletPeekActive,
        anyShadeOpen: root.anyShadeOpen,
        barHeight: root.implicitHeight
    })

    WlrLayershell.layer: root.barState.overlayLayer ? WlrLayer.Overlay : WlrLayer.Top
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

    visible: root.barState.visible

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
    exclusiveZone: root.barState.exclusiveZone

    Timer {
        id: tabletPeekTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (!root.anyShadeOpen) {
                root.tabletPeekActive = false;
            }
        }
    }

    onAnyShadeOpenChanged: {
        if (anyShadeOpen) {
            tabletPeekTimer.stop();
        } else if (tabletPeekActive && Profile.isTabletFullscreen && !isHomeVisible) {
            tabletPeekTimer.restart();
        }
    }

    onIsHomeVisibleChanged: {
        if (isHomeVisible) {
            hideBar();
        }
    }

    Connections {
        target: Profile
        function onIsTabletFullscreenChanged() {
            if (!Profile.isTabletFullscreen) {
                root.hideBar();
            }
        }
    }

    function peekBar() {
        if (!Profile.isTabletFullscreen || root.isHomeVisible) return;
        root.tabletPeekActive = true;
        if (!root.anyShadeOpen) {
            tabletPeekTimer.restart();
        } else {
            tabletPeekTimer.stop();
        }
    }

    function hideBar() {
        tabletPeekTimer.stop();
        root.tabletPeekActive = false;
    }

    function togglePeek() {
        if (!Profile.isTabletFullscreen || root.isHomeVisible) return;
        if (root.tabletPeekActive) {
            hideBar();
        } else {
            peekBar();
        }
    }

    function handleAction(action) {
        const act = String(action || "toggle").trim().toLowerCase();
        if (act === "peek" || act === "show") {
            peekBar();
        } else if (act === "hide") {
            hideBar();
        } else if (act === "toggle") {
            togglePeek();
        }
    }

    readonly property bool hideClockOnHome: !Config.bar || Config.bar.hideClockOnHome !== false
    readonly property bool showTabletHomeClock: !(Profile.isTabletFullscreen && root.isHomeVisible && hideClockOnHome)
    readonly property string configuredClockFormat: (Config.bar && typeof Config.bar.clockFormat === "string")
        ? Config.bar.clockFormat.trim()
        : ""

    property string clockText: ""
    property string dateClockText: ""

    function _updateClock() {
        const now = new Date();
        clockText = DateFormat.formatTime(now);
        dateClockText = (configuredClockFormat.length > 0 && configuredClockFormat !== "HH:mm")
            ? DateFormat.formatWithPattern(now, configuredClockFormat)
            : DateFormat.formatJaDateTime(now);
    }

    onConfiguredClockFormatChanged: _updateClock()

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
            anchors.top: root.barAtBottom ? parent.top : undefined
            anchors.bottom: root.barAtBottom ? undefined : parent.bottom
            height: 1
            color: Theme.hairline
        }
    }

    // ==================== DESKTOP / LAPTOP LAYOUT (GNOME 48) ====================
    Item {
        id: pcLayout
        anchors.fill: parent
        visible: !Profile.isTablet

        BarHotCorners {
            anchors.fill: parent
            targetScreen: root.screen
            showBar: root.monitorLayout.showBar
            barAtBottom: root.barAtBottom
            onHotCornerTriggered: function(action) { root.hotCornerTriggered(action); }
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

        BarModuleSlot {
            required property string modelData
            moduleId: modelData
            moduleComponent: root._componentForModule(modelData)
            customBarModuleService: root.customBarModuleService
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
            readonly property bool moduleVisible: root.filteredWorkspaces.length > 0
            spacing: 5
            height: 20

            WheelHandler {
                onWheel: function(event) {
                    if (event.angleDelta.y > 0) {
                        CompositorAdapter.stepWorkspace(-1);
                    } else if (event.angleDelta.y < 0) {
                        CompositorAdapter.stepWorkspace(1);
                    }
                }
            }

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
            readonly property bool moduleVisible: text.length > 0
            text: CompositorAdapter.activeToplevel ? String(CompositorAdapter.activeToplevel.title || "") : ""
            color: Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 260)
        }
    }

    Component {
        id: modClockComp
        Rectangle {
            readonly property bool moduleVisible: true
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
            readonly property bool moduleVisible: root.attosJobsCount > 0 || root.attosJobsPreparingForShutdown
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
            readonly property bool moduleVisible: !!(root.mprisService && root.mprisService.hasPlayer && root.mprisService.trackTitle.length > 0)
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
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: function(mouse) {
                    if (!root.mprisService) return;
                    if (mouse.button === Qt.RightButton) {
                        root.mprisService.next();
                    } else if (mouse.button === Qt.MiddleButton) {
                        root.mprisService.previous();
                    } else {
                        root.mprisService.togglePlaying();
                    }
                }
                onWheel: function(wheel) {
                    if (!root.mprisService || wheel.angleDelta.y === 0) return;
                    if (wheel.angleDelta.y > 0) {
                        root.mprisService.previous();
                    } else {
                        root.mprisService.next();
                    }
                }
            }
        }
    }

    Component {
        id: modRecordingComp
        Rectangle {
            readonly property bool moduleVisible: root.recordingActive
                && (!Config.integrations || !Config.integrations.recorder || Config.integrations.recorder.enabled !== false)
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
            readonly property bool moduleVisible: root.tailscaleConnected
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
            readonly property bool moduleVisible: trayRepeater.count > 0
            spacing: 4
            height: 22

            Repeater {
                id: trayRepeater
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
                                    trayDelegate.modelData.display(root, mapToItem(null, mouse.x, mouse.y).x, root.barAtBottom ? 0 : root.implicitHeight);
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
            readonly property bool moduleVisible: root.showPrivacyDot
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
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
                        if (root.notificationService) root.notificationService.toggleDnd();
                    } else {
                        root.notificationsRequested();
                    }
                }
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
            border.color: qsClusterArea.containsMouse ? Theme.hairlineTop : Theme.hairline

            Behavior on color {
                ColorAnimation { duration: Theme.motionFast }
            }

            Row {
                id: qsClusterRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: root.networkService ? root.networkService.iconText : "󰤨"
                    color: (root.networkService && !root.networkService.connected && !root.networkService.wiredConnected)
                        ? Theme.inkFaint
                        : Theme.ink
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                    color: (!root.bluetoothService || !root.bluetoothService.enabled)
                        ? Theme.inkFaint
                        : ((root.bluetoothService.connectedDevices && root.bluetoothService.connectedDevices.length > 0)
                            ? Theme.inkHi
                            : Theme.inkMuted)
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
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: function(mouse) {
                    if (mouse.button === Qt.MiddleButton) {
                        if (root.audioService) root.audioService.toggleMute();
                    } else {
                        root.controlCenterRequested();
                    }
                }
                onWheel: function(wheel) {
                    if (root.audioService && wheel.angleDelta.y !== 0) {
                        root.audioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                    }
                }
            }
        }
    }

    Component {
        id: modSysmonComp
        Rectangle {
            id: sysmonPill
            readonly property var cfg: (Config.bar && Config.bar.sysmon) ? Config.bar.sysmon : ({})
            readonly property string pillText: root.sysmonService
                ? SysmonModel.formatCompactPill(
                    {
                        cpuPercent: root.sysmonService.cpuPercent,
                        memPercent: root.sysmonService.memPercent,
                        tempCelsius: root.sysmonService.tempCelsius
                    },
                    {
                        showCpu: cfg.showCpu !== false,
                        showMemory: cfg.showMemory !== false,
                        showTemp: cfg.showTemp !== false
                    }
                )
                : ""
            readonly property bool highLoad: !!(root.sysmonService && (
                (cfg.showCpu !== false && root.sysmonService.cpuPercent >= 85)
                || (cfg.showMemory !== false && root.sysmonService.memPercent >= 85)
                || (cfg.showTemp !== false && root.sysmonService.tempCelsius >= 85)
            ))
            readonly property bool moduleVisible: root.sysmonService !== null && pillText.length > 0

            height: 24
            implicitHeight: 24
            implicitWidth: sysmonLbl.implicitWidth + 16
            width: implicitWidth
            radius: Theme.radiusPill
            color: sysmonArea.pressed
                ? Theme.surfacePress
                : (sysmonArea.containsMouse ? Theme.surfaceHigh : Theme.surfaceTonal)
            border.width: 1
            border.color: highLoad
                ? Theme.accent
                : (sysmonArea.containsMouse ? Theme.hairlineTop : Theme.hairline)

            Text {
                id: sysmonLbl
                anchors.centerIn: parent
                text: sysmonPill.pillText
                color: sysmonPill.highLoad ? "#D97706" : Theme.ink
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.Medium
            }

            MouseArea {
                id: sysmonArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.systemTabRequested()
            }
        }
    }

    Component {
        id: modClipboardComp
        IconButton {
            readonly property bool moduleVisible: true
            iconText: "󰅌"
            variant: "ghost"
            buttonSize: 28
            implicitWidth: 28
            implicitHeight: 28
            accessibleLabel: "Clipboard"
            onClicked: root.clipboardRequested()
        }
    }

    Component {
        id: modBrightnessComp
        Rectangle {
            id: brightnessPill
            readonly property bool moduleVisible: !!(root.brightnessService && root.brightnessService.available)
            readonly property real level: root.brightnessService ? root.brightnessService.brightness : 0.7
            readonly property string iconGlyph: level < 0.34 ? "󰃞" : (level < 0.67 ? "󰃟" : "󰃠")

            height: 24
            implicitHeight: 24
            implicitWidth: brightRow.implicitWidth + 14
            width: implicitWidth
            radius: Theme.radiusPill
            color: brightArea.pressed
                ? Theme.surfacePress
                : (brightArea.containsMouse ? Theme.surfaceTonal : "transparent")

            Row {
                id: brightRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: brightnessPill.iconGlyph
                    color: Theme.ink
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: Math.round(brightnessPill.level * 100) + "%"
                    color: Theme.inkMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: brightArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.controlCenterRequested()
                onWheel: function(wheel) {
                    if (root.brightnessService) {
                        const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        root.brightnessService.stepBrightness(delta);
                    }
                }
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
                        text: root.networkService ? root.networkService.iconText : "󰤨"
                        color: (root.networkService && !root.networkService.connected && !root.networkService.wiredConnected)
                            ? Theme.inkFaint
                            : Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                        color: (!root.bluetoothService || !root.bluetoothService.enabled)
                            ? Theme.inkFaint
                            : ((root.bluetoothService.connectedDevices && root.bluetoothService.connectedDevices.length > 0)
                                ? Theme.inkHi
                                : Theme.inkMuted)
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
                        text: root.networkService ? root.networkService.iconText : "󰤨"
                        color: (root.networkService && !root.networkService.connected && !root.networkService.wiredConnected)
                            ? Theme.inkFaint
                            : Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                        color: (!root.bluetoothService || !root.bluetoothService.enabled)
                            ? Theme.inkFaint
                            : ((root.bluetoothService.connectedDevices && root.bluetoothService.connectedDevices.length > 0)
                                ? Theme.inkHi
                                : Theme.inkMuted)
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

    // Privacy indicator popover explicitly bound to root.screen (multi-monitor fix).
    BarPrivacyPopover {
        screen: root.screen
        open: root.privacyPopoverOpen
        showPrivacyDot: root.showPrivacyDot
        privacyState: root.privacyState
        audioService: root.audioService
        barHeight: root.implicitHeight
        barAtBottom: root.barAtBottom
        onCloseRequested: root.privacyPopoverOpen = false
        onRecorderToggleRequested: root.recorderToggleRequested()
    }
}
