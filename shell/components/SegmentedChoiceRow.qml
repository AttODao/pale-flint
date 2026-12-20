pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Reusable labeled row of segmented pill buttons used in SettingsPanel.
Column {
    id: root

    property string title: ""
    property var options: []
    property var currentValue: null
    property var isSelectedFn: null
    property int optionHeight: 36
    property int optionWidth: 0
    property int horizontalPadding: 24
    property bool monospace: false
    property int fontSize: Theme.px(12)
    property bool useAccentText: false
    property bool accentBorder: false

    signal selected(var value)

    spacing: 6

    Text {
        visible: root.title.length > 0
        text: root.title
        color: Theme.inkMuted
        font.family: Theme.fontSans
        font.pixelSize: root.accentBorder ? Theme.px(12) : 12
        font.weight: Font.DemiBold
    }

    Row {
        spacing: 8

        Repeater {
            model: root.options

            delegate: Rectangle {
                id: optPill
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
                width: root.optionWidth > 0 ? root.optionWidth : (optText.implicitWidth + root.horizontalPadding)
                radius: Math.round(root.optionHeight / 2)
                color: isOn ? Theme.accent : (optTap.pressed ? Theme.surfacePress : Theme.surfaceTonal)
                border.width: 1
                border.color: (root.accentBorder && isOn) ? Theme.accent : Theme.hairline

                Text {
                    id: optText
                    anchors.centerIn: parent
                    text: optPill.optLabel
                    color: optPill.isOn ? Theme.accentFg : (root.useAccentText ? Theme.inkHi : Theme.ink)
                    font.family: root.monospace ? Theme.fontMono : Theme.fontSans
                    font.pixelSize: root.fontSize
                    font.weight: Font.Medium
                }

                TapHandler {
                    id: optTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.selected(optPill.optValue)
                }
            }
        }
    }
}
