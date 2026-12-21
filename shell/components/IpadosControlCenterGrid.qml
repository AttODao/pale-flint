pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Architectural Mineral 1-screen no-scroll modular Control Center grid sized cleanly for
// both 1600x1068 landscape and 1068x1600 portrait inside QuickSettingsShade.
// - Row 1: 2x2 Connectivity module + MPRIS Media card
// - Row 2: 2x2 square quick tiles (dark-only mineral indicator) + Brightness/Volume ChannelSliders & mixer toggle
// - Row 3: Compact chamfered icon tile strip
Item {
    id: root

    property var audioService: null
    property var brightnessService: null
    property var networkService: null
    property var bluetoothService: null
    property var notificationService: null
    property var mprisService: null
    property var sensorService: null
    property var droidloomService: null
    property var gameModeService: null
    property var displayModeService: null
    property var chargeLimitService: null
    property var extraDimOverlay: null
    property bool tailscaleConnected: false
    property bool mixerExpanded: false

    signal closeRequested()
    signal tailscaleRequested()
    signal droidloomRequested()
    signal clipboardRequested()
    signal quickNoteRequested()
    signal mixerToggleRequested()
    signal expandDrawerRequested(string drawer)

    readonly property int moduleGap: 12
    readonly property int colWidth: Math.max(150, Math.floor((width - moduleGap) / 2))
    readonly property int rightColWidth: Math.max(150, width - colWidth - moduleGap)
    readonly property int mixerBtnWidth: 38
    readonly property int sliderGap: 8
    readonly property int sliderWidth: Math.max(52, Math.min(68, Math.floor((rightColWidth - mixerBtnWidth - sliderGap * 2) / 2)))

    readonly property bool wifiEnabled: !!(networkService && networkService.wifiEnabled)
    readonly property bool btEnabled: !!(bluetoothService && bluetoothService.enabled)
    readonly property bool dndEnabled: !!(notificationService && notificationService.dnd)
    readonly property bool rotationLocked: sensorService ? sensorService.rotationLocked : Profile.rotationLocked
    readonly property bool nightlightEnabled: !!(Config.nightlight && Config.nightlight.enabled)
    readonly property bool gameModeActive: !!(gameModeService && gameModeService.active)
    readonly property bool extraDimEnabled: !!(extraDimOverlay && extraDimOverlay.dimEnabled)
    readonly property bool droidloomRunning: !!(droidloomService && droidloomService.running)
    readonly property bool quickNoteEnabled: !Config.integrations || !Config.integrations.quickNote || Config.integrations.quickNote.enable !== false
    readonly property bool refreshRateVisible: !!(displayModeService && displayModeService.available && displayModeService.availableRates && displayModeService.availableRates.length > 1)
    readonly property bool chargeLimitVisible: !!(chargeLimitService && chargeLimitService.supported)
    readonly property bool hasMediaPlayer: !!(mprisService && mprisService.hasPlayer)
    readonly property int streamCount: (audioService && audioService.appStreams) ? audioService.appStreams.length : 0

    implicitWidth: 392
    implicitHeight: gridCol.implicitHeight

    component ConnectivityCell: Item {
        id: cell

        property string iconText: ""
        property string labelText: ""
        property bool checked: false
        property bool expandable: false
        property string toggleObjectName: ""
        property string expandObjectName: ""
        property string iconObjectName: ""

        signal toggled()
        signal expanded()

        height: 62

        MouseArea {
            objectName: cell.toggleObjectName
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: cell.expandable ? expandZone.left : parent.right
            hoverEnabled: false
            onClicked: cell.toggled()
            onPressAndHold: if (cell.expandable) cell.expanded()
        }

        Column {
            id: contentCol
            anchors.centerIn: parent
            width: parent.width
            spacing: 4

            ChamferSurface {
                id: iconBox
                objectName: cell.iconObjectName
                anchors.horizontalCenter: parent.horizontalCenter
                width: 40
                height: 40
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: cell.checked ? Theme.chalkSurface : Theme.flintWell
                borderColor: cell.checked ? Theme.chalkSurface : Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                cornerNotch: cell.checked
                sparkColor: Theme.sparkAmber

                Text {
                    anchors.centerIn: parent
                    text: cell.iconText
                    color: cell.checked ? Theme.inkOnChalk : Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: 18
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 8
                height: 14
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: String(cell.labelText || "").toUpperCase()
                color: cell.checked ? Theme.chalkText : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
                elide: Text.ElideRight
            }
        }

        Item {
            id: expandZone
            visible: cell.expandable
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 20

            Text {
                objectName: cell.expandObjectName ? (cell.expandObjectName + "Glyph") : ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: contentCol.y + iconBox.y + Math.round((iconBox.height - height) / 2)
                text: "󰅀"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 13
            }

            MouseArea {
                objectName: cell.expandObjectName
                anchors.fill: parent
                hoverEnabled: false
                onClicked: cell.expanded()
            }
        }
    }

    component SquareTile: ChamferSurface {
        id: sqTile

        property string iconText: ""
        property string labelText: ""
        property bool checked: false

        signal tapped()

        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: sqTap.pressed
            ? Theme.surfacePress
            : (sqTile.checked ? Theme.chalkSurface : Theme.flintPlate)
        borderColor: sqTile.checked ? Theme.chalkSurface : Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        cornerNotch: sqTile.checked
        sparkColor: Theme.sparkAmber

        Column {
            anchors.centerIn: parent
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: sqTile.iconText
                color: sqTile.checked ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: 20
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, sqTile.width - 10)
                horizontalAlignment: Text.AlignHCenter
                text: String(sqTile.labelText || "").toUpperCase()
                color: sqTile.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
                elide: Text.ElideRight
            }
        }

        TapHandler {
            id: sqTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: sqTile.tapped()
        }
    }

    component StripIconButton: ChamferSurface {
        id: stripBtn

        property string iconText: ""
        property string accessibleLabel: ""
        property bool checked: false

        signal tapped()

        width: 44
        height: 44
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferSm
        fillColor: stripTap.pressed
            ? Theme.surfacePress
            : (stripBtn.checked ? Theme.chalkSurface : Theme.flintWell)
        borderColor: stripBtn.checked ? Theme.chalkSurface : Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        cornerNotch: stripBtn.checked
        sparkColor: Theme.sparkAmber

        Accessible.role: Accessible.Button
        Accessible.name: stripBtn.accessibleLabel

        Text {
            anchors.centerIn: parent
            text: stripBtn.iconText
            color: stripBtn.checked ? Theme.inkOnChalk : Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: 18
        }

        TapHandler {
            id: stripTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: stripBtn.tapped()
        }
    }

    Column {
        id: gridCol
        width: parent.width
        spacing: root.moduleGap

        // Row 1: 2x2 Connectivity Module + Media Card
        Row {
            width: parent.width
            spacing: root.moduleGap

            ChamferSurface {
                id: connModule
                objectName: "ipadosConnModule"
                width: root.colWidth
                height: 152
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferMd
                fillColor: Theme.flintPlate
                borderColor: Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                insetHairline: true

                Grid {
                    id: connGrid
                    anchors.centerIn: parent
                    readonly property int visualCenterOffset: -Math.min(7, Math.max(0, Math.floor((connModule.width - width) / 2) - 3))
                    anchors.horizontalCenterOffset: visualCenterOffset
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    readonly property int cellW: Math.max(60, Math.floor((connModule.width - 20 - columnSpacing) / 2))
                    readonly property int cellH: Math.max(56, Math.floor((connModule.height - 20 - rowSpacing) / 2))
                    width: cellW * 2 + columnSpacing
                    height: cellH * 2 + rowSpacing

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosWifiIcon"
                        toggleObjectName: "ipadosWifiBtn"
                        expandObjectName: "ipadosWifiExpandBtn"
                        iconText: root.networkService ? root.networkService.iconText : "󰤨"
                        labelText: "Wi-Fi"
                        checked: root.wifiEnabled
                        expandable: true
                        onToggled: if (root.networkService) root.networkService.setWifiEnabled(!root.wifiEnabled)
                        onExpanded: root.expandDrawerRequested("wifi")
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosBtIcon"
                        toggleObjectName: "ipadosBtBtn"
                        expandObjectName: "ipadosBtExpandBtn"
                        iconText: root.bluetoothService ? root.bluetoothService.iconText : "󰂯"
                        labelText: "BT"
                        checked: root.btEnabled
                        expandable: true
                        onToggled: if (root.bluetoothService) root.bluetoothService.setEnabled(!root.btEnabled)
                        onExpanded: root.expandDrawerRequested("bluetooth")
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosTailscaleIcon"
                        toggleObjectName: "ipadosTailscaleBtn"
                        iconText: "󰖂"
                        labelText: "VPN"
                        checked: root.tailscaleConnected
                        expandable: false
                        onToggled: root.tailscaleRequested()
                    }

                    ConnectivityCell {
                        width: connGrid.cellW
                        height: connGrid.cellH
                        iconObjectName: "ipadosDndIcon"
                        toggleObjectName: "ipadosDndBtn"
                        iconText: root.dndEnabled ? "󰂛" : "󰂚"
                        labelText: "DND"
                        checked: root.dndEnabled
                        expandable: false
                        onToggled: {
                            const next = !root.dndEnabled;
                            if (root.notificationService) root.notificationService.setDnd(next);
                            else Config.setStateValue("notifications.dnd", next);
                        }
                    }
                }
            }

            ChamferSurface {
                id: mediaCard
                objectName: "ipadosMediaCard"
                width: root.rightColWidth
                height: 152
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

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    Row {
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            width: 40
                            height: 40
                            radius: 0
                            color: root.hasMediaPlayer ? Theme.flintWell : Theme.flintBase
                            border.width: Theme.borderWidth
                            border.color: (root.mprisService && root.mprisService.isPlaying) ? Theme.sparkAmber : Theme.hairlineOuter
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 1
                                source: (root.mprisService && root.mprisService.trackArtUrl)
                                    ? String(root.mprisService.trackArtUrl)
                                    : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: root.hasMediaPlayer && status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !(root.hasMediaPlayer && root.mprisService && root.mprisService.trackArtUrl && String(root.mprisService.trackArtUrl).length > 0)
                                text: "󰎈"
                                color: root.hasMediaPlayer ? Theme.sparkAmber : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 16
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(40, parent.width - 50)
                            spacing: 2

                            Text {
                                width: parent.width
                                text: root.hasMediaPlayer
                                    ? ((root.mprisService && root.mprisService.trackTitle && String(root.mprisService.trackTitle).length > 0)
                                        ? String(root.mprisService.trackTitle)
                                        : ((root.mprisService && root.mprisService.identity) ? String(root.mprisService.identity) : "Now Playing"))
                                    : "NO MEDIA"
                                color: root.hasMediaPlayer ? Theme.chalkText : Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(13)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: root.hasMediaPlayer && root.mprisService
                                    ? String(root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                    : "IDLE"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(10)
                                font.letterSpacing: 0.6
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 1
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8

                        IconButton {
                            objectName: "ipadosMediaPrev"
                            iconText: "󰒮"
                            variant: "tonal"
                            buttonSize: 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "Previous track"
                            onClicked: if (root.mprisService) root.mprisService.previous()
                        }

                        IconButton {
                            objectName: "ipadosMediaPlayPause"
                            iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                            variant: root.hasMediaPlayer ? "accent" : "tonal"
                            buttonSize: 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "Play or pause"
                            onClicked: if (root.mprisService) root.mprisService.togglePlaying()
                        }

                        IconButton {
                            objectName: "ipadosMediaNext"
                            iconText: "󰒭"
                            variant: "tonal"
                            buttonSize: 40
                            radius: Theme.chamferSm
                            enabled: root.hasMediaPlayer
                            opacity: root.hasMediaPlayer ? 1.0 : 0.45
                            accessibleLabel: "Next track"
                            onClicked: if (root.mprisService) root.mprisService.next()
                        }
                    }
                }
            }
        }

        // Row 2: 2x2 Square Quick Tiles + Brightness/Volume ChannelSliders & Mixer button
        Row {
            width: parent.width
            spacing: root.moduleGap

            Grid {
                id: squareGrid
                objectName: "ipadosSquareTiles"
                width: root.colWidth
                height: 152
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                readonly property int tileW: Math.max(60, Math.floor((width - columnSpacing) / 2))
                readonly property int tileH: Math.max(60, Math.floor((height - rowSpacing) / 2))

                SquareTile {
                    objectName: "ipadosRotationLockTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: root.rotationLocked ? "󰌾" : "󰑓"
                    labelText: root.rotationLocked ? "Locked" : "Rotate"
                    checked: root.rotationLocked
                    onTapped: {
                        const next = !root.rotationLocked;
                        if (root.sensorService) root.sensorService.setRotationLocked(next);
                        else Config.setStateValue("tablet.autoRotate", !next);
                    }
                }

                SquareTile {
                    objectName: "ipadosNightlightTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: "󰖔"
                    labelText: "Night"
                    checked: root.nightlightEnabled
                    onTapped: Config.setStateValue("nightlight.enabled", !root.nightlightEnabled)
                }

                // Dark-only mineral indicator (Light/Dark toggle removed).
                RecessedWell {
                    objectName: "ipadosThemeModeTile"
                    width: parent.tileW
                    height: parent.tileH
                    chamferTR: true
                    chamferSize: Theme.chamferMd
                    fillColor: Theme.flintWell

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 6
                            height: 6
                            radius: 0
                            color: Theme.sparkAmber
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "DARK"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.Bold
                            font.letterSpacing: 0.8
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "MINERAL"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(9)
                            font.letterSpacing: 0.6
                        }
                    }
                }

                SquareTile {
                    objectName: "ipadosWindowedTile"
                    width: parent.tileW
                    height: parent.tileH
                    iconText: "󰕮"
                    labelText: "Window"
                    checked: Profile.isTabletWindowed
                    onTapped: Profile.setTabletDisplayMode(Profile.isTabletWindowed ? "fullscreen" : "windowed")
                }
            }

            Row {
                id: sliderRow
                objectName: "ipadosSliderRow"
                width: root.rightColWidth
                height: 152
                spacing: root.sliderGap

                ChannelSlider {
                    id: brightnessSlider
                    objectName: "ipadosBrightnessSlider"
                    orientation: Qt.Vertical
                    width: root.sliderWidth
                    height: 152
                    cornerChamfer: Theme.chamferMd
                    iconText: "󰃠"
                    interactive: root.brightnessService !== null
                    value: root.brightnessService ? root.brightnessService.brightness : 0.7
                    onMoved: function(v) {
                        if (root.brightnessService) root.brightnessService.setBrightness(v);
                    }
                }

                ChannelSlider {
                    id: volumeSlider
                    objectName: "ipadosVolumeSlider"
                    orientation: Qt.Vertical
                    width: root.sliderWidth
                    height: 152
                    cornerChamfer: Theme.chamferMd
                    iconText: (root.audioService && root.audioService.muted) ? "󰝟" : "󰕾"
                    interactive: root.audioService !== null
                    value: root.audioService ? root.audioService.volume : 0.5
                    onMoved: function(v) {
                        if (root.audioService) root.audioService.setVolume(v);
                    }
                }

                ChamferSurface {
                    id: mixerToggleBtn
                    objectName: "ipadosMixerToggleBtn"
                    width: root.mixerBtnWidth
                    height: 152
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferMd
                    fillColor: mixerTap.pressed
                        ? Theme.surfacePress
                        : (root.mixerExpanded ? Theme.chalkSurface : Theme.flintPlate)
                    borderColor: root.mixerExpanded ? Theme.chalkSurface : Theme.hairlineOuter
                    borderWidth: Theme.borderWidth
                    cornerNotch: root.mixerExpanded
                    sparkColor: Theme.sparkAmber

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰓃"
                            color: root.mixerExpanded ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: 16
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.mixerExpanded ? "󰅃" : "󰅀"
                            color: root.mixerExpanded ? Theme.inkOnChalk : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }
                    }

                    InlayBadge {
                        visible: root.streamCount > 0
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.rightMargin: 5
                        text: String(root.streamCount)
                        active: !root.mixerExpanded
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        horizontalPadding: 4
                        verticalPadding: 1
                        fontPixelSize: Theme.px(9)
                        inactiveFillColor: Theme.flintWell
                        inactiveTextColor: Theme.sparkAmber
                        borderColor: Theme.sparkAmber
                    }

                    TapHandler {
                        id: mixerTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.mixerToggleRequested()
                    }
                }
            }
        }

        // Row 3: Compact Icon Tile Strip
        ChamferSurface {
            objectName: "ipadosTileStrip"
            width: parent.width
            height: 58
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintPlate
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Row {
                anchors.centerIn: parent
                spacing: 8

                StripIconButton {
                    objectName: "ipadosStripGameMode"
                    iconText: "󰊗"
                    accessibleLabel: "Game Mode"
                    checked: root.gameModeActive
                    onTapped: {
                        if (root.gameModeService) root.gameModeService.toggle();
                        else Config.setStateValue("tablet.gameModeManual", !(Config.tablet && Config.tablet.gameModeManual));
                    }
                }

                StripIconButton {
                    objectName: "ipadosStripExtraDim"
                    iconText: "󰃞"
                    accessibleLabel: "Extra Dim"
                    checked: root.extraDimEnabled
                    onTapped: if (root.extraDimOverlay) root.extraDimOverlay.toggle()
                }

                StripIconButton {
                    objectName: "ipadosStripQuickNote"
                    visible: root.quickNoteEnabled
                    iconText: "󰎚"
                    accessibleLabel: "Quick Note"
                    onTapped: {
                        root.closeRequested();
                        root.quickNoteRequested();
                    }
                }

                StripIconButton {
                    objectName: "ipadosStripDroidloom"
                    iconText: "󰀲"
                    accessibleLabel: "Droidloom"
                    checked: root.droidloomRunning
                    onTapped: {
                        if (root.droidloomService) root.droidloomService.toggle();
                        else root.droidloomRequested();
                    }
                }

                StripIconButton {
                    objectName: "ipadosStripClipboard"
                    iconText: "󰅌"
                    accessibleLabel: "Clipboard"
                    onTapped: {
                        root.closeRequested();
                        root.clipboardRequested();
                    }
                }

                StripIconButton {
                    objectName: "ipadosStripRefreshRate"
                    visible: root.refreshRateVisible
                    iconText: "󰍹"
                    accessibleLabel: "Refresh Rate"
                    checked: !!(root.displayModeService && root.displayModeService.currentHz >= 90)
                    onTapped: if (root.displayModeService) root.displayModeService.cycleRefreshRate()
                }

                StripIconButton {
                    objectName: "ipadosStripChargeLimit"
                    visible: root.chargeLimitVisible
                    iconText: "󰂄"
                    accessibleLabel: "Charge Limit"
                    checked: !!(root.chargeLimitService && root.chargeLimitService.enabled)
                    onTapped: if (root.chargeLimitService) root.chargeLimitService.toggle()
                }
            }
        }
    }
}
