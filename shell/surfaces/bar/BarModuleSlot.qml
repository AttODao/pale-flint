pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../components"

// Modular StatusBar slot wrapper.
// IMPORTANT: Never bind parent `visible` to `modLoader.item.visible` (Qt 6 returns effective
// visibility `parent.visible && explicitVisible`, causing a permanent invisible deadlock).
// Instead, loaded module items expose an explicit boolean `moduleVisible` (defaulting to true).
Item {
    id: modSlot

    property string moduleId: ""
    property Component moduleComponent: null
    property var customBarModuleService: null

    readonly property bool isCustom: moduleId.indexOf("custom:") === 0
    readonly property string customName: isCustom ? moduleId.slice(7) : ""
    readonly property var customData: (isCustom && customBarModuleService)
        ? customBarModuleService.moduleOutput(customName)
        : null
    readonly property bool customVisible: isCustom && customData !== null
        && (String(customData.text || "").length > 0 || String(customData.icon || "").length > 0)

    readonly property var loadedItem: modLoader.item
    readonly property bool itemVisible: loadedItem
        ? (loadedItem.moduleVisible !== undefined ? !!loadedItem.moduleVisible : true)
        : false

    readonly property real loadedW: loadedItem
        ? (loadedItem.implicitWidth > 0 ? loadedItem.implicitWidth : loadedItem.width)
        : 0
    readonly property real loadedH: loadedItem
        ? (loadedItem.implicitHeight > 0 ? loadedItem.implicitHeight : loadedItem.height)
        : 0

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    visible: isCustom ? customVisible : itemVisible
    implicitWidth: isCustom ? (customVisible ? customPillWrap.implicitWidth : 0) : (itemVisible ? loadedW : 0)
    implicitHeight: isCustom ? (customVisible ? customPillWrap.implicitHeight : 0) : (itemVisible ? loadedH : 0)
    width: visible ? implicitWidth : 0
    height: visible ? implicitHeight : 0

    Loader {
        id: modLoader
        active: !modSlot.isCustom
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: modSlot.isCustom ? null : modSlot.moduleComponent
    }

    Item {
        id: customPillWrap
        visible: modSlot.customVisible
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: Math.max(Theme.touchTargetMin, customPill.implicitWidth)
        implicitHeight: Profile.isTablet ? 44 : Math.max(Theme.touchTargetMin, 28)
        width: implicitWidth
        height: implicitHeight

        ChamferSurface {
            id: customPill
            anchors.centerIn: parent
            height: 24
            implicitWidth: customPillRow.implicitWidth + 16
            implicitHeight: 24
            width: implicitWidth
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: customTap.pressed
                ? Theme.surfacePress
                : (customHover.hovered ? Theme.surfaceHigh : Theme.flintPlate)
            borderColor: customHover.hovered ? Theme.chalkSurface : Theme.hairlineOuter
            borderWidth: Theme.borderWidth

            Row {
                id: customPillRow
                anchors.centerIn: parent
                spacing: 5

                Text {
                    visible: !!(modSlot.customData && String(modSlot.customData.icon || "").length > 0)
                    text: modSlot.customData ? String(modSlot.customData.icon || "") : ""
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: !!(modSlot.customData && String(modSlot.customData.text || "").length > 0)
                    text: modSlot.customData ? String(modSlot.customData.text || "") : ""
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                    font.features: ({ "tnum": 1 })
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        HoverHandler {
            id: customHover
            enabled: !Profile.isTablet
            cursorShape: (modSlot.customData && modSlot.customData.clickable)
                ? Qt.PointingHandCursor
                : Qt.ArrowCursor
        }

        TapHandler {
            id: customTap
            enabled: !!(modSlot.customData && modSlot.customData.clickable)
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                if (modSlot.customBarModuleService) {
                    modSlot.customBarModuleService.triggerClick(modSlot.customName);
                }
            }
        }
    }
}
