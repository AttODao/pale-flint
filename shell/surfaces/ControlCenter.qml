pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Desktop / Laptop anchored top-right Control Center (GNOME 48 + Material 3).
// Segmented tabs: main | calendar | system.
PanelWindow {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var powerService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property var customTileService: null
    property var calendarEvents: []

    property bool active: false
    property string activeTab: "main" // "main" | "calendar" | "system"
    property string expandedDrawer: "" // "" | "wifi" | "bluetooth"
    property bool mixerExpanded: false

    signal sessionLockRequested()
    signal sessionMenuRequested()
    signal settingsRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal recorderToggleRequested()
    signal tailscaleRequested()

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
    WlrLayershell.namespace: "pale-flint-control-center"
    color: "transparent"

    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property var defaultDesktopTiles: [
        "wifi", "bluetooth", "tailscale", "nightlight",
        "recorder", "quickNote", "refreshRate", "chargeLimit",
        "extraDim", "themeMode"
    ]
    readonly property var resolvedTiles: {
        const cfgTiles = (Config.quickSettings && Array.isArray(Config.quickSettings.tiles) && Config.quickSettings.tiles.length > 0)
            ? Config.quickSettings.tiles
            : defaultDesktopTiles;
        const customMap = (Config.quickSettings && Config.quickSettings.customTiles)
            ? Config.quickSettings.customTiles
            : ({});
        const base = QuickSettingsLayoutModel.resolveTileOrder(cfgTiles, customMap, []);
        if (Config.quickSettings && Array.isArray(Config.quickSettings.tiles) && Config.quickSettings.tiles.length > 0) {
            return base;
        }
        const keys = Object.keys(customMap);
        if (keys.length === 0) return base;
        const out = base.slice();
        for (let i = 0; i < keys.length; i++) {
            out.push({ id: "custom:" + keys[i], isCustom: true, customName: keys[i] });
        }
        return out;
    }

    function open(tab) {
        if (tab === "main" || tab === "calendar" || tab === "system") {
            activeTab = tab;
            expandedDrawer = "";
        } else if (tab === "network") {
            activeTab = "main";
            expandedDrawer = "wifi";
            if (networkService) networkService.scan();
        } else if (tab === "bluetooth") {
            activeTab = "main";
            expandedDrawer = "bluetooth";
        } else if (tab === "audio") {
            activeTab = "main";
            expandedDrawer = "";
        } else {
            expandedDrawer = "";
        }
        active = true;
    }

    function close() {
        active = false;
        expandedDrawer = "";
        mixerExpanded = false;
    }

    function toggle(tab) {
        if (active && (!tab || tab === activeTab)) {
            close();
        } else {
            open(tab || "main");
        }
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
            id: panel
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: (Config.bar && Config.bar.height ? Config.bar.height : 36) + 8
            anchors.rightMargin: 12
            width: 396
            height: Math.min(parent.height - 64, mainCol.implicitHeight + 36)
            radius: 20
            elevation: "panel"
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionStandard
                    easing.type: Easing.OutCubic
                }
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 18
                contentHeight: mainCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: mainCol
                    width: parent.width
                    spacing: 14

                    // Header + segmented icon tabs
                    Item {
                        width: parent.width
                        height: 36

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.activeTab === "calendar" ? "Calendar"
                                : (root.activeTab === "system" ? "System" : "Control Center")
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 36
                            width: segRow.implicitWidth + 6
                            radius: 18
                            color: Theme.surfaceTonal

                            Row {
                                id: segRow
                                anchors.centerIn: parent
                                spacing: 3

                                Repeater {
                                    model: [
                                        { id: "main", icon: "󰒓" },
                                        { id: "calendar", icon: "󰃭" },
                                        { id: "system", icon: "󰍛" }
                                    ]

                                    delegate: Rectangle {
                                        id: tabBtn
                                        required property var modelData
                                        readonly property bool isOn: root.activeTab === tabBtn.modelData.id

                                        width: 36
                                        height: 30
                                        radius: 15
                                        color: isOn ? Theme.accent : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: tabBtn.modelData.icon
                                            color: tabBtn.isOn ? Theme.accentFg : Theme.inkMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 14
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: root.activeTab = tabBtn.modelData.id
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

                        // Thick 44px PillSliders
                        PillSlider {
                            visible: root.brightnessService !== null
                            width: parent.width
                            iconText: "󰃠"
                            value: root.brightnessService ? root.brightnessService.brightness : 0.7
                            onMoved: function(v) {
                                if (root.brightnessService) root.brightnessService.setBrightness(v);
                            }
                        }

                        Row {
                            visible: root.audioService !== null
                            width: parent.width
                            spacing: 8

                            PillSlider {
                                width: parent.width - 48
                                iconText: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                                value: root.audioService ? root.audioService.volume : 0.5
                                onMoved: function(v) {
                                    if (root.audioService) root.audioService.setVolume(v);
                                }
                            }

                            // Compact per-app mixer expand/collapse button with stream count badge
                            Rectangle {
                                width: 40
                                height: 44
                                radius: 22
                                color: ccMixerBtnArea.pressed ? Theme.surfacePress : (root.mixerExpanded ? Theme.accent : Theme.surfaceTonal)
                                border.width: 1
                                border.color: Theme.hairline

                                Text {
                                    anchors.centerIn: parent
                                    text: root.mixerExpanded ? "󰅃" : "󰅀"
                                    color: root.mixerExpanded ? Theme.accentFg : Theme.inkHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }

                                Rectangle {
                                    visible: !!(root.audioService && root.audioService.appStreams && root.audioService.appStreams.length > 0)
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: -2
                                    anchors.rightMargin: -2
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: Theme.accent

                                    Text {
                                        anchors.centerIn: parent
                                        text: (root.audioService && root.audioService.appStreams) ? String(root.audioService.appStreams.length) : ""
                                        color: Theme.accentFg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }

                                MouseArea {
                                    id: ccMixerBtnArea
                                    anchors.fill: parent
                                    onClicked: root.mixerExpanded = !root.mixerExpanded
                                }
                            }
                        }

                        // Inline expandable per-app PipeWire volume mixer (Feature S)
                        Surface {
                            visible: root.mixerExpanded && root.audioService !== null
                            width: parent.width
                            implicitHeight: ccMixerCol.implicitHeight + 20
                            elevation: "tonal"
                            radius: Theme.radiusMd

                            Column {
                                id: ccMixerCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 8

                                Text {
                                    visible: !(root.audioService && root.audioService.appStreams && root.audioService.appStreams.length > 0)
                                    text: "No active app audio streams"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: (root.audioService && root.audioService.appStreams) ? root.audioService.appStreams : []

                                    delegate: Column {
                                        id: ccStreamRow
                                        required property var modelData
                                        width: ccMixerCol.width
                                        spacing: 4

                                        Text {
                                            text: String(ccStreamRow.modelData.title || "Application")
                                            color: Theme.inkHi
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                            width: parent.width
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            PillSlider {
                                                width: parent.width - 52
                                                iconText: ccStreamRow.modelData.muted ? "󰝟" : "󰕾"
                                                value: ccStreamRow.modelData.volume
                                                onMoved: function(v) {
                                                    if (root.audioService) root.audioService.setStreamVolume(ccStreamRow.modelData.node, v);
                                                }
                                            }

                                            IconButton {
                                                iconText: ccStreamRow.modelData.muted ? "󰝟" : "󰕾"
                                                variant: ccStreamRow.modelData.muted ? "accent" : "tonal"
                                                buttonSize: 44
                                                accessibleLabel: "Toggle stream mute"
                                                onClicked: {
                                                    if (root.audioService) root.audioService.toggleStreamMute(ccStreamRow.modelData.node);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 2-column ToggleTile grid (data-driven order + customTiles)
                        Grid {
                            id: ccTileGrid
                            width: parent.width
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10

                            readonly property int tileWidth: Math.floor((width - 10) / 2)

                            Repeater {
                                model: root.resolvedTiles

                                delegate: ToggleTile {
                                    id: ccTile
                                    required property var modelData
                                    readonly property string tileId: String(modelData.id || "")
                                    readonly property bool isCustom: !!modelData.isCustom
                                    readonly property string customName: String(modelData.customName || "")
                                    readonly property var customSpec: isCustom && root.customTileService
                                        ? root.customTileService.tileSpec(customName)
                                        : null
                                    readonly property var customState: isCustom && root.customTileService
                                        ? root.customTileService.tileState(customName)
                                        : null

                                    width: ccTileGrid.tileWidth
                                    visible: {
                                        if (tileId === "refreshRate") {
                                            return !!(root.displayModeService && root.displayModeService.available && root.displayModeService.availableRates.length > 1);
                                        }
                                        if (tileId === "chargeLimit") {
                                            return !!(root.chargeLimitService && root.chargeLimitService.supported);
                                        }
                                        if (tileId === "quickNote") {
                                            return !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false;
                                        }
                                        return true;
                                    }
                                    iconText: {
                                        if (isCustom) return (customSpec && customSpec.icon) ? String(customSpec.icon) : "󰒓";
                                        switch (tileId) {
                                        case "wifi": return root.networkService ? root.networkService.iconText : "󰤨";
                                        case "bluetooth": return root.bluetoothService ? root.bluetoothService.iconText : "󰂯";
                                        case "tailscale": return "󰖂";
                                        case "nightlight": return "󰖔";
                                        case "recorder": return "󰑋";
                                        case "quickNote": return "󰎚";
                                        case "refreshRate": return "󰍹";
                                        case "chargeLimit": return "󰂄";
                                        case "extraDim": return "󰃞";
                                        case "dnd": return (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚";
                                        case "clipboard": return "󰅌";
                                        case "themeMode": return Theme.isDark ? "󰖔" : "󰖙";
                                        default: return "󰒓";
                                        }
                                    }
                                    title: {
                                        if (isCustom) return (customSpec && customSpec.label) ? String(customSpec.label) : customName;
                                        switch (tileId) {
                                        case "wifi": return "Wi-Fi";
                                        case "bluetooth": return "Bluetooth";
                                        case "tailscale": return "Tailscale";
                                        case "nightlight": return "Nightlight";
                                        case "recorder": return "Recorder";
                                        case "quickNote": return "Quick Note";
                                        case "refreshRate": return (root.displayModeService && root.displayModeService.currentHz > 0)
                                            ? (root.displayModeService.currentHz + " Hz")
                                            : "Refresh";
                                        case "chargeLimit": return "充電保護";
                                        case "extraDim": return "Extra Dim";
                                        case "dnd": return "Do Not Disturb";
                                        case "clipboard": return "Clipboard";
                                        case "themeMode": return Theme.isDark ? "Dark" : "Light";
                                        default: return QuickSettingsLayoutModel.tileLabel(tileId);
                                        }
                                    }
                                    subtitle: {
                                        if (isCustom) return customState ? String(customState.subtitle || "Off") : "Off";
                                        switch (tileId) {
                                        case "wifi": return root.networkService ? root.networkService.subtitle : "Off";
                                        case "bluetooth": return root.bluetoothService ? root.bluetoothService.subtitle : "Off";
                                        case "tailscale": return "Mesh VPN";
                                        case "nightlight": return root.nightlightEnabled ? "Warm" : "Off";
                                        case "recorder": return "Screen";
                                        case "quickNote": return "Scratchpad";
                                        case "refreshRate": return "Refresh Rate";
                                        case "chargeLimit": return root.chargeLimitService ? root.chargeLimitService.tileSubtitle : "未対応";
                                        case "extraDim": return (root.extraDimOverlay && root.extraDimOverlay.dimEnabled)
                                            ? (Math.round(root.extraDimOverlay.dimIntensity * 100) + "%")
                                            : "Off";
                                        case "dnd": return (root.notificationService && root.notificationService.dnd) ? "On" : "Off";
                                        case "clipboard": return "History";
                                        case "themeMode": return Theme.preset;
                                        default: return "";
                                        }
                                    }
                                    checked: {
                                        if (isCustom) return !!(customState && customState.active);
                                        switch (tileId) {
                                        case "wifi": return root.networkService ? root.networkService.wifiEnabled : false;
                                        case "bluetooth": return root.bluetoothService ? root.bluetoothService.enabled : false;
                                        case "nightlight": return root.nightlightEnabled;
                                        case "refreshRate": return !!(root.displayModeService && root.displayModeService.currentHz >= 90);
                                        case "chargeLimit": return !!(root.chargeLimitService && root.chargeLimitService.enabled);
                                        case "extraDim": return !!(root.extraDimOverlay && root.extraDimOverlay.dimEnabled);
                                        case "dnd": return !!(root.notificationService && root.notificationService.dnd);
                                        case "themeMode": return Theme.isLight;
                                        default: return false;
                                        }
                                    }
                                    hasExpand: tileId === "wifi" || tileId === "bluetooth" || tileId === "tailscale"
                                    onToggled: function(next) {
                                        if (isCustom) {
                                            if (root.customTileService) root.customTileService.toggleTile(customName);
                                            return;
                                        }
                                        switch (tileId) {
                                        case "wifi":
                                            if (root.networkService) root.networkService.setWifiEnabled(next);
                                            break;
                                        case "bluetooth":
                                            if (root.bluetoothService) root.bluetoothService.setEnabled(next);
                                            break;
                                        case "tailscale":
                                            root.tailscaleRequested();
                                            break;
                                        case "nightlight":
                                            Config.setStateValue("nightlight.enabled", next);
                                            break;
                                        case "recorder":
                                            root.recorderToggleRequested();
                                            break;
                                        case "quickNote":
                                            root.close();
                                            root.quickNoteRequested();
                                            break;
                                        case "refreshRate":
                                            if (root.displayModeService) root.displayModeService.cycleRefreshRate();
                                            break;
                                        case "chargeLimit":
                                            if (root.chargeLimitService) root.chargeLimitService.toggle();
                                            break;
                                        case "extraDim":
                                            if (root.extraDimOverlay) root.extraDimOverlay.toggle();
                                            break;
                                        case "dnd":
                                            if (root.notificationService) root.notificationService.setDnd(next);
                                            else Config.setStateValue("notifications.dnd", next);
                                            break;
                                        case "clipboard":
                                            root.close();
                                            root.clipboardRequested();
                                            break;
                                        case "themeMode":
                                            Theme.toggleMode();
                                            break;
                                        }
                                    }
                                    onExpandClicked: {
                                        if (tileId === "wifi") {
                                            root.expandedDrawer = (root.expandedDrawer === "wifi") ? "" : "wifi";
                                            if (root.expandedDrawer === "wifi" && root.networkService) root.networkService.scan();
                                        } else if (tileId === "bluetooth") {
                                            root.expandedDrawer = (root.expandedDrawer === "bluetooth") ? "" : "bluetooth";
                                        } else if (tileId === "tailscale") {
                                            root.tailscaleRequested();
                                        }
                                    }
                                }
                            }
                        }

                        // Inline Wi-Fi network list drawer
                        Surface {
                            visible: root.expandedDrawer === "wifi" && root.networkService !== null
                            width: parent.width
                            implicitHeight: wifiCol.implicitHeight + 20
                            elevation: "tonal"
                            radius: Theme.radiusMd

                            Column {
                                id: wifiCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 4

                                Repeater {
                                    model: root.networkService ? root.networkService.networks.slice(0, 6) : []

                                    delegate: Rectangle {
                                        id: netRow
                                        required property var modelData
                                        width: wifiCol.width
                                        height: 36
                                        radius: 10
                                        color: netRow.modelData.connected ? Theme.accent : "transparent"

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "󰤨"
                                                color: netRow.modelData.connected ? Theme.accentFg : Theme.inkMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 14
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - 42
                                                text: String(netRow.modelData.name || "")
                                                color: netRow.modelData.connected ? Theme.accentFg : Theme.inkHi
                                                font.family: Theme.fontSans
                                                font.pixelSize: 13
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                if (!root.networkService) return;
                                                if (netRow.modelData.connected) root.networkService.disconnectNetwork(netRow.modelData);
                                                else root.networkService.connectNetwork(netRow.modelData);
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: !root.networkService || root.networkService.networks.length === 0
                                    text: "No Wi-Fi networks found"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Inline Bluetooth devices drawer
                        Surface {
                            visible: root.expandedDrawer === "bluetooth" && root.bluetoothService !== null
                            width: parent.width
                            implicitHeight: btCol.implicitHeight + 20
                            elevation: "tonal"
                            radius: Theme.radiusMd

                            Column {
                                id: btCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 4

                                Repeater {
                                    model: root.bluetoothService ? root.bluetoothService.devices.slice(0, 6) : []

                                    delegate: Rectangle {
                                        id: btRow
                                        required property var modelData
                                        width: btCol.width
                                        height: 36
                                        radius: 10
                                        color: btRow.modelData.connected ? Theme.accent : "transparent"

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "󰂯"
                                                color: btRow.modelData.connected ? Theme.accentFg : Theme.inkMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 14
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - 42
                                                text: String(btRow.modelData.name || btRow.modelData.address || "")
                                                color: btRow.modelData.connected ? Theme.accentFg : Theme.inkHi
                                                font.family: Theme.fontSans
                                                font.pixelSize: 13
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                if (!root.bluetoothService) return;
                                                if (btRow.modelData.connected) root.bluetoothService.disconnectDevice(btRow.modelData);
                                                else root.bluetoothService.connectDevice(btRow.modelData);
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: !root.bluetoothService || root.bluetoothService.devices.length === 0
                                    text: "No paired Bluetooth devices"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Audio output sink picker (e.g. Scarlett Solo / KURO Loopback)
                        Surface {
                            visible: root.audioService !== null && root.audioService.sinks.length > 0
                            width: parent.width
                            implicitHeight: sinkCol.implicitHeight + 20
                            elevation: "tonal"
                            radius: Theme.radiusMd

                            Column {
                                id: sinkCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 4

                                Text {
                                    text: "Audio Output"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    leftPadding: 6
                                }

                                Repeater {
                                    model: root.audioService ? root.audioService.sinks : []

                                    delegate: Rectangle {
                                        id: sinkRow
                                        required property var modelData
                                        readonly property bool isDefault: root.audioService
                                            && root.audioService.defaultSink === sinkRow.modelData

                                        width: sinkCol.width
                                        height: 34
                                        radius: 10
                                        color: isDefault ? Theme.accent : "transparent"

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            text: String(sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name || "Output")
                                            color: sinkRow.isDefault ? Theme.accentFg : Theme.ink
                                            font.family: Theme.fontSans
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: {
                                                if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ==================== CALENDAR TAB ====================
                    CalendarPopover {
                        visible: root.activeTab === "calendar"
                        width: parent.width
                        events: root.calendarEvents
                    }

                    // ==================== SYSTEM TAB ====================
                    Column {
                        visible: root.activeTab === "system"
                        width: parent.width
                        spacing: 10

                        ToggleTile {
                            width: parent.width
                            iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                            title: "Do Not Disturb"
                            subtitle: (root.notificationService && root.notificationService.dnd) ? "Silenced" : "Allow alerts"
                            checked: root.notificationService ? root.notificationService.dnd : false
                            onToggled: function(next) {
                                if (root.notificationService) root.notificationService.setDnd(next);
                            }
                        }

                        ToggleTile {
                            visible: root.powerService !== null
                            width: parent.width
                            iconText: "󰓅"
                            title: "Power Profile"
                            subtitle: root.powerService ? root.powerService.powerProfile : "balanced"
                            checked: root.powerService && root.powerService.powerProfile === "performance"
                            onToggled: {
                                if (root.powerService) root.powerService.cyclePowerProfile();
                            }
                        }

                        Surface {
                            visible: root.powerService && root.powerService.hasBattery
                            width: parent.width
                            implicitHeight: 48
                            elevation: "tonal"
                            radius: Theme.radiusMd

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                                    color: Theme.inkHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 18
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.powerService
                                        ? (Math.round(root.powerService.percentage * 100) + "%" + (root.powerService.isCharging ? " · Charging" : ""))
                                        : ""
                                    color: Theme.inkHi
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }

                    // Footer divider + Lock / Clipboard / Settings / Power
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.hairline
                    }

                    Item {
                        width: parent.width
                        height: 40

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            IconButton {
                                iconText: "󰅌"
                                variant: "tonal"
                                buttonSize: 38
                                accessibleLabel: "Clipboard"
                                onClicked: {
                                    root.close();
                                    root.clipboardRequested();
                                }
                            }

                            IconButton {
                                iconText: "󰒓"
                                variant: "tonal"
                                buttonSize: 38
                                accessibleLabel: "Settings"
                                onClicked: {
                                    root.close();
                                    root.settingsRequested();
                                }
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            IconButton {
                                iconText: "󰌾"
                                variant: "tonal"
                                buttonSize: 38
                                accessibleLabel: "Lock"
                                onClicked: {
                                    root.close();
                                    root.sessionLockRequested();
                                }
                            }

                            IconButton {
                                iconText: "󰐥"
                                variant: "tonal"
                                buttonSize: 38
                                accessibleLabel: "Power"
                                onClicked: {
                                    root.close();
                                    root.sessionMenuRequested();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
