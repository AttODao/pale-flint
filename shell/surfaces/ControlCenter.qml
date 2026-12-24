pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../core/ClockCalendarModel.js" as ClockCal
import "../core/Strings.js" as Strings
import "../components"

// Desktop / Laptop anchored top-right Control Center (Architectural Mineral).
// Segmented tabs: main | calendar | system, with in-card drill-down sub-views
// (wifi | bluetooth | audio | tailscale) and full keyboard navigation (Ctrl+1..3, Tab/Arrows).
OverlayPanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var powerService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var sysmonService: null
    property var attosJobsService: null
    property var idleService: null
    property var mprisService: null
    property var tailscaleService: null
    property var sensorService: null
    property var convergenceService: null
    property var droidloomService: null
    property var gameModeService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property var customTileService: null
    property var oskAutoService: null
    property var caldavService: null
    property var clockCalendarService: null
    property var calendarEvents: []
    property bool tailscaleConnected: false
    property bool recordingActive: false
    property bool dpmsOff: false

    property string activeTab: "main" // "main" | "calendar" | "system"
    property string activeSubView: "" // "" | "wifi" | "bluetooth" | "audio" | "tailscale"
    property bool mixerExpanded: false
    readonly property bool wifiDrawerScanning: root.active && root.activeTab === "main" && root.activeSubView === "wifi"
    property var _trackedNetworkService: null

    function _syncWifiScanning() {
        if (root._trackedNetworkService && root._trackedNetworkService !== root.networkService
                && typeof root._trackedNetworkService.stopScan === "function") {
            root._trackedNetworkService.stopScan();
        }
        root._trackedNetworkService = root.networkService;
        if (root.networkService && typeof root.networkService.setScanning === "function") {
            root.networkService.setScanning(root.wifiDrawerScanning);
        }
    }

    onWifiDrawerScanningChanged: _syncWifiScanning()
    onNetworkServiceChanged: _syncWifiScanning()
    Component.onCompleted: _syncWifiScanning()
    Component.onDestruction: {
        if (root._trackedNetworkService && typeof root._trackedNetworkService.stopScan === "function") {
            root._trackedNetworkService.stopScan();
        }
        if (root.networkService && root.networkService !== root._trackedNetworkService
                && typeof root.networkService.stopScan === "function") {
            root.networkService.stopScan();
        }
    }

    signal sessionLockRequested()
    signal sessionMenuRequested()
    signal settingsRequested()
    signal openSettingsPageRequested(string pageId)
    signal sysmonRequested()
    signal attosJobsRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal tailscaleRequested()
    signal droidloomRequested()

    panelNamespace: "pale-flint-control-center"
    fadeOutDuration: Theme.motionStandard
    keysForwardTo: (root.activeTab === "calendar" && root.activeSubView.length === 0) ? [calendarPopover] : []
    onDismissRequested: root.close()

    readonly property var defaultDesktopTiles: QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
    readonly property var resolvedTiles: {
        const rawTiles = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
            ? ListUtil.toArray(Config.quickSettings.tiles)
            : [];
        const customMap = (Config.quickSettings && Config.quickSettings.customTiles)
            ? Config.quickSettings.customTiles
            : ({});
        const hiddenTiles = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.hiddenTiles))
            ? ListUtil.toArray(Config.quickSettings.hiddenTiles)
            : [];
        return QuickSettingsLayoutModel.resolveTileOrder(
            rawTiles,
            customMap,
            hiddenTiles,
            defaultDesktopTiles
        );
    }

    readonly property string _powerProfileKey: {
        if (!root.powerService) return "balanced";
        if (root.powerService.powerProfileKey !== undefined) {
            return String(root.powerService.powerProfileKey);
        }
        const idx = QuickSettingsLayoutModel.powerProfileIndex(root.powerService.powerProfile);
        return idx === 0 ? "saver" : (idx === 2 ? "performance" : "balanced");
    }

    readonly property string _batteryDetailText: {
        if (!root.powerService || !root.powerService.hasBattery) return "";
        const pct = Math.round(Number(root.powerService.percentage || 0)) + "%";
        if (root.powerService.isFullyCharged) return pct + " · 満充電";
        if (root.powerService.isCharging) {
            const rem = QuickSettingsLayoutModel.formatDurationJa(root.powerService.timeToFull);
            return pct + " · 充電中" + (rem.length > 0 ? (" · 満充電まで " + rem) : "");
        }
        const emptyRem = QuickSettingsLayoutModel.formatDurationJa(root.powerService.timeToEmpty);
        return pct + " · 放電中" + (emptyRem.length > 0 ? (" · 残り " + emptyRem) : "");
    }

    function _openSubView(view) {
        const prev = activeSubView;
        const next = String(view || "");
        if (prev === "bluetooth" && next !== "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        activeSubView = next;
        if (next === "wifi" && root.active && root.activeTab === "main" && networkService) {
            networkService.scan();
        } else if (next === "bluetooth" && bluetoothService) {
            bluetoothService.startDiscovery();
        } else if (next === "tailscale" && tailscaleService) {
            tailscaleService.refresh(false);
        }
    }

    function _closeSubView() {
        if (activeSubView === "bluetooth" && bluetoothService) {
            bluetoothService.stopDiscovery();
        }
        activeSubView = "";
    }

    function _stepMainFocus(delta) {
        const items = [];
        if (tabRepeater) {
            for (let t = 0; t < tabRepeater.count; t++) {
                const tabItem = tabRepeater.itemAt(t);
                if (tabItem && tabItem.visible) items.push(tabItem);
            }
        }
        if (root.activeTab === "main") {
            const kids = ccTileGrid.children || [];
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && kids[i].visible && kids[i].activeFocusOnTab) {
                    items.push(kids[i]);
                }
            }
        } else if (root.activeTab === "system") {
            if (sysCaffeineTile.visible) items.push(sysCaffeineTile);
            if (sysDndTile.visible) items.push(sysDndTile);
        }
        if (items.length === 0) return false;
        let cur = -1;
        for (let k = 0; k < items.length; k++) {
            if (items[k].activeFocus) {
                cur = k;
                break;
            }
        }
        const nextIdx = (cur < 0)
            ? (delta >= 0 ? 0 : items.length - 1)
            : (cur + delta + items.length) % items.length;
        items[nextIdx].forceActiveFocus();
        return true;
    }

    function open(tab) {
        let subViewToOpen = "";
        if (tab === "main" || tab === "calendar" || tab === "system") {
            _closeSubView();
            activeTab = tab;
        } else if (tab === "network" || tab === "wifi") {
            activeTab = "main";
            subViewToOpen = "wifi";
        } else if (tab === "bluetooth") {
            activeTab = "main";
            subViewToOpen = "bluetooth";
        } else if (tab === "audio") {
            activeTab = "main";
            subViewToOpen = "audio";
        } else if (tab === "tailscale") {
            activeTab = "main";
            subViewToOpen = "tailscale";
        } else {
            _closeSubView();
        }
        active = true;
        if (subViewToOpen.length > 0) {
            _openSubView(subViewToOpen);
        }
    }

    function close() {
        _closeSubView();
        active = false;
        mixerExpanded = false;
    }

    function toggle(tab) {
        if (active && (!tab || tab === activeTab)) close();
        else open(tab || "main");
    }

    ChamferSurface {
        id: panel
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Profile.barHeight + 8
        anchors.rightMargin: 12
        width: Math.min(parent.width - 24, 396)
        height: root.activeSubView.length > 0
            ? Math.min(parent.height - 64, Math.max(360, subView.implicitHeight + 36))
            : Math.min(parent.height - 64, mainCol.implicitHeight + 36)
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionStandard
                easing.type: Easing.OutCubic
            }
        }

        FocusScope {
            id: kbdScope
            anchors.fill: parent
            focus: root.active

            Keys.onPressed: function(event) {
                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                    root._closeSubView();
                    root.activeTab = "main";
                    event.accepted = true;
                    return;
                }
                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                    root._closeSubView();
                    root.activeTab = "calendar";
                    event.accepted = true;
                    return;
                }
                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_3) {
                    root._closeSubView();
                    root.activeTab = "system";
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Escape && root.activeSubView.length > 0) {
                    root._closeSubView();
                    event.accepted = true;
                    return;
                }
                if (root.activeSubView.length === 0 && root.activeTab !== "calendar") {
                    if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                        if (root._stepMainFocus(event.key === Qt.Key_Down ? 2 : 1)) {
                            event.accepted = true;
                        }
                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                        if (root._stepMainFocus(event.key === Qt.Key_Up ? -2 : -1)) {
                            event.accepted = true;
                        }
                    }
                }
            }

            // Main Control Center content (hidden when a drill-down sub-view is open)
            Flickable {
                id: mainFlick
                anchors.fill: parent
                anchors.margins: 18
                enabled: root.activeSubView.length === 0
                visible: root.activeSubView.length === 0 || opacity > 0.01
                opacity: root.activeSubView.length === 0 ? 1.0 : 0.0
                contentHeight: mainCol.implicitHeight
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

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.panelTransitionMs
                        easing.type: Easing.OutCubic
                    }
                }

                Column {
                    id: mainCol
                    width: parent.width
                    spacing: 14

                    // Header + segmented tabs with icons, micro-labels & Ctrl+1..3 hints
                    Item {
                        width: parent.width
                        height: 36

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.activeTab === "calendar" ? "CALENDAR"
                                : (root.activeTab === "system" ? "SYSTEM" : "CONTROL")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Bold
                            font.letterSpacing: 1.0
                        }

                        RecessedWell {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 36
                            width: segRow.implicitWidth + 6
                            fillColor: Theme.flintWell

                            Row {
                                id: segRow
                                anchors.centerIn: parent
                                spacing: 3

                                Repeater {
                                    id: tabRepeater
                                    model: [
                                        { id: "main", icon: "󰒓", label: "操作", accessible: "コントロール (Ctrl+1)" },
                                        { id: "calendar", icon: "󰃭", label: "予定", accessible: "カレンダー (Ctrl+2)" },
                                        { id: "system", icon: "󰍛", label: "状態", accessible: "システム (Ctrl+3)" }
                                    ]

                                    delegate: ChamferSurface {
                                        id: tabBtn
                                        required property var modelData
                                        readonly property bool isOn: root.activeTab === tabBtn.modelData.id

                                        objectName: "ccTab_" + tabBtn.modelData.id
                                        activeFocusOnTab: true
                                        width: 62
                                        height: 30
                                        chamferTL: false
                                        chamferTR: true
                                        chamferBL: false
                                        chamferBR: false
                                        chamferSize: Theme.chamferSm
                                        fillColor: isOn
                                            ? Theme.chalkSurface
                                            : ((!Profile.isTablet && tabHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                                        borderColor: activeFocus
                                            ? Theme.sparkAmber
                                            : (isOn ? Theme.chalkSurface : Theme.hairlineOuter)
                                        borderWidth: activeFocus ? 2 : Theme.borderWidth
                                        cornerNotch: isOn
                                        sparkColor: Theme.sparkAmber

                                        Accessible.role: Accessible.PageTab
                                        Accessible.name: tabBtn.modelData.accessible

                                        Keys.onReturnPressed: function(event) {
                                            root.activeTab = tabBtn.modelData.id;
                                            event.accepted = true;
                                        }
                                        Keys.onSpacePressed: function(event) {
                                            root.activeTab = tabBtn.modelData.id;
                                            event.accepted = true;
                                        }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 4

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: tabBtn.modelData.icon
                                                color: tabBtn.isOn ? Theme.inkOnChalk : Theme.flintTextMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 13
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: tabBtn.modelData.label
                                                color: tabBtn.isOn ? Theme.inkOnChalk : Theme.flintTextMuted
                                                font.family: Theme.fontSans
                                                font.pixelSize: Theme.px(10)
                                                font.weight: tabBtn.isOn ? Font.DemiBold : Font.Medium
                                            }
                                        }

                                        HoverHandler {
                                            id: tabHover
                                            enabled: !Profile.isTablet
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        TapHandler {
                                            gesturePolicy: TapHandler.ReleaseWithinBounds
                                            onTapped: root.activeTab = tabBtn.modelData.id
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ==================== MAIN TAB ====================
                    Column {
                        visible: root.activeTab === "main"
                        width: parent.width
                        spacing: 12

                        QuickSlidersAndMixer {
                            width: parent.width
                            audioService: root.audioService
                            brightnessService: root.brightnessService
                            mixerExpanded: root.mixerExpanded
                            showAudioDetailsLink: true
                            mixerButtonWidth: 40
                            sliderSpacing: 12
                            onMixerToggleRequested: root.mixerExpanded = !root.mixerExpanded
                            onAudioSubViewRequested: root._openSubView("audio")
                        }

                        // Compact MPRIS media control block
                        ChamferSurface {
                            id: ccMediaCard
                            objectName: "ccMprisCard"
                            visible: !!(root.mprisService && root.mprisService.hasPlayer)
                            width: parent.width
                            height: 68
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
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    height: 44
                                    radius: 0
                                    color: Theme.flintWell
                                    border.width: Theme.borderWidth
                                    border.color: (root.mprisService && root.mprisService.isPlaying)
                                        ? Theme.sparkAmber
                                        : Theme.hairlineOuter
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: (root.mprisService && root.mprisService.trackArtUrl)
                                            ? String(root.mprisService.trackArtUrl)
                                            : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        visible: source.toString().length > 0 && status === Image.Ready
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                        text: "󰎈"
                                        color: Theme.sparkAmber
                                        font.family: Theme.fontMono
                                        font.pixelSize: 18
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 178)
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: root.mprisService
                                            ? (String(root.mprisService.trackTitle || root.mprisService.identity || "再生中"))
                                            : ""
                                        color: Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(13)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: root.mprisService
                                            ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                            : ""
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    IconButton {
                                        iconText: "󰒮"
                                        variant: "ghost"
                                        buttonSize: 34
                                        radius: Theme.chamferSm
                                        accessibleLabel: "前の曲"
                                        onClicked: if (root.mprisService) root.mprisService.previous()
                                    }

                                    IconButton {
                                        iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                        variant: "accent"
                                        buttonSize: 34
                                        radius: Theme.chamferSm
                                        accessibleLabel: "再生 / 一時停止"
                                        onClicked: if (root.mprisService) root.mprisService.togglePlaying()
                                    }

                                    IconButton {
                                        iconText: "󰒭"
                                        variant: "ghost"
                                        buttonSize: 34
                                        radius: Theme.chamferSm
                                        accessibleLabel: "次の曲"
                                        onClicked: if (root.mprisService) root.mprisService.next()
                                    }
                                }
                            }
                        }

                        QuickSettingsTileGrid {
                            id: ccTileGrid
                            width: parent.width
                            tiles: root.resolvedTiles
                            networkService: root.networkService
                            bluetoothService: root.bluetoothService
                            notificationService: root.notificationService
                            idleService: root.idleService
                            powerService: root.powerService
                            customTileService: root.customTileService
                            sensorService: root.sensorService
                            convergenceService: root.convergenceService
                            droidloomService: root.droidloomService
                            gameModeService: root.gameModeService
                            oskAutoService: root.oskAutoService
                            displayModeService: root.displayModeService
                            chargeLimitService: root.chargeLimitService
                            extraDimOverlay: root.extraDimOverlay
                            tailscaleConnected: root.tailscaleConnected
                            recordingActive: root.recordingActive
                            showWifiBluetoothExpand: true
                            keyboardFocusable: root.activeTab === "main" && root.activeSubView.length === 0
                            onCloseRequested: root.close()
                            onTailscaleToggleRequested: if (root.tailscaleService) root.tailscaleService.toggleUp()
                            onTailscaleRequested: root._openSubView("tailscale")
                            onDroidloomRequested: root.droidloomRequested()
                            onClipboardRequested: root.clipboardRequested()
                            onQuickNoteRequested: root.quickNoteRequested()
                            onRecorderToggleRequested: root.recorderToggleRequested()
                            onExpandDrawerRequested: function(drawer) { root._openSubView(drawer); }
                            onOpenSettingsPageRequested: function(pageId) {
                                root.close();
                                root.openSettingsPageRequested(pageId);
                            }
                        }
                    }

                    // ==================== CALENDAR TAB ====================
                    CalendarPopover {
                        id: calendarPopover
                        visible: root.activeTab === "calendar"
                        dpmsOff: root.dpmsOff
                        width: parent.width
                        events: root.calendarEvents
                        caldavService: root.caldavService
                        clockCalendarService: root.clockCalendarService
                        onCloseRequested: root.close()
                    }

                    // ==================== SYSTEM TAB ====================
                    Column {
                        visible: root.activeTab === "system"
                        width: parent.width
                        spacing: 10

                        // Live CPU / Memory / Temperature telemetry
                        ChamferSurface {
                            id: telemetryCard
                            objectName: "ccSystemTelemetry"
                            visible: root.sysmonService !== null
                            width: parent.width
                            implicitHeight: telemetryCol.implicitHeight + 20
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferMd
                            fillColor: Theme.flintPlate
                            borderColor: Theme.hairlineOuter
                            borderWidth: Theme.borderWidth
                            insetHairline: true

                            Column {
                                id: telemetryCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 8

                                Item {
                                    width: parent.width
                                    height: 16

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "SYSTEM TELEMETRY"
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(10)
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.8
                                    }

                                    Text {
                                        visible: !!(root.sysmonService && root.sysmonService.hasTemp)
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        readonly property int tempC: root.sysmonService ? Math.round(root.sysmonService.tempCelsius) : -1
                                        text: "TEMP " + tempC + "°C"
                                        color: tempC >= 85
                                            ? Theme.dangerOxide
                                            : (tempC >= 70 ? Theme.sparkAmber : Theme.chalkText)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(10)
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    SparklineReadout {
                                        readonly property int cpuVal: root.sysmonService ? Math.max(0, Math.min(100, Math.round(root.sysmonService.cpuPercent))) : 0
                                        label: "CPU"
                                        valueText: cpuVal + "%"
                                        values: root.sysmonService ? root.sysmonService.cpuHistory : []
                                        lineColor: cpuVal >= 85 ? Theme.dangerOxide : Theme.sparkAmber
                                        valueColor: cpuVal >= 85 ? Theme.dangerOxide : Theme.chalkText
                                        sparkWidth: 68
                                        sparkHeight: 18
                                    }

                                    SegmentedMeter {
                                        readonly property int cpuVal: root.sysmonService ? Math.max(0, Math.min(100, Math.round(root.sysmonService.cpuPercent))) : 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(40, parent.width - 130)
                                        height: 6
                                        segments: 10
                                        gap: 2
                                        value: cpuVal / 100.0
                                        low: cpuVal >= 85
                                        fillColor: Theme.sparkAmber
                                        lowColor: Theme.dangerOxide
                                    }
                                }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    SparklineReadout {
                                        readonly property int memPct: root.sysmonService ? Math.max(0, Math.min(100, Math.round(root.sysmonService.memPercent))) : 0
                                        readonly property real usedG: root.sysmonService ? Number(root.sysmonService.memUsedGiB || 0) : 0
                                        label: "MEM"
                                        valueText: usedG.toFixed(1) + "G"
                                        values: root.sysmonService ? root.sysmonService.memHistory : []
                                        lineColor: memPct >= 85 ? Theme.dangerOxide : Theme.sparkAmber
                                        valueColor: memPct >= 85 ? Theme.dangerOxide : Theme.chalkText
                                        sparkWidth: 68
                                        sparkHeight: 18
                                    }

                                    SegmentedMeter {
                                        readonly property int memPct: root.sysmonService ? Math.max(0, Math.min(100, Math.round(root.sysmonService.memPercent))) : 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(40, parent.width - 130)
                                        height: 6
                                        segments: 10
                                        gap: 2
                                        value: memPct / 100.0
                                        low: memPct >= 85
                                        fillColor: Theme.chalkSurface
                                        lowColor: Theme.dangerOxide
                                    }
                                }
                            }
                        }

                        // Open standalone System Monitor app
                        ChamferSurface {
                            id: openSysmonBtn
                            objectName: "ccOpenSysmonBtn"
                            width: parent.width
                            height: 40
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: openSysmonTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && openSysmonHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                            borderColor: Theme.sparkDim
                            borderWidth: Theme.borderWidth
                            cornerNotch: true
                            sparkColor: Theme.sparkAmber

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰄪"
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(15)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(80, parent.width - 42)
                                    text: "システムモニタを開く"
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(12)
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(15)
                                }
                            }

                            HoverHandler {
                                id: openSysmonHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: openSysmonTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.close();
                                    root.sysmonRequested();
                                }
                            }
                        }

                        // 3-state Power Profile SegmentedChoiceRow
                        SegmentedChoiceRow {
                            id: powerProfileRow
                            objectName: "ccPowerProfileRow"
                            visible: root.powerService !== null
                            width: parent.width
                            title: "電源プロファイル"
                            options: (root.powerService && root.powerService.hasPerformanceProfile === false)
                                ? [
                                    { label: "省電力", value: "saver" },
                                    { label: "バランス", value: "balanced" }
                                ]
                                : [
                                    { label: "省電力", value: "saver" },
                                    { label: "バランス", value: "balanced" },
                                    { label: "高性能", value: "performance" }
                                ]
                            currentValue: root._powerProfileKey
                            accentBorder: true
                            onSelected: function(val) {
                                if (!root.powerService) return;
                                if (typeof root.powerService.setPowerProfileByKey === "function") {
                                    root.powerService.setPowerProfileByKey(val);
                                } else {
                                    const map = { saver: 0, balanced: 1, performance: 2 };
                                    root.powerService.setPowerProfile(map[String(val)] !== undefined ? map[String(val)] : 1);
                                }
                            }
                        }

                        // Battery status + time remaining
                        ChamferSurface {
                            visible: root.powerService && root.powerService.hasBattery
                            width: parent.width
                            implicitHeight: 52
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferMd
                            fillColor: Theme.flintPlate
                            borderColor: Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                                    color: (root.powerService && root.powerService.isCharging) ? Theme.sparkAmber : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: 18
                                }

                                SegmentedMeter {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 56
                                    height: 6
                                    segments: 5
                                    gap: 2
                                    value: root.powerService ? Math.max(0, Math.min(1, Number(root.powerService.percentage || 0) / 100.0)) : 0
                                    low: !!(root.powerService && Number(root.powerService.percentage || 0) <= 15 && !root.powerService.isCharging)
                                    fillColor: (root.powerService && root.powerService.isCharging) ? Theme.sparkAmber : Theme.chalkSurface
                                    lowColor: Theme.dangerOxide
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 100)
                                    text: root._batteryDetailText
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(12)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Idle / Caffeine inhibitor toggle
                        ToggleTile {
                            id: sysCaffeineTile
                            objectName: "ccSystemCaffeineTile"
                            visible: root.idleService !== null
                            width: parent.width
                            autoToggle: false
                            activeFocusOnTab: root.activeTab === "system" && root.activeSubView.length === 0
                            iconText: (root.idleService && root.idleService.inhibited) ? "󰅶" : "󰛊"
                            title: "スリープ抑止"
                            subtitle: (root.idleService && root.idleService.inhibited) ? "スリープ抑止中" : "通常"
                            checked: !!(root.idleService && root.idleService.inhibited)
                            onToggled: function(next) {
                                if (root.idleService) root.idleService.setInhibited(next);
                            }
                            onLongPressed: {
                                root.close();
                                root.openSettingsPageRequested("system");
                            }
                        }

                        // Do Not Disturb toggle (reflects transient Focus Auto-DND lease without clobbering manual DND).
                        ToggleTile {
                            id: sysDndTile
                            objectName: "ccSystemDndTile"
                            width: parent.width
                            autoToggle: false
                            activeFocusOnTab: root.activeTab === "system" && root.activeSubView.length === 0
                            iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                            title: "おやすみモード"
                            subtitle: {
                                if (root.notificationService && root.notificationService.focusDndLease) {
                                    return Strings.t("clockCal.focus.dndActiveLabel", Config.locale, {
                                        rem: ClockCal.formatMMSS(Number(root.notificationService.focusDndRemainingSec || 0) * 1000)
                                    });
                                }
                                return (root.notificationService && root.notificationService.dnd) ? "通知をミュート中" : "通知を許可";
                            }
                            checked: !!(root.notificationService && root.notificationService.dnd)
                            onToggled: function(next) {
                                if (root.notificationService) root.notificationService.setDnd(next);
                            }
                            onLongPressed: {
                                root.close();
                                root.openSettingsPageRequested("audio");
                            }
                        }

                        // Quick Clock & Bedside StandBy action hooks.
                        Row {
                            visible: root.clockCalendarService !== null
                            width: parent.width
                            spacing: 8

                            ChamferSurface {
                                objectName: "ccQuickTimersBtn"
                                width: Math.floor((parent.width - 8) / 2)
                                height: Profile.isTablet ? 44 : 38
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: ccTimerTap.pressed ? Theme.surfacePress : Theme.flintPlate
                                borderColor: Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Text {
                                    anchors.centerIn: parent
                                    text: Strings.t("clockCal.nav.timers", Config.locale)
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.DemiBold
                                }

                                TapHandler {
                                    id: ccTimerTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: {
                                        if (root.clockCalendarService) root.clockCalendarService.openApp("clock/timers");
                                        root.close();
                                    }
                                }
                            }

                            ChamferSurface {
                                objectName: "ccQuickStandbyBtn"
                                width: Math.floor((parent.width - 8) / 2)
                                height: Profile.isTablet ? 44 : 38
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: ccStandbyTap.pressed ? Theme.surfacePress : Theme.flintPlate
                                borderColor: Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Text {
                                    anchors.centerIn: parent
                                    text: Strings.t("clockCal.standby.title", Config.locale)
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.DemiBold
                                }

                                TapHandler {
                                    id: ccStandbyTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: {
                                        if (root.clockCalendarService) root.clockCalendarService.openApp("clock/standby");
                                        root.close();
                                    }
                                }
                            }
                        }

                        // Compact AttosJobsService status summary
                        ChamferSurface {
                            id: jobsCard
                            objectName: "ccAttosJobsSummary"
                            visible: !!(root.attosJobsService && root.attosJobsService.enabled)
                            width: parent.width
                            height: 48
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferMd
                            fillColor: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                                ? Theme.dangerBg
                                : (jobsTap.pressed ? Theme.surfacePress : Theme.flintPlate)
                            borderColor: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                                ? Theme.dangerOxide
                                : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 7
                                    height: 7
                                    radius: 0
                                    rotation: 45
                                    color: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                                        ? Theme.dangerOxide
                                        : ((root.attosJobsService && root.attosJobsService.count > 0) ? Theme.sparkAmber : Theme.flintTextMuted)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(80, parent.width - 42)
                                    text: {
                                        if (!root.attosJobsService) return "";
                                        if (root.attosJobsService.preparingForShutdown) {
                                            return "シャットダウン待機中 (" + root.attosJobsService.shutdownCountdownSec + "s)";
                                        }
                                        if (root.attosJobsService.count > 0) {
                                            return "実行中のジョブ: " + root.attosJobsService.count + "件"
                                                + (root.attosJobsService.paused ? " (一時停止)" : "");
                                        }
                                        return "ATTOS-JOBS · 待機中";
                                    }
                                    color: (root.attosJobsService && root.attosJobsService.preparingForShutdown)
                                        ? Theme.dangerOxide
                                        : Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(12)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }
                            }

                            TapHandler {
                                id: jobsTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.close();
                                    root.attosJobsRequested();
                                }
                            }
                        }
                    }

                    PeripheralBatteryStrip {
                        width: parent.width
                        powerService: root.powerService
                        active: root.activeTab === "main" || root.activeTab === "system"
                    }

                    ShadeFooterBar {
                        width: parent.width
                        buttonSize: 38
                        barHeight: 40
                        onClipboardRequested: {
                            root.close();
                            root.clipboardRequested();
                        }
                        onSettingsRequested: {
                            root.close();
                            root.settingsRequested();
                        }
                        onSessionLockRequested: {
                            root.close();
                            root.sessionLockRequested();
                        }
                        onSessionMenuRequested: {
                            root.close();
                            root.sessionMenuRequested();
                        }
                    }
                }
            }

            // In-card drill-down sub-view (wifi | bluetooth | audio | tailscale)
            ConnectivitySubView {
                id: subView
                objectName: "ccSubView"
                anchors.fill: parent
                anchors.margins: 18
                enabled: root.activeSubView.length > 0
                visible: root.activeSubView.length > 0 || opacity > 0.01
                opacity: root.activeSubView.length > 0 ? 1.0 : 0.0
                activeSubView: root.activeSubView
                networkService: root.networkService
                bluetoothService: root.bluetoothService
                audioService: root.audioService
                brightnessService: root.brightnessService
                tailscaleService: root.tailscaleService
                oskAutoService: root.oskAutoService
                onBackRequested: root._closeSubView()
                onOpenSettingsPageRequested: function(pageId) {
                    root.close();
                    root.openSettingsPageRequested(pageId);
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.panelTransitionMs
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
