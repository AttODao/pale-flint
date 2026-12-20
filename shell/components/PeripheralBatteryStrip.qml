pragma ComponentBehavior: Bound

import QtQuick
import "../core"

// Peripheral battery chip strip rendered when UPower reports peripheral batteries.
// Shared by ControlCenter and QuickSettingsShade.
Surface {
    id: root

    property var powerService: null
    property bool active: true
    readonly property bool isTab: Profile.isTablet

    visible: active && !!(powerService && powerService.hasPeripheralBatteries)
    implicitHeight: periphFlow.implicitHeight + (isTab ? 20 : 18)
    elevation: "tonal"
    radius: Theme.radiusMd

    Flow {
        id: periphFlow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.isTab ? 10 : 9
        spacing: root.isTab ? 8 : 6

        Repeater {
            model: (root.powerService && root.powerService.peripheralBatteries)
                ? root.powerService.peripheralBatteries
                : []

            delegate: Rectangle {
                id: periphChip
                required property var modelData
                width: Math.min(periphFlow.width, periphRow.implicitWidth + (root.isTab ? 18 : 16))
                height: root.isTab ? 30 : 28
                radius: root.isTab ? 15 : 14
                color: periphChip.modelData.low ? Theme.dangerBg : Theme.surfaceHigh
                border.width: 1
                border.color: periphChip.modelData.low ? Theme.danger : Theme.hairline

                Row {
                    id: periphRow
                    anchors.centerIn: parent
                    spacing: root.isTab ? 6 : 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.iconText || "󰂯")
                        color: periphChip.modelData.low ? Theme.danger : Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: root.isTab ? 13 : 12
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.name || "Peripheral")
                        color: Theme.ink
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, root.isTab ? 120 : 110)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.percentage) + "%" + (periphChip.modelData.charging ? "󱐋" : "")
                        color: periphChip.modelData.low ? Theme.danger : Theme.inkHi
                        font.family: Theme.fontMono
                        font.pixelSize: root.isTab ? 12 : 11
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
}
