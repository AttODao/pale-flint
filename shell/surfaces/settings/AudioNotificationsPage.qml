pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/AudioMixerModel.js" as AudioMixerModel
import "../../components"

// Category 2: Audio & Notifications (入出力・Overdrive・アプリ別ミキサー・通知・ロック画面).
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""

    readonly property var audioSvc: (ctx && ctx.audioService) ? ctx.audioService : null
    readonly property var notifSvc: (ctx && ctx.notificationService) ? ctx.notificationService : null

    readonly property bool overdriveEnabled: !!(Config.audio && Config.audio.overdrive)
    readonly property real maxVolume: root.audioSvc ? Number(root.audioSvc.maxVolume || 1.0) : (root.overdriveEnabled ? 1.5 : 1.0)
    readonly property real masterVol: root.audioSvc ? Number(root.audioSvc.volume || 0) : 0
    readonly property bool masterMuted: !!(root.audioSvc && root.audioSvc.muted)
    readonly property real micVol: root.audioSvc ? Number(root.audioSvc.sourceVolume || 0) : 0
    readonly property bool micMuted: !!(root.audioSvc && root.audioSvc.sourceMuted)
    readonly property var sinks: (root.audioSvc && ListUtil.isListLike(root.audioSvc.sinks)) ? ListUtil.toArray(root.audioSvc.sinks) : []
    readonly property var sources: (root.audioSvc && ListUtil.isListLike(root.audioSvc.sources)) ? ListUtil.toArray(root.audioSvc.sources) : []
    readonly property var appStreams: (root.audioSvc && ListUtil.isListLike(root.audioSvc.appStreams)) ? ListUtil.toArray(root.audioSvc.appStreams) : []

    readonly property bool dndEnabled: root.notifSvc ? !!root.notifSvc.dnd : !!(Config.notifications && Config.notifications.dnd)
    readonly property bool chimeEnabled: (Config.notifications && typeof Config.notifications.chimeEnabled === "boolean")
        ? Config.notifications.chimeEnabled
        : Profile.isTablet
    readonly property bool wakeOnLock: (Config.notifications && typeof Config.notifications.wakeScreenOnLock === "boolean")
        ? Config.notifications.wakeScreenOnLock
        : Profile.isTablet
    readonly property int peekDurationSec: (Config.notifications && typeof Config.notifications.peekDurationSec === "number")
        ? Math.round(Config.notifications.peekDurationSec)
        : 6
    readonly property bool hideLockContent: !Config.lockScreen || Config.lockScreen.hideNotificationContent !== false
    readonly property bool showLockMedia: !Config.lockScreen || Config.lockScreen.showMedia !== false

    function _nodeLabel(node, fallback) {
        if (!node) return fallback;
        return String(node.nickname || node.description || node.name || fallback);
    }

    function _nullableBoolBaseText(val) {
        if (typeof val === "boolean") return val ? "ON" : "OFF";
        return "端末既定 (" + (Profile.isTablet ? "ON" : "OFF") + ")";
    }

    spacing: 16

    // Output
    SettingSection {
        width: parent.width
        title: "AUDIO OUTPUT"

        SettingRow {
            label: "マスター音量・ミュート"
            description: root.masterMuted
                ? "ミュート中"
                : ("現在: " + AudioMixerModel.formatPercentWithCap(root.masterVol, root.maxVolume))
            stacked: true
            highlighted: root.highlightItemId === "audio.volume"

            Row {
                width: parent.width
                spacing: 8

                ChamferSurface {
                    id: masterMuteBtn
                    width: Profile.isTablet ? 52 : 42
                    height: Profile.isTablet ? 48 : 38
                    activeFocusOnTab: enabled && visible
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: root.masterMuted ? Theme.dangerBg : Theme.flintPlate
                    borderColor: masterMuteBtn.activeFocus
                        ? Theme.focusRing
                        : (root.masterMuted ? Theme.dangerOxide : Theme.controlBorder)
                    borderWidth: masterMuteBtn.activeFocus ? 2 : Theme.borderWidth
                    Accessible.role: Accessible.Button
                    Accessible.name: root.masterMuted ? "マスターミュート解除" : "マスターミュート"
                    Accessible.checkable: true
                    Accessible.checked: root.masterMuted

                    Keys.onReturnPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMute(); event.accepted = true; }
                    Keys.onEnterPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMute(); event.accepted = true; }
                    Keys.onSpacePressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMute(); event.accepted = true; }

                    Text {
                        anchors.centerIn: parent
                        text: root.masterMuted ? "󰝟" : "󰕾"
                        color: root.masterMuted ? Theme.dangerOxide : Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: 16
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: if (root.audioSvc) root.audioSvc.toggleMute()
                    }
                }

                ChannelSlider {
                    width: Math.max(80, parent.width - (Profile.isTablet ? 60 : 50))
                    height: Profile.isTablet ? 48 : 38
                    from: 0.0
                    to: root.maxVolume
                    markerRatio: root.maxVolume > 1.01 ? (1.0 / root.maxVolume) : -1.0
                    mutedStyle: root.masterMuted
                    label: AudioMixerModel.formatPercentWithCap(root.masterVol, root.maxVolume)
                    value: root.masterVol
                    onMoved: function(v) {
                        if (root.audioSvc) root.audioSvc.setVolume(v);
                    }
                }
            }
        }

        SettingRow {
            configKey: "audio.overdrive"
            label: "音量 Overdrive"
            description: "スピーカー出力の上限を 100% / 150% で切り替えます"
            stacked: true
            highlighted: root.highlightItemId === "audio.overdrive"
            valueFormatter: function(val) {
                return val === true ? "150%" : "100%";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: root.overdriveEnabled
                options: [
                    { value: false, label: "100%" },
                    { value: true, label: "150%" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("audio.overdrive", !!v);
                }
            }
        }

        SettingRow {
            label: "出力デバイス"
            description: root.sinks.length > 0
                ? ("既定の出力を選択 (" + root.sinks.length + " 件)")
                : "利用可能な出力デバイスがありません"
            stacked: true
            highlighted: root.highlightItemId === "audio.outputSink"

            Column {
                id: sinkListCol
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.sinks

                    delegate: ChamferSurface {
                        id: sinkRow
                        required property var modelData
                        readonly property bool isDefault: !!(root.audioSvc && root.audioSvc.defaultSink === modelData)

                        width: sinkListCol.width
                        implicitHeight: Profile.isTablet ? 48 : 36
                        height: implicitHeight
                        clip: true
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isDefault
                            ? Theme.chalkSurface
                            : (sinkTap.pressed ? Theme.surfacePress : Theme.flintPlate)
                        borderColor: sinkRow.activeFocus
                            ? Theme.focusRing
                            : (isDefault ? Theme.chalkSurface : Theme.controlBorder)
                        borderWidth: sinkRow.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: isDefault
                        sparkColor: Theme.sparkAmber
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: root._nodeLabel(sinkRow.modelData, "出力デバイス")
                        Accessible.checkable: true
                        Accessible.checked: sinkRow.isDefault

                        Keys.onReturnPressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSink(sinkRow.modelData); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSink(sinkRow.modelData); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSink(sinkRow.modelData); event.accepted = true; }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: sinkRow.isDefault ? "󰓃" : "󰕾"
                                color: sinkRow.isDefault ? Theme.inkOnChalk : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - 28)
                                text: root._nodeLabel(sinkRow.modelData, "Output")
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
                            onTapped: if (root.audioSvc) root.audioSvc.setDefaultSink(sinkRow.modelData)
                        }
                    }
                }
            }
        }
    }

    // Input
    SettingSection {
        width: parent.width
        title: "AUDIO INPUT"

        SettingRow {
            label: "マイク音量・ミュート"
            description: root.micMuted
                ? "マイクミュート中"
                : ("入力レベル: " + AudioMixerModel.formatPercent(root.micVol))
            stacked: true
            highlighted: root.highlightItemId === "audio.micVolume"

            Row {
                width: parent.width
                spacing: 8

                ChamferSurface {
                    id: micMuteSettingsBtn
                    width: Profile.isTablet ? 52 : 42
                    height: Profile.isTablet ? 48 : 38
                    activeFocusOnTab: enabled && visible
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: root.micMuted ? Theme.dangerBg : Theme.flintPlate
                    borderColor: micMuteSettingsBtn.activeFocus
                        ? Theme.focusRing
                        : (root.micMuted ? Theme.dangerOxide : Theme.controlBorder)
                    borderWidth: micMuteSettingsBtn.activeFocus ? 2 : Theme.borderWidth
                    Accessible.role: Accessible.Button
                    Accessible.name: root.micMuted ? "マイクミュート解除" : "マイクミュート"
                    Accessible.checkable: true
                    Accessible.checked: root.micMuted

                    Keys.onReturnPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMicMute(); event.accepted = true; }
                    Keys.onEnterPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMicMute(); event.accepted = true; }
                    Keys.onSpacePressed: function(event) { if (root.audioSvc) root.audioSvc.toggleMicMute(); event.accepted = true; }

                    Text {
                        anchors.centerIn: parent
                        text: root.micMuted ? "󰍭" : "󰍬"
                        color: root.micMuted ? Theme.dangerOxide : Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: 16
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: if (root.audioSvc) root.audioSvc.toggleMicMute()
                    }
                }

                ChannelSlider {
                    width: Math.max(80, parent.width - (Profile.isTablet ? 60 : 50))
                    height: Profile.isTablet ? 48 : 38
                    from: 0.0
                    to: 1.0
                    mutedStyle: root.micMuted
                    label: AudioMixerModel.formatPercent(root.micVol)
                    value: root.micVol
                    onMoved: function(v) {
                        if (root.audioSvc) root.audioSvc.setSourceVolume(v, false);
                    }
                }
            }
        }

        SettingRow {
            label: "入力デバイス (マイク)"
            description: root.sources.length > 0
                ? ("既定の入力を選択 (" + root.sources.length + " 件)")
                : "利用可能な入力デバイスがありません"
            stacked: true
            highlighted: root.highlightItemId === "audio.inputSource"

            Column {
                id: srcListCol
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.sources

                    delegate: ChamferSurface {
                        id: srcRow
                        required property var modelData
                        readonly property bool isDefault: !!(root.audioSvc && root.audioSvc.defaultSource === modelData)

                        width: srcListCol.width
                        implicitHeight: Profile.isTablet ? 48 : 36
                        height: implicitHeight
                        clip: true
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: isDefault
                            ? Theme.chalkSurface
                            : (srcTap.pressed ? Theme.surfacePress : Theme.flintPlate)
                        borderColor: srcRow.activeFocus
                            ? Theme.focusRing
                            : (isDefault ? Theme.chalkSurface : Theme.controlBorder)
                        borderWidth: srcRow.activeFocus ? 2 : Theme.borderWidth
                        cornerNotch: isDefault
                        sparkColor: Theme.sparkAmber
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: root._nodeLabel(srcRow.modelData, "入力デバイス")
                        Accessible.checkable: true
                        Accessible.checked: srcRow.isDefault

                        Keys.onReturnPressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSource(srcRow.modelData); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSource(srcRow.modelData); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioSvc) root.audioSvc.setDefaultSource(srcRow.modelData); event.accepted = true; }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰍬"
                                color: srcRow.isDefault ? Theme.inkOnChalk : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - 28)
                                text: root._nodeLabel(srcRow.modelData, "Microphone")
                                color: srcRow.isDefault ? Theme.inkOnChalk : Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: srcRow.isDefault ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        TapHandler {
                            id: srcTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: if (root.audioSvc) root.audioSvc.setDefaultSource(srcRow.modelData)
                        }
                    }
                }
            }
        }
    }

    // Per-app PipeWire Mixer
    SettingSection {
        width: parent.width
        title: "APP MIXER // PIPEWIRE"

        Text {
            visible: root.appStreams.length === 0
            width: parent.width
            text: "再生中のアプリストリームはありません"
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(12)
            wrapMode: Text.Wrap
        }

        Repeater {
            model: root.appStreams

            delegate: SettingRow {
                id: streamRow
                required property var modelData
                label: String(modelData.title || "Application")
                description: modelData.muted ? "ミュート中" : String(modelData.percentText || "100%")
                stacked: true
                highlighted: root.highlightItemId === "audio.appMixer"

                Row {
                    width: parent.width
                    spacing: 8

                    ChamferSurface {
                        id: streamMuteBtn
                        width: Profile.isTablet ? 48 : 36
                        height: Profile.isTablet ? 48 : 34
                        activeFocusOnTab: enabled && visible
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: streamRow.modelData.muted ? Theme.dangerBg : Theme.flintPlate
                        borderColor: streamMuteBtn.activeFocus
                            ? Theme.focusRing
                            : (streamRow.modelData.muted ? Theme.dangerOxide : Theme.controlBorder)
                        borderWidth: streamMuteBtn.activeFocus ? 2 : Theme.borderWidth
                        Accessible.role: Accessible.Button
                        Accessible.name: String(streamRow.modelData.title || "アプリ") + (streamRow.modelData.muted ? " のミュート解除" : " をミュート")
                        Accessible.checkable: true
                        Accessible.checked: !!streamRow.modelData.muted

                        Keys.onReturnPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleStreamMute(streamRow.modelData.node); event.accepted = true; }
                        Keys.onEnterPressed: function(event) { if (root.audioSvc) root.audioSvc.toggleStreamMute(streamRow.modelData.node); event.accepted = true; }
                        Keys.onSpacePressed: function(event) { if (root.audioSvc) root.audioSvc.toggleStreamMute(streamRow.modelData.node); event.accepted = true; }

                        Text {
                            anchors.centerIn: parent
                            text: streamRow.modelData.muted ? "󰝟" : "󰕾"
                            color: streamRow.modelData.muted ? Theme.dangerOxide : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: if (root.audioSvc) root.audioSvc.toggleStreamMute(streamRow.modelData.node)
                        }
                    }

                    ChannelSlider {
                        width: Math.max(40, parent.width - (Profile.isTablet ? 56 : 44))
                        height: Profile.isTablet ? 48 : 34
                        from: 0.0
                        to: 1.0
                        mutedStyle: !!streamRow.modelData.muted
                        value: Number(streamRow.modelData.volume || 0)
                        label: String(streamRow.modelData.percentText || "")
                        onMoved: function(v) {
                            if (root.audioSvc) root.audioSvc.setStreamVolume(streamRow.modelData.node, v);
                        }
                    }
                }
            }
        }
    }

    // Notifications & Lock Screen
    SettingSection {
        width: parent.width
        title: "NOTIFICATIONS // LOCK SCREEN"

        SettingRow {
            configKey: "notifications.dnd"
            label: "おやすみモード (DND)"
            description: "通知ポップアップ・通知音・画面点灯を一時停止します"
            highlighted: root.highlightItemId === "notifications.dnd"

            SettingToggle {
                checked: root.dndEnabled
                onToggled: function(nextOn) {
                    if (root.notifSvc && typeof root.notifSvc.setDnd === "function") {
                        root.notifSvc.setDnd(nextOn);
                    } else {
                        Config.setStateValue("notifications.dnd", !!nextOn);
                    }
                }
            }
        }

        SettingRow {
            configKey: "notifications.chimeEnabled"
            label: "通知チャイム"
            description: "新着通知の受信時に短いチャイム音を鳴らします"
            highlighted: root.highlightItemId === "notifications.chimeEnabled"
            valueFormatter: function(val) { return root._nullableBoolBaseText(val); }

            SettingToggle {
                checked: root.chimeEnabled
                onToggled: function(nextOn) {
                    Config.setStateValue("notifications.chimeEnabled", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "notifications.wakeScreenOnLock"
            label: "ロック中の通知で画面点灯"
            description: "DPMS オフ時に通知を受信した際、短時間だけ画面を点灯します"
            highlighted: root.highlightItemId === "notifications.wakeScreenOnLock"
            valueFormatter: function(val) { return root._nullableBoolBaseText(val); }

            SettingToggle {
                checked: root.wakeOnLock
                onToggled: function(nextOn) {
                    Config.setStateValue("notifications.wakeScreenOnLock", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "notifications.peekDurationSec"
            label: "通知点灯時間 (Peek)"
            description: "画面点灯を継続する秒数 (現在: " + root.peekDurationSec + "s)"
            stacked: true
            highlighted: root.highlightItemId === "notifications.peekDurationSec"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n) + "s") : "6s";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: root.peekDurationSec
                options: [
                    { value: 5, label: "5s" },
                    { value: 10, label: "10s" },
                    { value: 15, label: "15s" },
                    { value: 30, label: "30s" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("notifications.peekDurationSec", Number(v));
                }
            }
        }

        SettingRow {
            configKey: "lockScreen.hideNotificationContent"
            label: "ロック画面で通知内容を隠す"
            description: "ロック解除前は通知の本文と詳細をマスクします"
            highlighted: root.highlightItemId === "lockScreen.hideNotificationContent"

            SettingToggle {
                checked: root.hideLockContent
                onToggled: function(nextOn) {
                    Config.setStateValue("lockScreen.hideNotificationContent", !!nextOn);
                }
            }
        }

        SettingRow {
            configKey: "lockScreen.showMedia"
            label: "ロック画面でメディア表示"
            description: "再生中の MPRIS コントロールを表示します"
            highlighted: root.highlightItemId === "lockScreen.showMedia"

            SettingToggle {
                checked: root.showLockMedia
                onToggled: function(nextOn) {
                    Config.setStateValue("lockScreen.showMedia", !!nextOn);
                }
            }
        }
    }
}
