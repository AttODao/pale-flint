pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/PrivacyModel.js" as PrivacyModel
import "../core/DateFormat.js" as DateFormat
import "../core/BarLayoutModel.js" as BarLayoutModel
import "../core/MonitorLayoutModel.js" as MonitorLayout
import "../compositor"
import "bar"
import "bar/modules"

// Unified adaptive top StatusBar rendering PC, tablet fullscreen, and tablet windowed
// layouts through one modular slot renderer backed by shell/surfaces/bar/modules/*.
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

    property int attosJobsCount: 0
    property bool attosJobsPreparingForShutdown: false
    property bool recordingActive: false
    property string recordingElapsedText: ""
    property bool tailscaleConnected: false
    property bool isHomeVisible: false
    property bool tabletPeekActive: false
    property bool anyShadeOpen: false
    property bool gameModeActive: false
    property bool trueFullscreenActive: false
    property bool hasActiveToplevel: false
    property bool multitaskActive: false

    signal launcherRequested()
    signal calendarRequested()
    signal notificationsRequested()
    signal quickSettingsRequested()
    signal notificationsPullRequested()
    signal quickSettingsPullRequested()
    signal controlCenterRequested()
    signal systemTabRequested()
    signal clipboardRequested()
    signal sessionMenuRequested()
    signal attosJobsRequested()
    signal tailscaleRequested()
    signal recorderToggleRequested()
    signal homeRequested()
    signal multitaskRequested()
    signal hotCornerTriggered(string action)

    readonly property var customModuleNames: (Config.bar && Config.bar.customModules && typeof Config.bar.customModules === "object")
        ? Object.keys(Config.bar.customModules)
        : []

    readonly property var profileSlots: BarLayoutModel.defaultSlotsForProfile(
        Profile.isTabletFullscreen,
        Profile.isTabletWindowed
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
                slots[s], [], customModuleNames, { isTabletFullscreen: Profile.isTabletFullscreen }
            );
            for (let i = 0; i < resolved.length; i++) {
                if (resolved[i].indexOf("custom:") === 0 && all.indexOf(resolved[i]) === -1) {
                    all.push(resolved[i]);
                }
            }
        }
        return all;
    }

    readonly property var leftModules: Profile.isTablet
        ? profileSlots.left
        : BarLayoutModel.resolveSlotModules(
            (Config.bar && Config.bar.modules) ? Config.bar.modules.left : null,
            profileSlots.left,
            customModuleNames,
            { isTabletFullscreen: false }
        )

    readonly property var centerModules: Profile.isTablet
        ? profileSlots.center
        : BarLayoutModel.resolveSlotModules(
            (Config.bar && Config.bar.modules) ? Config.bar.modules.center : null,
            profileSlots.center,
            customModuleNames,
            { isTabletFullscreen: false }
        )

    readonly property var rightModules: Profile.isTablet
        ? tabletCustomModules.concat(profileSlots.right)
        : BarLayoutModel.resolveSlotModules(
            (Config.bar && Config.bar.modules) ? Config.bar.modules.right : null,
            profileSlots.right,
            customModuleNames,
            { isTabletFullscreen: false }
        )

    readonly property var _moduleComponents: ({
        launcher: modLauncherComp,
        workspaces: modWorkspacesComp,
        windowTitle: modWindowTitleComp,
        clock: modClockComp,
        attosJobs: modAttosJobsComp,
        mpris: modMprisComp,
        recording: modRecordingComp,
        tailscale: modTailscaleComp,
        tray: modTrayComp,
        privacy: modPrivacyComp,
        notifications: modNotificationsComp,
        systemCluster: modSystemClusterComp,
        sysmon: modSysmonComp,
        clipboard: modClipboardComp,
        brightness: modBrightnessComp,
        osk: modOskComp,
        windowedBadge: modWindowedBadgeComp,
        power: modPowerComp
    })

    function _componentForModule(modId) {
        const canonical = BarLayoutModel.normalizeModuleId(modId);
        return Object.prototype.hasOwnProperty.call(_moduleComponents, canonical)
            ? _moduleComponents[canonical]
            : null;
    }

    readonly property bool barAtBottom: !Profile.isTablet && Config.bar && String(Config.bar.position || "top") === "bottom"

    anchors {
        top: !barAtBottom
        bottom: barAtBottom
        left: true
        right: true
    }

    readonly property bool tabletAlwaysVisible: !!(Config.bar && Config.bar.tabletAlwaysVisible === true)
    readonly property bool tabletReserveSpace: !Config.bar || Config.bar.tabletReserveSpace !== false
    readonly property int tabletSlimHeight: (Config.bar && typeof Config.bar.tabletSlimHeight === "number" && Config.bar.tabletSlimHeight > 0)
        ? Config.bar.tabletSlimHeight
        : 28
    readonly property int tabletHorizontalMargin: (Config.bar && typeof Config.bar.tabletHorizontalMargin === "number" && Config.bar.tabletHorizontalMargin >= 0)
        ? Config.bar.tabletHorizontalMargin
        : 20
    readonly property bool useTabletSlimBar: Profile.isTabletFullscreen && root.tabletAlwaysVisible

    readonly property var barState: BarLayoutModel.computeStatusBarState({
        showBar: monitorLayout.showBar,
        isTabletFullscreen: Profile.isTabletFullscreen,
        isHomeVisible: root.isHomeVisible,
        tabletPeekActive: root.tabletPeekActive,
        anyShadeOpen: root.anyShadeOpen,
        tabletAlwaysVisible: root.tabletAlwaysVisible,
        tabletReserveSpace: root.tabletReserveSpace,
        gameModeActive: root.gameModeActive,
        trueFullscreenActive: root.trueFullscreenActive,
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
        ? (root.useTabletSlimBar ? root.tabletSlimHeight : 40)
        : (monitorLayout.compactBar ? Math.max(28, configuredBarHeight - 8) : configuredBarHeight)
    exclusiveZone: root.barState.exclusiveZone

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

    function peekBar() {
        if (!Profile.isTabletFullscreen || root.isHomeVisible) return;
        root.tabletPeekActive = true;
        if (!root.anyShadeOpen) tabletPeekTimer.restart();
        else tabletPeekTimer.stop();
    }

    function hideBar() {
        tabletPeekTimer.stop();
        root.tabletPeekActive = false;
    }

    function togglePeek() {
        if (!Profile.isTabletFullscreen || root.isHomeVisible) return;
        if (root.tabletPeekActive) hideBar();
        else peekBar();
    }

    function handleAction(action) {
        const act = String(action || "toggle").trim().toLowerCase();
        if (act === "peek" || act === "show") peekBar();
        else if (act === "hide") hideBar();
        else if (act === "toggle") togglePeek();
    }

    onConfiguredClockFormatChanged: _updateClock()
    Component.onCompleted: _updateClock()

    onAnyShadeOpenChanged: {
        if (anyShadeOpen) tabletPeekTimer.stop();
        else if (tabletPeekActive && Profile.isTabletFullscreen && !isHomeVisible) tabletPeekTimer.restart();
    }

    onIsHomeVisibleChanged: if (isHomeVisible) hideBar()

    Connections {
        target: Profile
        function onIsTabletFullscreenChanged() {
            if (!Profile.isTabletFullscreen) root.hideBar();
        }
    }

    Timer {
        id: tabletPeekTimer
        interval: 4000
        repeat: false
        onTriggered: if (!root.anyShadeOpen) root.tabletPeekActive = false
    }

    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: root._updateClock()
    }

    Rectangle {
        anchors.fill: parent
        color: Profile.isTabletFullscreen
            ? (root.isHomeVisible ? "transparent" : Theme.surfaceSolid)
            : (Profile.isTabletWindowed ? Theme.surfaceSolid : Theme.surface)

        Rectangle {
            visible: !(Profile.isTabletFullscreen && root.isHomeVisible)
            anchors.left: parent.left
            anchors.right: parent.right
            y: root.barAtBottom ? 0 : (parent.height - height)
            height: 1
            color: Theme.hairline
        }
    }

    Item {
        id: barContent
        anchors.fill: parent

        Item {
            id: pullDownZone
            anchors.fill: parent
            visible: Profile.isTablet

            property bool triggered: false
            property real pressX: 0

            function _maybeTrigger() {
                if (!pullDownDrag.active || pullDownZone.triggered) {
                    return;
                }
                const dy = Math.max(0, pullDownDrag.activeTranslation.y);
                const action = BarLayoutModel.classifyTopEdgePull(
                    pullDownZone.pressX,
                    pullDownZone.width,
                    dy
                );
                if (action === "quick-settings") {
                    pullDownZone.triggered = true;
                    root.quickSettingsPullRequested();
                } else if (action === "notifications") {
                    pullDownZone.triggered = true;
                    root.notificationsPullRequested();
                }
            }

            DragHandler {
                id: pullDownDrag
                enabled: Profile.isTablet
                target: null
                xAxis.enabled: false
                yAxis.enabled: true
                dragThreshold: 6
                acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                onActiveChanged: {
                    if (active) {
                        pullDownZone.triggered = false;
                        pullDownZone.pressX = centroid.pressPosition.x;
                        pullDownZone._maybeTrigger();
                    } else {
                        pullDownZone.triggered = false;
                    }
                }

                onActiveTranslationChanged: pullDownZone._maybeTrigger()

                onCanceled: {
                    pullDownZone.triggered = false;
                }
            }
        }

        BarHotCorners {
            anchors.fill: parent
            visible: !Profile.isTablet
            targetScreen: root.screen
            showBar: root.monitorLayout.showBar
            barAtBottom: root.barAtBottom
            onHotCornerTriggered: function(action) { root.hotCornerTriggered(action); }
        }

        Item {
            visible: Profile.isTabletFullscreen
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(180, leftSlotRow.implicitWidth + 24)

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.notificationsRequested()
            }
        }

        Row {
            id: leftSlotRow
            anchors.left: parent.left
            anchors.leftMargin: root.useTabletSlimBar ? root.tabletHorizontalMargin : (Profile.isTabletFullscreen ? 14 : (Profile.isTabletWindowed ? 10 : 8))
            anchors.verticalCenter: parent.verticalCenter
            spacing: Profile.isTabletWindowed ? 10 : 8

            Repeater {
                model: root.leftModules
                delegate: barModuleSlotDelegate
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: 8

            Repeater {
                model: root.centerModules
                delegate: barModuleSlotDelegate
            }
        }

        Item {
            id: statusBarMultitaskPill
            objectName: "statusBarMultitaskPill"
            z: 1
            anchors.centerIn: parent
            visible: root.useTabletSlimBar
                && !root.isHomeVisible
                && root.hasActiveToplevel
                && !root.gameModeActive
            width: 72
            height: Math.max(28, barContent.height)

            Rectangle {
                id: statusBarMultitaskPillVisual
                objectName: "statusBarMultitaskPillVisual"
                anchors.centerIn: parent
                width: 48
                height: 18
                radius: 9
                color: statusBarMultitaskTap.pressed ? Theme.surfacePress : Theme.surfaceHigh
                border.width: 1
                border.color: root.multitaskActive ? Theme.accent : Theme.hairlineTop
                scale: statusBarMultitaskTap.pressed ? 0.94 : 1.0

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            width: 4
                            height: 4
                            radius: 2
                            color: root.multitaskActive ? Theme.accent : Theme.inkHi
                        }
                    }
                }
            }

            TapHandler {
                id: statusBarMultitaskTap
                objectName: "statusBarMultitaskTap"
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.multitaskRequested()
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: root.useTabletSlimBar ? root.tabletHorizontalMargin : (Profile.isTablet ? 10 : 8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Profile.isTablet ? 8 : 6

            Repeater {
                model: root.rightModules
                delegate: barModuleSlotDelegate
            }
        }
    }

    Component {
        id: barModuleSlotDelegate

        BarModuleSlot {
            required property string modelData
            moduleId: modelData
            moduleComponent: root._componentForModule(modelData)
            customBarModuleService: root.customBarModuleService
        }
    }

    Component { id: modLauncherComp; LauncherModule { bar: root } }
    Component { id: modWorkspacesComp; WorkspacesModule { bar: root } }
    Component { id: modWindowTitleComp; WindowTitleModule { bar: root } }
    Component { id: modClockComp; ClockModule { bar: root } }
    Component { id: modAttosJobsComp; AttosJobsModule { bar: root } }
    Component { id: modMprisComp; MediaModule { bar: root } }
    Component { id: modRecordingComp; RecordingModule { bar: root } }
    Component { id: modTailscaleComp; TailscaleModule { bar: root } }
    Component { id: modTrayComp; TrayModule { bar: root } }
    Component { id: modPrivacyComp; PrivacyModule { bar: root } }
    Component { id: modNotificationsComp; NotificationsModule { bar: root } }
    Component { id: modSystemClusterComp; SystemClusterModule { bar: root } }
    Component { id: modSysmonComp; SysmonModule { bar: root } }
    Component { id: modClipboardComp; ClipboardModule { bar: root } }
    Component { id: modBrightnessComp; BrightnessModule { bar: root } }
    Component { id: modOskComp; OskModule { bar: root } }
    Component { id: modWindowedBadgeComp; WindowedBadgeModule { bar: root } }
    Component { id: modPowerComp; PowerModule { bar: root } }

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
