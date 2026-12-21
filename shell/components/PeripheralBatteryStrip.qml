pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil

// Peripheral battery strip rendered with 5-block SegmentedMeters, tabular mono %,
// and sparkAmber charging bolt when UPower reports peripheral batteries.
Surface {
    id: root

    property var powerService: null
    property bool active: true
    readonly property bool isTab: Profile.isTablet
    readonly property var _batteries: (powerService && ListUtil.isListLike(powerService.peripheralBatteries))
        ? ListUtil.toArray(powerService.peripheralBatteries)
        : []

    visible: active && !!(powerService && powerService.hasPeripheralBatteries)
    implicitHeight: periphFlow.implicitHeight + (isTab ? 18 : 16)
    height: implicitHeight
    clip: true
    elevation: "tonal"
    radius: Theme.chamferMd

    Flow {
        id: periphFlow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.isTab ? 9 : 8
        spacing: root.isTab ? 8 : 6

        Repeater {
            model: root._batteries

            delegate: ChamferSurface {
                id: periphChip
                required property var modelData
                readonly property real pctValue: Math.max(0, Math.min(1, Number(modelData.percentage || 0) / 100.0))

                width: Math.min(periphFlow.width, periphRow.implicitWidth + (root.isTab ? 18 : 14))
                height: root.isTab ? 30 : 26
                clip: true
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: periphChip.modelData.low ? Theme.dangerBg : Theme.flintWell
                borderColor: periphChip.modelData.low ? Theme.dangerOxide : Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                cornerNotch: !!periphChip.modelData.charging
                sparkColor: Theme.sparkAmber

                Row {
                    id: periphRow
                    anchors.centerIn: parent
                    spacing: root.isTab ? 6 : 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.iconText || "󰂯")
                        color: periphChip.modelData.low ? Theme.dangerOxide : Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: root.isTab ? 13 : 12
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.name || "Peripheral")
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, root.isTab ? 100 : 90)
                    }

                    SegmentedMeter {
                        anchors.verticalCenter: parent.verticalCenter
                        segments: 5
                        value: periphChip.pctValue
                        gap: 2
                        width: root.isTab ? 34 : 28
                        height: 6
                        low: !!periphChip.modelData.low
                        fillColor: periphChip.modelData.charging ? Theme.sparkAmber : Theme.chalkSurface
                        emptyColor: Theme.hairlineInner
                        lowColor: Theme.dangerOxide
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(periphChip.modelData.percentage) + "%"
                        color: periphChip.modelData.low ? Theme.dangerOxide : Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.isTab ? 11 : 10)
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }

                    Text {
                        visible: !!periphChip.modelData.charging
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󱐋"
                        color: Theme.sparkAmber
                        font.family: Theme.fontMono
                        font.pixelSize: root.isTab ? 12 : 11
                    }
                }
            }
        }
    }
}
