pragma ComponentBehavior: Bound

import QtQuick
import "../../core"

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
    implicitWidth: isCustom ? (customVisible ? customPill.implicitWidth : 0) : (itemVisible ? loadedW : 0)
    implicitHeight: isCustom ? (customVisible ? customPill.implicitHeight : 0) : (itemVisible ? loadedH : 0)
    width: visible ? implicitWidth : 0
    height: visible ? implicitHeight : 0

    Loader {
        id: modLoader
        active: !modSlot.isCustom
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: modSlot.isCustom ? null : modSlot.moduleComponent
    }

    Rectangle {
        id: customPill
        visible: modSlot.customVisible
        anchors.verticalCenter: parent.verticalCenter
        height: 24
        implicitWidth: customPillRow.implicitWidth + 16
        implicitHeight: 24
        width: implicitWidth
        radius: 12
        color: customTap.pressed
            ? Theme.surfacePress
            : (customHover.hovered ? Theme.surfaceHigh : Theme.surfaceTonal)
        border.width: 1
        border.color: customHover.hovered ? Theme.hairlineTop : Theme.hairline

        Row {
            id: customPillRow
            anchors.centerIn: parent
            spacing: 5

            Text {
                visible: !!(modSlot.customData && String(modSlot.customData.icon || "").length > 0)
                text: modSlot.customData ? String(modSlot.customData.icon || "") : ""
                color: Theme.inkHi
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: !!(modSlot.customData && String(modSlot.customData.text || "").length > 0)
                text: modSlot.customData ? String(modSlot.customData.text || "") : ""
                color: Theme.ink
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(11)
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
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
