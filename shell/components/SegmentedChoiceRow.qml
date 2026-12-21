pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil

// RecessedWell tray containing chamfered InlayBadge choices (zero pill radii).
Column {
    id: root

    property string title: ""
    property var options: []
    property var currentValue: null
    property var isSelectedFn: null
    property int optionHeight: 34
    property int optionWidth: 0
    property int horizontalPadding: 20
    property bool monospace: false
    property int fontSize: Theme.px(11)
    property bool useAccentText: false
    property bool accentBorder: false

    signal selected(var value)

    readonly property var _optionList: ListUtil.isListLike(root.options) ? ListUtil.toArray(root.options) : []

    spacing: 6

    Text {
        visible: root.title.length > 0
        text: String(root.title || "").toUpperCase()
        color: Theme.flintTextMuted
        font.family: Theme.fontMono
        font.pixelSize: 10
        font.weight: Font.DemiBold
        font.letterSpacing: 0.8
    }

    RecessedWell {
        id: tray
        width: optionRow.implicitWidth + 6
        height: root.optionHeight + 6
        fillColor: Theme.flintWell
        topBorderColor: Theme.wellBorder
        bottomBorderColor: Theme.wellCatchlight

        Row {
            id: optionRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: root._optionList

                delegate: Item {
                    id: optWrap
                    required property var modelData
                    readonly property var optValue: (typeof modelData === "object" && modelData !== null && Object.prototype.hasOwnProperty.call(modelData, "value"))
                        ? modelData.value
                        : modelData
                    readonly property string optLabel: (typeof modelData === "object" && modelData !== null && Object.prototype.hasOwnProperty.call(modelData, "label"))
                        ? String(modelData.label)
                        : String(modelData)
                    readonly property bool isOn: (typeof root.isSelectedFn === "function")
                        ? !!root.isSelectedFn(optValue, root.currentValue)
                        : (root.currentValue === optValue)

                    height: root.optionHeight
                    width: root.optionWidth > 0 ? root.optionWidth : Math.max(badge.implicitWidth, 40)

                    InlayBadge {
                        id: badge
                        anchors.fill: parent
                        text: optWrap.optLabel
                        active: optWrap.isOn
                        showCornerNotch: optWrap.isOn
                        chamferSize: Theme.chamferSm
                        uppercase: root.monospace
                        fontPixelSize: root.fontSize
                        horizontalPadding: Math.max(8, Math.round(root.horizontalPadding * 0.5))
                        verticalPadding: 4
                        inactiveFillColor: Theme.flintPlate
                        activeFillColor: Theme.chalkSurface
                        inactiveTextColor: root.useAccentText ? Theme.chalkText : Theme.flintTextMuted
                        activeTextColor: Theme.inkOnChalk
                        borderColor: (root.accentBorder && optWrap.isOn) ? Theme.sparkAmber : (optWrap.isOn ? Theme.chalkSurface : Theme.hairlineOuter)
                        clickable: true
                        onClicked: root.selected(optWrap.optValue)
                    }
                }
            }
        }
    }
}
