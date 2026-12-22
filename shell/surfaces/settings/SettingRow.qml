pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/SettingsModel.js" as SettingsModel
import "../../components"

// Uniform Settings row showing NIX vs sparkAmber OVERRIDE state, Nix base readout,
// and 1-tap "↺ Nixに戻す" button when a setting key is overridden in state.json.
Rectangle {
    id: root

    property string configKey: ""
    property var configKeys: []
    property string label: ""
    property string description: ""
    property bool nixReadOnly: false
    property bool highlighted: false
    property bool stacked: false
    property string nixBaseText: ""
    property var valueFormatter: null

    signal resetRequested()

    default property alias control: controlSlot.data

    property int _cfgRev: 0

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    readonly property var _effectiveKeys: {
        const list = ListUtil.toArray(root.configKeys);
        if (list.length > 0) return list;
        return root.configKey.length > 0 ? [root.configKey] : [];
    }
    readonly property bool hasConfigKeys: root._effectiveKeys.length > 0
    readonly property bool isOverridden: {
        void root._cfgRev;
        const keys = root._effectiveKeys;
        for (let i = 0; i < keys.length; i++) {
            if (Config.hasStateOverride(String(keys[i]))) return true;
        }
        return false;
    }
    readonly property string _formattedNixBase: {
        void root._cfgRev;
        if (root.nixBaseText.length > 0) return root.nixBaseText;
        if (!root.hasConfigKeys) return "";
        const firstKey = String(root._effectiveKeys[0]);
        const val = Config.nixBaseValue(firstKey);
        if (typeof root.valueFormatter === "function") {
            return String(root.valueFormatter(val));
        }
        return SettingsModel.formatValue(val, Config.locale);
    }

    readonly property int _minHeight: Profile.isTablet ? 48 : 40
    readonly property int _padV: 8
    readonly property int _padH: 10
    readonly property int _colGap: 12
    readonly property real _innerWidth: Math.max(0, root.width - root._padH * 2)

    // Measure natural control width only when not explicitly stacked so
    // full-width children (`width: parent.width`) never feed back into width.
    readonly property real _naturalCtrlWidth: {
        if (root.stacked) return 0;
        let maxW = 0;
        const kids = controlSlot.children;
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i];
            if (!k || !k.visible) continue;
            const w = Math.max(0, Number(k.implicitWidth) || 0);
            if (w > maxW) maxW = w;
        }
        return maxW;
    }
    readonly property real _ctrlHeight: {
        let maxH = 0;
        const kids = controlSlot.children;
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i];
            if (!k || !k.visible) continue;
            const h = Math.max(0, Number(k.implicitHeight) || 0, Number(k.height) || 0);
            if (h > maxH) maxH = h;
        }
        return maxH;
    }
    readonly property bool _useStacked: root.stacked
        || (root.width > 0 && root.width < 460)
        || (!root.stacked && root.width > 0 && root._naturalCtrlWidth > Math.floor(root.width * 0.42))
    readonly property real _ctrlWidth: root._useStacked
        ? root._innerWidth
        : Math.min(root._naturalCtrlWidth, Math.floor(root._innerWidth * 0.45))
    readonly property real _labelWidth: root._useStacked
        ? root._innerWidth
        : Math.max(0, root._innerWidth - (root._ctrlWidth > 0 ? (root._ctrlWidth + root._colGap) : 0))

    width: parent ? parent.width : 600
    implicitHeight: Math.max(
        root._minHeight,
        root._useStacked
            ? (labelCol.implicitHeight + (root._ctrlHeight > 0 ? (root._ctrlHeight + 8) : 0) + root._padV * 2)
            : (Math.max(labelCol.implicitHeight, root._ctrlHeight) + root._padV * 2)
    )
    height: implicitHeight
    clip: true
    radius: 0
    color: root.highlighted ? Qt.rgba(Theme.sparkAmber.r, Theme.sparkAmber.g, Theme.sparkAmber.b, 0.08) : Theme.flintWell
    border.width: 1
    border.color: root.highlighted
        ? Theme.sparkAmber
        : (root.isOverridden ? Theme.controlBorder : Theme.hairlineInner)

    function _resetOverrides() {
        const keys = root._effectiveKeys;
        for (let i = 0; i < keys.length; i++) {
            Config.clearStateValue(String(keys[i]));
        }
        root.resetRequested();
    }

    function _scrollIntoDetailFlick() {
        if (!root.highlighted || !root.visible) return;
        let p = root.parent;
        while (p && p.objectName !== "settingsDetailFlick") p = p.parent;
        if (!p || !p.contentItem) return;
        const pos = root.mapToItem(p.contentItem, 0, 0);
        const maxY = Math.max(0, p.contentHeight - p.height);
        p.contentY = Math.max(0, Math.min(maxY, pos.y - 24));
    }

    onHighlightedChanged: {
        if (highlighted) Qt.callLater(_scrollIntoDetailFlick);
    }
    Component.onCompleted: {
        if (highlighted) Qt.callLater(_scrollIntoDetailFlick);
    }

    Column {
        id: labelCol
        objectName: "settingRowLabelCol"
        x: root._padH
        y: root._useStacked
            ? root._padV
            : Math.max(root._padV, Math.round((root.height - labelCol.implicitHeight) / 2))
        width: root._labelWidth
        spacing: 4

        Flow {
            width: parent.width
            spacing: 6

            Text {
                width: Math.min(implicitWidth, parent.width)
                text: root.label
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(13)
                font.weight: Font.DemiBold
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            InlayBadge {
                visible: root.nixReadOnly
                maxWidth: Math.max(60, parent.width)
                text: "MANAGED BY NIX"
                active: false
                showCornerNotch: false
                chamferSize: Theme.chamferSm
                fontPixelSize: Theme.px(9)
                horizontalPadding: 6
                verticalPadding: 1
                inactiveFillColor: Theme.flintBase
                inactiveTextColor: Theme.flintTextMuted
                borderColor: Theme.hairlineOuter
            }

            InlayBadge {
                objectName: "settingRowNixBadge"
                visible: !root.nixReadOnly && root.hasConfigKeys && !root.isOverridden
                text: "NIX"
                active: false
                showCornerNotch: false
                chamferSize: Theme.chamferSm
                fontPixelSize: Theme.px(9)
                horizontalPadding: 5
                verticalPadding: 1
                inactiveFillColor: Theme.flintBase
                inactiveTextColor: Theme.flintTextMuted
                borderColor: Theme.hairlineInner
            }

            Row {
                objectName: "settingRowOverrideBadge"
                visible: !root.nixReadOnly && root.hasConfigKeys && root.isOverridden
                spacing: 4

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 0
                    color: Theme.sparkAmber
                }

                InlayBadge {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "OVERRIDE"
                    active: true
                    showCornerNotch: true
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(9)
                    horizontalPadding: 6
                    verticalPadding: 1
                    activeFillColor: Theme.flintBase
                    activeTextColor: Theme.sparkAmber
                    borderColor: Theme.sparkAmber
                }
            }
        }

        Text {
            visible: root.description.length > 0
            width: parent.width
            text: root.description
            color: Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(11)
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }

        Flow {
            visible: !root.nixReadOnly && root.hasConfigKeys && root.isOverridden
            width: parent.width
            spacing: 8

            Text {
                width: Math.min(implicitWidth, parent.width)
                elide: Text.ElideRight
                text: "Nix既定: " + root._formattedNixBase
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.features: ({ "tnum": 1 })
                height: resetTouchWrap.height
                verticalAlignment: Text.AlignVCenter
            }

            Item {
                id: resetTouchWrap
                objectName: "settingRowResetBtn"
                implicitWidth: resetBadge.implicitWidth
                implicitHeight: Math.max(Profile.isTablet ? 48 : 24, resetBadge.implicitHeight)
                width: implicitWidth
                height: implicitHeight
                activeFocusOnTab: !root.nixReadOnly && root.hasConfigKeys && root.isOverridden
                Accessible.role: Accessible.Button
                Accessible.name: root.label + " をNix既定値に戻す"

                Keys.onReturnPressed: function(event) {
                    root._resetOverrides();
                    event.accepted = true;
                }
                Keys.onEnterPressed: function(event) {
                    root._resetOverrides();
                    event.accepted = true;
                }
                Keys.onSpacePressed: function(event) {
                    root._resetOverrides();
                    event.accepted = true;
                }

                InlayBadge {
                    id: resetBadge
                    anchors.centerIn: parent
                    maxWidth: Math.max(80, labelCol.width)
                    text: "↺ Nixに戻す"
                    uppercase: false
                    clickable: false
                    active: false
                    showCornerNotch: false
                    chamferSize: Theme.chamferSm
                    fontPixelSize: Theme.px(10)
                    horizontalPadding: 8
                    verticalPadding: Profile.isTablet ? 8 : 2
                    inactiveFillColor: resetTap.pressed
                        ? Theme.surfacePress
                        : ((!Profile.isTablet && resetHover.hovered) ? Theme.surfaceHigh : Theme.flintBase)
                    inactiveTextColor: Theme.sparkAmber
                    borderColor: resetTouchWrap.activeFocus ? Theme.sparkAmber : Theme.sparkDim
                }

                Rectangle {
                    anchors.fill: parent
                    visible: resetTouchWrap.activeFocus
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.sparkAmber
                    z: 2
                }

                HoverHandler {
                    id: resetHover
                    enabled: !Profile.isTablet
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: resetTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root._resetOverrides()
                }
            }
        }
    }

    Item {
        id: controlSlot
        objectName: "settingRowControlSlot"
        x: root._useStacked
            ? root._padH
            : Math.max(root._padH, Math.round(root.width - root._padH - root._ctrlWidth))
        y: root._useStacked
            ? (root._padV + labelCol.implicitHeight + 8)
            : Math.max(root._padV, Math.round((root.height - root._ctrlHeight) / 2))
        width: root._ctrlWidth
        height: root._ctrlHeight
    }
}
