pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil

// RecessedWell tray containing chamfered InlayBadge choices (zero pill radii).
// Adapts widths evenly or wraps into a multi-row grid at narrow widths (e.g. 340px
// Slide Over / 1/3 Split View) without horizontal overflow.
Column {
    id: root

    property string title: ""
    property var options: []
    property var currentValue: null
    property var isSelectedFn: null
    property int optionHeight: 34
    property int optionWidth: 0
    property int minOptionWidth: 64
    property int horizontalPadding: 20
    property bool monospace: false
    property int fontSize: Theme.px(11)
    property bool useAccentText: false
    property bool accentBorder: false

    signal selected(var value)

    readonly property var _optionList: ListUtil.isListLike(root.options) ? ListUtil.toArray(root.options) : []
    readonly property int _trayPad: 6
    readonly property int _itemSpacing: 4
    readonly property int _badgeHorizontalPadding: Math.max(8, Math.round(root.horizontalPadding * 0.5))
    readonly property int _resolvedRowHeight: Math.max(Profile.isTablet ? 48 : 32, root.optionHeight)

    FontMetrics {
        id: labelMetrics
        font.family: root.monospace ? Theme.fontMono : Theme.fontSans
        font.pixelSize: Math.max(1, Math.round(root.fontSize))
        font.weight: Font.DemiBold
        font.letterSpacing: root.monospace ? 0.8 : 0.2
    }

    function _optionLabel(entry) {
        return (typeof entry === "object" && entry !== null && Object.prototype.hasOwnProperty.call(entry, "label"))
            ? String(entry.label)
            : String(entry);
    }

    readonly property var _measuredWidths: {
        const list = root._optionList;
        const out = [];
        const pad = root._badgeHorizontalPadding * 2;
        for (let i = 0; i < list.length; i++) {
            const rawLabel = root._optionLabel(list[i]);
            const displayLabel = root.monospace ? rawLabel.toUpperCase() : rawLabel;
            const measured = Math.ceil(labelMetrics.advanceWidth(displayLabel)) + 8 + pad;
            out.push(Math.max(measured, 40));
        }
        return out;
    }

    readonly property var _naturalWidths: {
        const measured = root._measuredWidths;
        const out = [];
        for (let i = 0; i < measured.length; i++) {
            out.push(root.optionWidth > 0 ? Math.max(root.optionWidth, measured[i]) : measured[i]);
        }
        return out;
    }

    readonly property int _naturalTotalWidth: {
        const widths = root._naturalWidths;
        if (widths.length === 0) return 0;
        let total = (widths.length - 1) * root._itemSpacing;
        for (let i = 0; i < widths.length; i++) {
            total += widths[i];
        }
        return total;
    }

    readonly property int _maxMeasuredOptionWidth: {
        const widths = root._measuredWidths;
        let maxW = 0;
        for (let i = 0; i < widths.length; i++) {
            if (widths[i] > maxW) maxW = widths[i];
        }
        return maxW;
    }

    readonly property int _innerAvailableWidth: root.width > 0 ? Math.max(0, Math.floor(root.width) - root._trayPad) : 0
    readonly property bool _isConstrained: root._optionList.length > 0
        && root._innerAvailableWidth > 0
        && root._naturalTotalWidth > root._innerAvailableWidth

    readonly property int _effectiveColumns: {
        const count = root._optionList.length;
        if (count <= 0) return 1;
        if (!root._isConstrained) return count;

        const minSlot = Math.max(root.minOptionWidth, root._maxMeasuredOptionWidth);
        const clampedMinSlot = Math.min(root._innerAvailableWidth, Math.max(1, minSlot));
        const maxFitCols = Math.max(
            1,
            Math.floor((root._innerAvailableWidth + root._itemSpacing) / (clampedMinSlot + root._itemSpacing))
        );
        return Math.min(count, maxFitCols);
    }

    readonly property int _effectiveRows: {
        const count = root._optionList.length;
        if (count <= 0) return 1;
        return Math.ceil(count / root._effectiveColumns);
    }

    readonly property int _computedSlotWidth: {
        const cols = root._effectiveColumns;
        if (!root._isConstrained || cols <= 0) return 0;
        return Math.max(
            1,
            Math.floor((root._innerAvailableWidth - (cols - 1) * root._itemSpacing) / cols)
        );
    }

    spacing: 6
    Accessible.role: Accessible.Grouping
    Accessible.name: root.title

    function _focusOption(idx) {
        const count = root._optionList.length;
        if (count <= 0) return;
        const wrapped = ((idx % count) + count) % count;
        const item = optionRepeater.itemAt(wrapped);
        if (item && item.children && item.children.length > 0) {
            item.children[0].forceActiveFocus();
        }
    }

    Text {
        visible: root.title.length > 0
        width: root.width > 0 ? root.width : implicitWidth
        elide: root.width > 0 ? Text.ElideRight : Text.ElideNone
        text: String(root.title || "").toUpperCase()
        color: Theme.flintTextMuted
        font.family: Theme.fontMono
        font.pixelSize: Theme.px(10)
        font.weight: Font.DemiBold
        font.letterSpacing: 0.8
    }

    readonly property int _trayHeight: root._effectiveRows * root._resolvedRowHeight
        + (root._effectiveRows - 1) * root._itemSpacing
        + root._trayPad
    readonly property int _rawTrayWidth: root._isConstrained
        ? (root._effectiveColumns * root._computedSlotWidth + (root._effectiveColumns - 1) * root._itemSpacing + root._trayPad)
        : (root._naturalTotalWidth + root._trayPad)

    RecessedWell {
        id: tray
        objectName: "segmentedChoiceTray"
        clip: true
        implicitWidth: root._naturalTotalWidth + root._trayPad
        implicitHeight: root._trayHeight
        width: root.width > 0 ? Math.min(root.width, root._rawTrayWidth) : root._rawTrayWidth
        height: root._trayHeight
        fillColor: Theme.flintWell
        topBorderColor: Theme.wellBorder
        bottomBorderColor: Theme.wellCatchlight

        Grid {
            id: optionGrid
            objectName: "segmentedChoiceGrid"
            anchors.centerIn: parent
            columns: root._effectiveColumns
            rowSpacing: root._itemSpacing
            columnSpacing: root._itemSpacing

            Repeater {
                id: optionRepeater
                model: root._optionList

                delegate: Item {
                    id: optWrap
                    required property var modelData
                    required property int index
                    readonly property var optValue: (typeof modelData === "object" && modelData !== null && Object.prototype.hasOwnProperty.call(modelData, "value"))
                        ? modelData.value
                        : modelData
                    readonly property string optLabel: root._optionLabel(modelData)
                    readonly property bool isOn: (typeof root.isSelectedFn === "function")
                        ? !!root.isSelectedFn(optValue, root.currentValue)
                        : (root.currentValue === optValue)
                    readonly property int naturalWidth: (index >= 0 && index < root._naturalWidths.length)
                        ? root._naturalWidths[index]
                        : 40

                    height: root._resolvedRowHeight
                    width: root._isConstrained ? root._computedSlotWidth : optWrap.naturalWidth

                    InlayBadge {
                        id: badge
                        anchors.fill: parent
                        maxWidth: optWrap.width
                        text: optWrap.optLabel
                        active: optWrap.isOn
                        showCornerNotch: optWrap.isOn
                        chamferSize: Theme.chamferSm
                        uppercase: root.monospace
                        fontPixelSize: root.fontSize
                        horizontalPadding: root._badgeHorizontalPadding
                        verticalPadding: 4
                        inactiveFillColor: Theme.flintPlate
                        activeFillColor: Theme.chalkSurface
                        inactiveTextColor: root.useAccentText ? Theme.chalkText : Theme.flintTextMuted
                        activeTextColor: Theme.inkOnChalk
                        borderColor: (root.accentBorder && optWrap.isOn) ? Theme.sparkAmber : (optWrap.isOn ? Theme.chalkSurface : Theme.controlBorder)
                        clickable: true
                        Keys.onLeftPressed: function(event) {
                            root._focusOption(optWrap.index - 1);
                            event.accepted = true;
                        }
                        Keys.onRightPressed: function(event) {
                            root._focusOption(optWrap.index + 1);
                            event.accepted = true;
                        }
                        onClicked: root.selected(optWrap.optValue)
                    }
                }
            }
        }
    }
}
