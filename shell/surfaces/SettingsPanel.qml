pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Lightweight runtime settings editor persisting changes ONLY to state.json
// (never mutates declarative Nix-managed config.json).
PanelWindow {
    id: root

    property var notificationService: null
    property var oskAutoService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property bool active: false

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
    WlrLayershell.namespace: "pale-flint-settings"
    color: "transparent"

    readonly property bool autoRotateEnabled: !Config.tablet || Config.tablet.autoRotate !== false
    readonly property string blurSetting: {
        const b = Config.theme ? Config.theme.blur : null;
        if (b === true) return "on";
        if (b === false) return "off";
        return "auto";
    }

    readonly property var defaultQsTiles: Profile.isTablet
        ? QuickSettingsLayoutModel.DEFAULT_TABLET_TILES
        : QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES

    readonly property var activeQsTiles: {
        const raw = (Config.quickSettings && ListUtil.isListLike(Config.quickSettings.tiles))
            ? ListUtil.toArray(Config.quickSettings.tiles)
            : [];
        return raw.length > 0 ? raw : defaultQsTiles;
    }

    readonly property var allQsTileIds: {
        const out = defaultQsTiles.slice();
        const allKnown = QuickSettingsLayoutModel.KNOWN_BUILTINS;
        for (let k = 0; k < allKnown.length; k++) {
            if (out.indexOf(allKnown[k]) === -1) out.push(allKnown[k]);
        }
        const customMap = (Config.quickSettings && Config.quickSettings.customTiles && typeof Config.quickSettings.customTiles === "object")
            ? Config.quickSettings.customTiles
            : ({});
        const keys = Object.keys(customMap);
        for (let i = 0; i < keys.length; i++) {
            out.push("custom:" + keys[i]);
        }
        return out;
    }

    function toggleQsTile(tileId) {
        const cur = activeQsTiles.slice();
        const idx = cur.indexOf(tileId);
        if (idx >= 0) {
            if (cur.length <= 1) return;
            cur.splice(idx, 1);
        } else {
            cur.push(tileId);
        }
        Config.setStateValue("quickSettings.tiles", cur);
    }

    function open() { active = true; }
    function close() { active = false; }
    function toggle() { active = !active; }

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
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Math.round(Profile.navBarHeight / 2)
            width: Math.min(parent.width - 32, 480)
            height: Math.min(parent.height - 96 - Profile.navBarHeight, settingsCol.implicitHeight + 40)
            radius: 22
            elevation: "panel"

            Flickable {
                anchors.fill: parent
                anchors.margins: 20
                contentHeight: settingsCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: settingsCol
                    width: parent.width
                    spacing: 14

                    // Header
                    Item {
                        width: parent.width
                        height: 36

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Settings"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        IconButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            iconText: "✕"
                            variant: "ghost"
                            buttonSize: 34
                            accessibleLabel: "Close settings"
                            onClicked: root.close()
                        }
                    }

                    // Theme Mode
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Appearance"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "dark", label: "Dark" },
                                    { id: "light", label: "Light" }
                                ]
                                delegate: Rectangle {
                                    id: modeOpt
                                    required property var modelData
                                    readonly property bool isOn: Theme.mode === modeOpt.modelData.id
                                    height: 36
                                    width: 96
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: modeOpt.modelData.label
                                        color: modeOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Theme.setMode(modeOpt.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    // Palette Preset
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Palette Preset"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "monochrome", label: "Monochrome" },
                                    { id: "everforest", label: "Everforest" }
                                ]
                                delegate: Rectangle {
                                    id: presetOpt
                                    required property var modelData
                                    readonly property bool isOn: Theme.preset === presetOpt.modelData.id
                                    height: 36
                                    width: 120
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: presetOpt.modelData.label
                                        color: presetOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            Config.setStateValue("theme.customPalettePath", "");
                                            Config.setStateValue("theme.preset", presetOpt.modelData.id);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Backdrop Blur
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Backdrop Blur"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "auto", label: "Auto" },
                                    { id: "on", label: "On" },
                                    { id: "off", label: "Off" }
                                ]
                                delegate: Rectangle {
                                    id: blurOpt
                                    required property var modelData
                                    readonly property bool isOn: root.blurSetting === blurOpt.modelData.id
                                    height: 36
                                    width: 84
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: blurOpt.modelData.label
                                        color: blurOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            const v = blurOpt.modelData.id === "on" ? true
                                                : (blurOpt.modelData.id === "off" ? false : null);
                                            Config.setStateValue("theme.blur", v);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Tablet Nav Mode
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Tablet Navigation"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "gestures", label: "Gestures" },
                                    { id: "buttons", label: "3-Button Bar" }
                                ]
                                delegate: Rectangle {
                                    id: navOpt
                                    required property var modelData
                                    readonly property bool isOn: Profile.navBarMode === navOpt.modelData.id
                                    height: 36
                                    width: 124
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: navOpt.modelData.label
                                        color: navOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Profile.setNavBarMode(navOpt.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    // Convergence Override
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Profile / Convergence"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: ["auto", "tablet", "laptop", "desktop"]
                                delegate: Rectangle {
                                    id: convOpt
                                    required property string modelData
                                    readonly property bool isOn: Profile.convergenceOverride === convOpt.modelData
                                    height: 34
                                    width: 92
                                    radius: 17
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: convOpt.modelData
                                        color: convOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Profile.setConvergenceOverride(convOpt.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // Display Refresh Rate
                    Column {
                        visible: !!(root.displayModeService && root.displayModeService.available && root.displayModeService.availableRates.length > 0)
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Refresh Rate"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: root.displayModeService ? root.displayModeService.availableRates : []
                                delegate: Rectangle {
                                    id: hzOpt
                                    required property int modelData
                                    readonly property bool isOn: root.displayModeService && root.displayModeService.currentHz === hzOpt.modelData
                                    height: 36
                                    width: 78
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: hzOpt.modelData + " Hz"
                                        color: hzOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            if (root.displayModeService) {
                                                root.displayModeService.setRefreshRate(hzOpt.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Battery Charge Limit Threshold
                    Column {
                        visible: !!(root.chargeLimitService && root.chargeLimitService.supported)
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Charge Limit"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [75, 80, 85, 90]
                                delegate: Rectangle {
                                    id: chargeOpt
                                    required property int modelData
                                    readonly property bool isOn: root.chargeLimitService && root.chargeLimitService.targetLimit === chargeOpt.modelData
                                    height: 36
                                    width: 72
                                    radius: 18
                                    color: isOn ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: Theme.hairline
                                    Text {
                                        anchors.centerIn: parent
                                        text: chargeOpt.modelData + "%"
                                        color: chargeOpt.isOn ? Theme.accentFg : Theme.ink
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            if (root.chargeLimitService) {
                                                root.chargeLimitService.setLimit(chargeOpt.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Extra Dim Intensity slider (Feature T1, capped at 0.10..0.75)
                    Column {
                        width: parent.width
                        spacing: 6

                        Row {
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "Extra Dim Intensity"
                                color: Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: root.extraDimOverlay
                                    ? (Math.round(root.extraDimOverlay.dimIntensity * 100) + "%")
                                    : "35%"
                                color: Theme.inkHi
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                            }
                        }

                        PillSlider {
                            width: parent.width
                            iconText: "󰃞"
                            value: root.extraDimOverlay
                                ? Math.max(0.0, Math.min(1.0, (root.extraDimOverlay.dimIntensity - 0.10) / 0.65))
                                : 0.38
                            onMoved: function(v) {
                                const intensity = 0.10 + Math.max(0.0, Math.min(1.0, v)) * 0.65;
                                if (root.extraDimOverlay) {
                                    root.extraDimOverlay.setIntensity(intensity);
                                } else {
                                    Config.setStateValue("display.extraDim.intensity", Math.round(intensity * 100) / 100);
                                }
                            }
                        }
                    }

                    // Auto-Rotate & DND toggles
                    Grid {
                        width: parent.width
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        ToggleTile {
                            width: Math.floor((parent.width - 10) / 2)
                            autoToggle: false
                            iconText: "󰑓"
                            title: "Auto-Rotate"
                            subtitle: root.autoRotateEnabled ? "On" : "Locked"
                            checked: root.autoRotateEnabled
                            onToggled: function(next) {
                                Config.setStateValue("tablet.autoRotate", next);
                            }
                        }

                        ToggleTile {
                            width: Math.floor((parent.width - 10) / 2)
                            autoToggle: false
                            iconText: (root.notificationService && root.notificationService.dnd) ? "󰂛" : "󰂚"
                            title: "Do Not Disturb"
                            subtitle: (root.notificationService && root.notificationService.dnd) ? "On" : "Off"
                            checked: root.notificationService ? root.notificationService.dnd : false
                            onToggled: function(next) {
                                if (root.notificationService) root.notificationService.setDnd(next);
                                else Config.setStateValue("notifications.dnd", next);
                            }
                        }

                        ToggleTile {
                            width: Math.floor((parent.width - 10) / 2)
                            autoToggle: false
                            iconText: "󰌌"
                            title: "Auto OSK"
                            subtitle: (root.oskAutoService ? root.oskAutoService.autoShowEnabled : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false))
                                ? "Auto"
                                : "Off"
                            checked: root.oskAutoService
                                ? root.oskAutoService.autoShowEnabled
                                : (!Config.tablet || !Config.tablet.osk || Config.tablet.osk.autoShow !== false)
                            onToggled: function(next) {
                                if (root.oskAutoService) root.oskAutoService.setAutoShow(next);
                                else Config.setStateValue("tablet.osk.autoShow", next);
                            }
                        }
                        ToggleTile {
                            width: Math.floor((parent.width - 10) / 2)
                            autoToggle: false
                            iconText: "󰾆"
                            title: "Reduced Motion"
                            subtitle: Theme.reducedMotion ? "On" : "Off"
                            checked: Theme.reducedMotion
                            onToggled: function(next) {
                                Theme.setReducedMotion(next);
                            }
                        }
                    }

                    // C3: Font Scale
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Font Scale"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { scale: 0.90, label: "90%" },
                                    { scale: 1.00, label: "100%" },
                                    { scale: 1.10, label: "110%" },
                                    { scale: 1.20, label: "120%" }
                                ]
                                delegate: Rectangle {
                                    id: fontScaleOpt
                                    required property var modelData
                                    readonly property bool selected: Math.abs(Theme.fontScale - modelData.scale) < 0.02
                                    height: 36
                                    width: fontScaleTxt.implicitWidth + 24
                                    radius: Theme.radiusPill
                                    color: selected ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: selected ? Theme.accent : Theme.hairline

                                    Text {
                                        id: fontScaleTxt
                                        anchors.centerIn: parent
                                        text: fontScaleOpt.modelData.label
                                        color: fontScaleOpt.selected ? Theme.accentFg : Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Theme.setFontScale(fontScaleOpt.modelData.scale)
                                    }
                                }
                            }
                        }
                    }

                    // C3: Corner Style
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Corner Style"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "sharp", label: "Sharp" },
                                    { id: "rounded", label: "Rounded" },
                                    { id: "pill", label: "Pill" }
                                ]
                                delegate: Rectangle {
                                    id: radiusOpt
                                    required property var modelData
                                    readonly property bool selected: Theme.radiusStyle === modelData.id
                                    height: 36
                                    width: radiusTxt.implicitWidth + 24
                                    radius: Theme.radiusPill
                                    color: selected ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: selected ? Theme.accent : Theme.hairline

                                    Text {
                                        id: radiusTxt
                                        anchors.centerIn: parent
                                        text: radiusOpt.modelData.label
                                        color: radiusOpt.selected ? Theme.accentFg : Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Theme.setRadiusStyle(radiusOpt.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    // C3: Density
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Density"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.DemiBold
                        }

                        Row {
                            spacing: 8
                            Repeater {
                                model: [
                                    { id: "compact", label: "Compact" },
                                    { id: "comfortable", label: "Comfortable" },
                                    { id: "spacious", label: "Spacious" }
                                ]
                                delegate: Rectangle {
                                    id: densityOpt
                                    required property var modelData
                                    readonly property bool selected: Theme.density === modelData.id
                                    height: 36
                                    width: densityTxt.implicitWidth + 24
                                    radius: Theme.radiusPill
                                    color: selected ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: selected ? Theme.accent : Theme.hairline

                                    Text {
                                        id: densityTxt
                                        anchors.centerIn: parent
                                        text: densityOpt.modelData.label
                                        color: densityOpt.selected ? Theme.accentFg : Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(12)
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: Theme.setDensity(densityOpt.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    // C3: Surface Opacity slider
                    Column {
                        width: parent.width
                        spacing: 6

                        Item {
                            width: parent.width
                            height: 20

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Surface Opacity"
                                color: Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: Font.DemiBold
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(Theme.surfaceOpacity * 100) + "%"
                                color: Theme.inkHi
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(12)
                            }
                        }

                        PillSlider {
                            width: parent.width
                            iconText: "󰗘"
                            value: Math.max(0.0, Math.min(1.0, (Theme.surfaceOpacity - 0.65) / 0.35))
                            onMoved: function(v) {
                                const op = 0.65 + Math.max(0.0, Math.min(1.0, v)) * 0.35;
                                Theme.setSurfaceOpacity(op);
                            }
                        }
                    }

                    // C2: Quick Settings Tiles visibility/order toggle section
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "Quick Settings Tiles"
                            color: Theme.inkMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.DemiBold
                        }

                        Flow {
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: root.allQsTileIds
                                delegate: Rectangle {
                                    id: qsTileChip
                                    required property string modelData
                                    readonly property bool enabledTile: root.activeQsTiles.indexOf(modelData) !== -1
                                    height: 30
                                    width: qsChipTxt.implicitWidth + 20
                                    radius: Theme.radiusPill
                                    color: enabledTile ? Theme.accent : Theme.surfaceTonal
                                    border.width: 1
                                    border.color: enabledTile ? Theme.accent : Theme.hairline

                                    Text {
                                        id: qsChipTxt
                                        anchors.centerIn: parent
                                        text: QuickSettingsLayoutModel.tileLabel(qsTileChip.modelData)
                                        color: qsTileChip.enabledTile ? Theme.accentFg : Theme.inkMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: root.toggleQsTile(qsTileChip.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
