pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../components"

// Lightweight runtime settings editor persisting changes ONLY to state.json
// (never mutates declarative Nix-managed config.json).
OverlayPanelWindow {
    id: root

    property var notificationService: null
    property var oskAutoService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null

    panelNamespace: "pale-flint-settings"
    onDismissRequested: root.close()

    readonly property bool autoRotateEnabled: !Config.tablet || Config.tablet.autoRotate !== false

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

    ChamferSurface {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Profile.navBarHeight / 2)
        width: Math.min(parent.width - 32, 480)
        height: Math.min(parent.height - 96 - Profile.navBarHeight, settingsCol.implicitHeight + 40)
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

            Flickable {
                anchors.fill: parent
                anchors.margins: 20
                contentHeight: settingsCol.implicitHeight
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
                            text: "SETTINGS"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(13)
                            font.weight: Font.Bold
                            font.letterSpacing: 1.0
                        }

                        IconButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            iconText: "✕"
                            variant: "ghost"
                            radius: Theme.chamferSm
                            buttonSize: 34
                            accessibleLabel: "Close settings"
                            onClicked: root.close()
                        }
                    }

                    // Dark-only mineral theme indicator (Light/Dark toggle removed)
                    RecessedWell {
                        width: parent.width
                        height: 36
                        fillColor: Theme.flintWell

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 0
                                color: Theme.sparkAmber
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "ARCHITECTURAL MINERAL // DARK"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                            }
                        }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Palette Preset"
                        optionWidth: 112
                        fontSize: Theme.px(11)
                        monospace: true
                        currentValue: Theme.preset
                        options: [
                            { value: "architectural-mineral", label: "Mineral" },
                            { value: "monochrome", label: "Monochrome" },
                            { value: "everforest", label: "Everforest" }
                        ]
                        onSelected: function(v) {
                            Config.setStateValue("theme.customPalettePath", "");
                            Config.setStateValue("theme.preset", v);
                        }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Tablet Navigation"
                        optionWidth: 124
                        fontSize: Theme.px(13)
                        currentValue: Profile.navBarMode
                        options: [
                            { value: "gestures", label: "Gestures" },
                            { value: "buttons", label: "3-Button Bar" }
                        ]
                        onSelected: function(v) { Profile.setNavBarMode(v); }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Profile / Convergence"
                        optionHeight: 34
                        optionWidth: 92
                        fontSize: Theme.px(13)
                        currentValue: Profile.convergenceOverride
                        options: ["auto", "tablet", "laptop", "desktop"]
                        onSelected: function(v) { Profile.setConvergenceOverride(v); }
                    }

                    SegmentedChoiceRow {
                        visible: !!(root.displayModeService && root.displayModeService.available && root.displayModeService.availableRates.length > 0)
                        width: parent.width
                        title: "Refresh Rate"
                        optionWidth: 78
                        monospace: true
                        fontSize: Theme.px(12)
                        currentValue: root.displayModeService ? root.displayModeService.currentHz : -1
                        options: {
                            const rates = root.displayModeService ? root.displayModeService.availableRates : [];
                            const out = [];
                            for (let i = 0; i < rates.length; i++) {
                                out.push({ value: rates[i], label: rates[i] + " Hz" });
                            }
                            return out;
                        }
                        onSelected: function(v) {
                            if (root.displayModeService) root.displayModeService.setRefreshRate(v);
                        }
                    }

                    SegmentedChoiceRow {
                        visible: !!(root.chargeLimitService && root.chargeLimitService.supported)
                        width: parent.width
                        title: "Charge Limit"
                        optionWidth: 72
                        monospace: true
                        fontSize: Theme.px(12)
                        currentValue: root.chargeLimitService ? root.chargeLimitService.targetLimit : -1
                        options: [
                            { value: 75, label: "75%" },
                            { value: 80, label: "80%" },
                            { value: 85, label: "85%" },
                            { value: 90, label: "90%" }
                        ]
                        onSelected: function(v) {
                            if (root.chargeLimitService) root.chargeLimitService.setLimit(v);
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
                                text: "EXTRA DIM INTENSITY"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                            }

                            Text {
                                text: root.extraDimOverlay
                                    ? (Math.round(root.extraDimOverlay.dimIntensity * 100) + "%")
                                    : "35%"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        ChannelSlider {
                            width: parent.width
                            height: 40
                            orientation: Qt.Horizontal
                            iconText: "󰃞"
                            label: "DIM"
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

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Font Scale"
                        fontSize: Theme.px(12)
                        useAccentText: true
                        accentBorder: true
                        currentValue: Theme.fontScale
                        isSelectedFn: function(optVal, curVal) { return Math.abs(Number(curVal) - Number(optVal)) < 0.02; }
                        options: [
                            { value: 0.90, label: "90%" },
                            { value: 1.00, label: "100%" },
                            { value: 1.10, label: "110%" },
                            { value: 1.20, label: "120%" }
                        ]
                        onSelected: function(v) { Theme.setFontScale(v); }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Corner Style"
                        fontSize: Theme.px(12)
                        useAccentText: true
                        accentBorder: true
                        currentValue: Theme.radiusStyle
                        options: [
                            { value: "sharp", label: "Sharp" },
                            { value: "rounded", label: "Rounded" },
                            { value: "pill", label: "Pill" }
                        ]
                        onSelected: function(v) { Theme.setRadiusStyle(v); }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        title: "Density"
                        fontSize: Theme.px(12)
                        useAccentText: true
                        accentBorder: true
                        currentValue: Theme.density
                        options: [
                            { value: "compact", label: "Compact" },
                            { value: "comfortable", label: "Comfortable" },
                            { value: "spacious", label: "Spacious" }
                        ]
                        onSelected: function(v) { Theme.setDensity(v); }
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
                                text: "SURFACE OPACITY"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(Theme.surfaceOpacity * 100) + "%"
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        ChannelSlider {
                            width: parent.width
                            height: 40
                            orientation: Qt.Horizontal
                            iconText: "󰗘"
                            label: "OPACITY"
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
                            text: "QUICK SETTINGS TILES"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                        }

                        Flow {
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: root.allQsTileIds
                                delegate: InlayBadge {
                                    id: qsTileChip
                                    required property string modelData
                                    readonly property bool enabledTile: root.activeQsTiles.indexOf(modelData) !== -1
                                    text: QuickSettingsLayoutModel.tileLabel(qsTileChip.modelData)
                                    uppercase: false
                                    active: qsTileChip.enabledTile
                                    showCornerNotch: qsTileChip.enabledTile
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(11)
                                    horizontalPadding: 10
                                    verticalPadding: 6
                                    clickable: true
                                    onClicked: root.toggleQsTile(qsTileChip.modelData)
                                }
                            }
                        }
                    }
                }
            }
    }
}
