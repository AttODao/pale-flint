pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/AudioMixerModel.js" as MixerModel
import "../core/ListUtil.js" as ListUtil

// Shared brightness + audio ChannelSliders (with master mute & overdrive cap), per-app mixer,
// AUDIO OUTPUT sink picker, and AUDIO INPUT source picker + mic mute/level.
// Used by ControlCenter (desktop/laptop), QuickSettingsShade (tablet), and the audio sub-view.
Column {
    id: root

    property var audioService: null
    property var brightnessService: null
    property bool mixerExpanded: false
    property bool showSliders: true
    property bool showAudioDetailsLink: false
    property bool showMixerToggle: true
    property int mixerButtonWidth: Profile.isTablet ? 48 : 40
    property int sliderSpacing: 12

    signal mixerToggleRequested()
    signal audioSubViewRequested()

    spacing: sliderSpacing

    readonly property int _rowHeight: Profile.isTablet ? 48 : 44
    readonly property int _muteBtnWidth: Profile.isTablet ? 48 : 40
    readonly property int _readoutWidth: 54
    readonly property real _brightnessVal: root.brightnessService ? Math.max(0, Math.min(1, Number(root.brightnessService.brightness))) : 0.7
    readonly property real _maxVolume: (root.audioService && typeof root.audioService.maxVolume === "number" && root.audioService.maxVolume > 0)
        ? MixerModel.clampVolume(root.audioService.maxVolume, 1.5)
        : 1.0
    readonly property bool _overdriveActive: root._maxVolume > 1.01
    readonly property real _volumeVal: root.audioService ? MixerModel.clampVolume(root.audioService.volume, root._maxVolume) : 0.5
    readonly property bool _volumeOver100: !root._audioMuted && root._volumeVal > 1.005
    readonly property bool _audioMuted: !!(root.audioService && root.audioService.muted)
    readonly property real _sourceVolumeVal: root.audioService ? MixerModel.clampStreamVolume(root.audioService.sourceVolume) : 0.0
    readonly property bool _sourceMuted: !!(root.audioService && root.audioService.sourceMuted)
    readonly property var _appStreams: (root.audioService && ListUtil.isListLike(root.audioService.appStreams))
        ? ListUtil.toArray(root.audioService.appStreams)
        : []
    readonly property int _streamCount: root._appStreams.length
    readonly property var _sinks: (root.audioService && ListUtil.isListLike(root.audioService.sinks))
        ? ListUtil.toArray(root.audioService.sinks)
        : []
    readonly property var _sources: (root.audioService && ListUtil.isListLike(root.audioService.sources))
        ? ListUtil.toArray(root.audioService.sources)
        : []
    readonly property bool _hasInputControls: !!(root.audioService && (root.audioService.defaultSource || root._sources.length > 0))

    // Brightness channel
    Row {
        visible: root.showSliders && root.brightnessService !== null
        width: parent.width
        spacing: 8

        ChamferSurface {
            width: root._muteBtnWidth
            height: root._rowHeight
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintWell
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Text {
                anchors.centerIn: parent
                text: "󰃠"
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: 16
            }
        }

        ChannelSlider {
            width: Math.max(80, parent.width - root._muteBtnWidth - root._readoutWidth - 16)
            height: root._rowHeight
            orientation: Qt.Horizontal
            label: "BRT"
            value: root._brightnessVal
            onMoved: function(v) {
                if (root.brightnessService) root.brightnessService.setBrightness(v);
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: root._readoutWidth
            spacing: 4

            Text {
                anchors.right: parent.right
                text: Math.round(root._brightnessVal * 100) + "%"
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            SegmentedMeter {
                width: parent.width
                height: 5
                segments: 5
                gap: 2
                value: root._brightnessVal
                fillColor: Theme.sparkAmber
            }
        }
    }

    // Master volume channel + dedicated mute buttons + mixer toggle
    Row {
        visible: root.showSliders && root.audioService !== null
        width: parent.width
        spacing: 8

        ChamferSurface {
            id: masterMuteIconBtn
            objectName: "masterMuteIconBtn"
            width: root._muteBtnWidth
            height: root._rowHeight
            activeFocusOnTab: enabled && visible
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: muteIconTap.pressed
                ? Theme.surfacePress
                : (root._audioMuted ? Theme.dangerBg : Theme.flintPlate)
            borderColor: masterMuteIconBtn.activeFocus
                ? Theme.focusRing
                : (root._audioMuted ? Theme.dangerOxide : Theme.controlBorder)
            borderWidth: masterMuteIconBtn.activeFocus ? 2 : Theme.borderWidth

            Accessible.role: Accessible.Button
            Accessible.name: root._audioMuted ? "ミュート解除" : "ミュート"
            Accessible.checkable: true
            Accessible.checked: root._audioMuted

            Keys.onReturnPressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }
            Keys.onEnterPressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }
            Keys.onSpacePressed: function(event) { if (root.audioService) root.audioService.toggleMute(); event.accepted = true; }

            Text {
                anchors.centerIn: parent
                text: root._audioMuted ? "󰝟" : (root._volumeVal < 0.35 ? "󰕿" : (root._volumeVal < 0.7 ? "󰖀" : "󰕾"))
                color: root._audioMuted ? Theme.dangerOxide : (root._volumeOver100 ? Theme.sparkAmber : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 16
            }

            TapHandler {
                id: muteIconTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: if (root.audioService) root.audioService.toggleMute()
            }
        }

        ChannelSlider {
            id: masterVolumeSlider
            objectName: "masterVolumeSlider"
            width: Math.max(80, parent.width - root._muteBtnWidth - root._readoutWidth - (root.showMixerToggle ? (root.mixerButtonWidth + 24) : 16))
            height: root._rowHeight
            orientation: Qt.Horizontal
            label: root._audioMuted ? "MUTE" : (root._volumeOver100 ? "BOOST" : "VOL")
            from: 0.0
            to: root._maxVolume
            value: root._volumeVal
            markerRatio: root._overdriveActive ? (1.0 / root._maxVolume) : -1.0
            mutedStyle: root._audioMuted
            onMoved: function(v) {
                if (root.audioService) root.audioService.setVolume(v);
            }
        }

        // Pure visual readout matching Brightness readout; mute lives on leading masterMuteIconBtn (PF-11).
        Item {
            id: masterMuteReadout
            objectName: "masterMuteReadout"
            width: root._readoutWidth
            height: root._rowHeight

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 4

                Text {
                    anchors.right: parent.right
                    text: root._audioMuted ? "ミュート" : MixerModel.formatPercentWithCap(root._volumeVal, root._maxVolume)
                    color: root._audioMuted
                        ? Theme.dangerOxide
                        : (root._volumeOver100 ? Theme.sparkAmber : Theme.chalkText)
                    font.family: root._audioMuted ? Theme.fontSans : Theme.fontMono
                    font.pixelSize: Theme.px(root._audioMuted ? 10 : 11)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }

                SegmentedMeter {
                    width: parent.width
                    height: 5
                    segments: 5
                    gap: 2
                    value: root._audioMuted ? 0 : Math.min(1, root._volumeVal / root._maxVolume)
                    low: root._audioMuted
                    fillColor: root._volumeOver100 ? Theme.sparkAmber : Theme.chalkSurface
                    lowColor: Theme.dangerOxide
                }
            }
        }

        ChamferSurface {
            id: mixerToggleBtn
            objectName: "mixerToggleBtn"
            visible: root.showMixerToggle
            width: root.mixerButtonWidth
            height: root._rowHeight
            activeFocusOnTab: enabled && visible
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: mixerTap.pressed
                ? Theme.surfacePress
                : (root.mixerExpanded ? Theme.chalkSurface : Theme.flintPlate)
            borderColor: mixerToggleBtn.activeFocus
                ? Theme.focusRing
                : (root.mixerExpanded ? Theme.chalkSurface : Theme.controlBorder)
            borderWidth: mixerToggleBtn.activeFocus ? 2 : Theme.borderWidth
            cornerNotch: root.mixerExpanded
            sparkColor: Theme.sparkAmber

            Accessible.role: Accessible.Button
            Accessible.name: root.mixerExpanded ? "オーディオ詳細を閉じる" : "オーディオ詳細を開く"
            Accessible.checkable: true
            Accessible.checked: root.mixerExpanded

            Keys.onReturnPressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }
            Keys.onEnterPressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }
            Keys.onSpacePressed: function(event) { root.mixerToggleRequested(); event.accepted = true; }

            Text {
                anchors.centerIn: parent
                text: root.mixerExpanded ? "󰅃" : "󰅀"
                color: root.mixerExpanded ? Theme.inkOnChalk : Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: 16
            }

            InlayBadge {
                visible: root._streamCount > 0
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -3
                anchors.rightMargin: -3
                text: String(root._streamCount)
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

    // Expandable PipeWire per-app mixer + output sink picker + input source picker & mic controls
    ChamferSurface {
        visible: root.mixerExpanded && root.audioService !== null
        width: parent.width
        implicitHeight: mixerCol.implicitHeight + 20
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
            id: mixerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 10

            // App Mixer Header + optional drill-down link
            Item {
                width: parent.width
                height: root.showAudioDetailsLink ? (Profile.isTablet ? 48 : 28) : 16

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "APP MIXER"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }

                ChamferSurface {
                    id: audioDetailsLinkBtn
                    objectName: "audioDetailsLinkBtn"
                    visible: root.showAudioDetailsLink
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: Profile.isTablet ? 48 : 30
                    width: detailsLbl.implicitWidth + 20
                    activeFocusOnTab: enabled && visible
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: detailsTap.pressed ? Theme.surfacePress : Theme.flintWell
                    borderColor: audioDetailsLinkBtn.activeFocus ? Theme.focusRing : Theme.controlBorder
                    borderWidth: audioDetailsLinkBtn.activeFocus ? 2 : Theme.borderWidth

                    Accessible.role: Accessible.Button
                    Accessible.name: "オーディオ設定を開く"

                    Keys.onReturnPressed: function(event) { root.audioSubViewRequested(); event.accepted = true; }
                    Keys.onEnterPressed: function(event) { root.audioSubViewRequested(); event.accepted = true; }
                    Keys.onSpacePressed: function(event) { root.audioSubViewRequested(); event.accepted = true; }

                    Text {
                        id: detailsLbl
                        anchors.centerIn: parent
                        text: "オーディオ設定 ›"
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Medium
                    }

                    TapHandler {
                        id: detailsTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.audioSubViewRequested()
                    }
                }
            }

            Text {
                visible: root._streamCount === 0
                text: "再生中のアプリはありません"
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
            }

            Repeater {
                model: root._appStreams

                delegate: Column {
                    id: streamRow
                    required property var modelData
                    readonly property real streamVol: MixerModel.clampStreamVolume(modelData.volume || 0)
                    readonly property bool streamMuted: !!modelData.muted

                    width: mixerCol.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 16

                        Text {
                            anchors.left: parent.left
                            anchors.right: streamPct.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(streamRow.modelData.title || "アプリ")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            id: streamPct
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: streamRow.streamMuted ? "ミュート" : MixerModel.formatPercent(streamRow.streamVol)
                            color: streamRow.streamMuted ? Theme.dangerOxide : Theme.flintTextMuted
                            font.family: streamRow.streamMuted ? Theme.fontSans : Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        ChannelSlider {
                            width: Math.max(60, parent.width - (Profile.isTablet ? 56 : 48))
                            height: Profile.isTablet ? 48 : 40
                            orientation: Qt.Horizontal
                            iconText: streamRow.streamMuted ? "󰝟" : "󰕾"
                            value: streamRow.streamVol
                            mutedStyle: streamRow.streamMuted
                            showTicks: false
                            onMoved: function(v) {
                                if (root.audioService) root.audioService.setStreamVolume(streamRow.modelData.node, v);
                            }
                        }

                        IconButton {
                            iconText: streamRow.streamMuted ? "󰝟" : "󰕾"
                            variant: streamRow.streamMuted ? "danger" : "tonal"
                            buttonSize: Profile.isTablet ? 48 : 40
                            radius: Theme.chamferSm
                            accessibleLabel: "アプリのミュート切替"
                            onClicked: {
                                if (root.audioService) root.audioService.toggleStreamMute(streamRow.modelData.node);
                            }
                        }
                    }
                }
            }

            // AUDIO OUTPUT sink picker
            Rectangle {
                visible: root._sinks.length > 0
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            Column {
                visible: root._sinks.length > 0
                width: parent.width
                spacing: 6

                Text {
                    text: "AUDIO OUTPUT · 出力デバイス"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }

                Repeater {
                    model: root._sinks

                    delegate: ChamferSurface {
                        id: sinkRow
                        objectName: "audioSinkRow_" + index
                        required property var modelData
                        required property int index
                        readonly property bool isDefault: root.audioService && root.audioService.defaultSink === sinkRow.modelData

                        width: mixerCol.width
                        height: Profile.isTablet ? 48 : 36
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isDefault
                            ? Theme.chalkSurface
                            : (sinkTap.pressed ? Theme.surfacePress : Theme.flintWell)
                        borderColor: sinkRow.activeFocus
                            ? Theme.focusRing
                            : (isDefault ? Theme.chalkSurface : Theme.controlBorder)
                        borderWidth: sinkRow.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: isDefault
                        sparkColor: Theme.sparkAmber

                        Accessible.role: Accessible.RadioButton
                        Accessible.name: String(sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name || "出力デバイス")
                        Accessible.checkable: true
                        Accessible.checked: sinkRow.isDefault

                        Keys.onReturnPressed: function(event) { if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData); event.accepted = true; }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: sinkRow.isDefault ? "󰕾" : "󰓃"
                                color: sinkRow.isDefault ? Theme.inkOnChalk : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(40, parent.width - 26)
                                text: String(sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name || "出力")
                                color: sinkRow.isDefault ? Theme.inkOnChalk : Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: sinkRow.isDefault ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        TapHandler {
                            id: sinkTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: if (root.audioService) root.audioService.setDefaultSink(sinkRow.modelData)
                        }
                    }
                }
            }

            // AUDIO INPUT mic mute/level + source picker
            Rectangle {
                visible: root._hasInputControls
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            Column {
                visible: root._hasInputControls
                width: parent.width
                spacing: 6

                Item {
                    width: parent.width
                    height: 16

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "AUDIO INPUT · 入力デバイス"
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root._sourceMuted ? "ミュート" : MixerModel.formatPercent(root._sourceVolumeVal)
                        color: root._sourceMuted ? Theme.dangerOxide : Theme.flintTextMuted
                        font.family: root._sourceMuted ? Theme.fontSans : Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    ChamferSurface {
                        id: micMuteBtn
                        objectName: "micMuteBtn"
                        width: root._muteBtnWidth
                        height: Profile.isTablet ? 48 : 40
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: micMuteTap.pressed
                            ? Theme.surfacePress
                            : (root._sourceMuted ? Theme.dangerBg : Theme.flintWell)
                        borderColor: micMuteBtn.activeFocus
                            ? Theme.focusRing
                            : (root._sourceMuted ? Theme.dangerOxide : Theme.controlBorder)
                        borderWidth: micMuteBtn.activeFocus ? 2 : Theme.borderWidth

                        Accessible.role: Accessible.Button
                        Accessible.name: root._sourceMuted ? "マイクミュート解除" : "マイクミュート"
                        Accessible.checkable: true
                        Accessible.checked: root._sourceMuted

                        Keys.onReturnPressed: function(event) { if (root.audioService) root.audioService.toggleMicMute(); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioService) root.audioService.toggleMicMute(); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioService) root.audioService.toggleMicMute(); event.accepted = true; }

                        Text {
                            anchors.centerIn: parent
                            text: root._sourceMuted ? "󰍭" : "󰍬"
                            color: root._sourceMuted ? Theme.dangerOxide : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: 16
                        }

                        TapHandler {
                            id: micMuteTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: if (root.audioService) root.audioService.toggleMicMute()
                        }
                    }

                    ChannelSlider {
                        id: micVolumeSlider
                        objectName: "micVolumeSlider"
                        width: Math.max(60, parent.width - root._muteBtnWidth - 8)
                        height: Profile.isTablet ? 48 : 40
                        orientation: Qt.Horizontal
                        label: root._sourceMuted ? "MIC MUTE" : "MIC"
                        value: root._sourceVolumeVal
                        mutedStyle: root._sourceMuted
                        showTicks: false
                        onMoved: function(v) {
                            if (root.audioService && typeof root.audioService.setSourceVolume === "function") {
                                root.audioService.setSourceVolume(v, false);
                            }
                        }
                    }
                }

                Repeater {
                    model: root._sources

                    delegate: ChamferSurface {
                        id: sourceRow
                        objectName: "audioSourceRow_" + index
                        required property var modelData
                        required property int index
                        readonly property bool isDefault: root.audioService && root.audioService.defaultSource === sourceRow.modelData

                        width: mixerCol.width
                        height: Profile.isTablet ? 48 : 36
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isDefault
                            ? Theme.chalkSurface
                            : (sourceTap.pressed ? Theme.surfacePress : Theme.flintWell)
                        borderColor: sourceRow.activeFocus
                            ? Theme.focusRing
                            : (isDefault ? Theme.chalkSurface : Theme.controlBorder)
                        borderWidth: sourceRow.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: isDefault
                        sparkColor: Theme.sparkAmber

                        Accessible.role: Accessible.RadioButton
                        Accessible.name: String(sourceRow.modelData.description || sourceRow.modelData.nickname || sourceRow.modelData.name || "入力デバイス")
                        Accessible.checkable: true
                        Accessible.checked: sourceRow.isDefault

                        Keys.onReturnPressed: function(event) {
                            if (root.audioService && typeof root.audioService.setDefaultSource === "function") {
                                root.audioService.setDefaultSource(sourceRow.modelData);
                            }
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: function(event) {
                            if (root.audioService && typeof root.audioService.setDefaultSource === "function") {
                                root.audioService.setDefaultSource(sourceRow.modelData);
                            }
                            event.accepted = true;
                        }
                        Keys.onSpacePressed: function(event) {
                            if (root.audioService && typeof root.audioService.setDefaultSource === "function") {
                                root.audioService.setDefaultSource(sourceRow.modelData);
                            }
                            event.accepted = true;
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root._sourceMuted && sourceRow.isDefault ? "󰍭" : "󰍬"
                                color: sourceRow.isDefault
                                    ? Theme.inkOnChalk
                                    : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(40, parent.width - 26)
                                text: String(sourceRow.modelData.description || sourceRow.modelData.nickname || sourceRow.modelData.name || "入力")
                                color: sourceRow.isDefault ? Theme.inkOnChalk : Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: sourceRow.isDefault ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        TapHandler {
                            id: sourceTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                if (root.audioService && typeof root.audioService.setDefaultSource === "function") {
                                    root.audioService.setDefaultSource(sourceRow.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
