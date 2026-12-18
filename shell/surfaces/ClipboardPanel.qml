pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Clipboard history overlay panel (text + image previews, search, click-to-copy, delete, clear).
PanelWindow {
    id: root

    property var clipboardService: null
    property bool active: false
    property string queryText: ""

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-clipboard"
    color: "transparent"

    readonly property var filteredEntries: clipboardService
        ? clipboardService.search(queryText)
        : []

    function open() {
        queryText = "";
        active = true;
        if (clipboardService) clipboardService.refresh();
        focusTimer.restart();
    }

    function close() {
        active = false;
        queryText = "";
    }

    function toggle() {
        if (active) close();
        else open();
    }

    Timer {
        id: focusTimer
        interval: 16
        repeat: false
        onTriggered: searchInput.forceActiveFocus()
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Surface {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Profile.navBarHeight / 2)
        width: Math.min(parent.width - 32, Profile.isTablet ? 560 : 480)
        height: Math.min(parent.height - 96 - Profile.navBarHeight, 560)
        radius: Profile.isTablet ? 24 : 20
        elevation: "panel"

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Header
            Item {
                width: parent.width
                height: 36

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Clipboard"
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰩺"
                    variant: "tonal"
                    buttonSize: 34
                    accessibleLabel: "Clear clipboard history"
                    onClicked: {
                        if (root.clipboardService) root.clipboardService.clearAll();
                    }
                }
            }

            // Search box
            Rectangle {
                width: parent.width
                height: 42
                radius: 12
                color: Theme.surfaceTonal
                border.width: 1
                border.color: searchInput.activeFocus ? Theme.focusRing : Theme.hairline

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: Text.AlignVCenter
                    text: root.queryText
                    onTextChanged: root.queryText = text
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    clip: true

                    Keys.onEscapePressed: root.close()

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: searchInput.text.length === 0
                        text: "Search clipboard..."
                        color: Theme.inkFaint
                        font.family: Theme.fontSans
                        font.pixelSize: 13.5
                    }
                }
            }

            // Entries list
            ListView {
                id: clipList
                width: parent.width
                height: parent.height - 102
                clip: true
                spacing: 8
                model: root.filteredEntries

                delegate: Surface {
                    id: clipCard
                    required property var modelData

                    width: clipList.width
                    implicitHeight: clipRow.implicitHeight + 20
                    height: implicitHeight
                    elevation: "tonal"
                    radius: Theme.radiusMd

                    Row {
                        id: clipRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 10

                        Image {
                            visible: clipCard.modelData.type === "image" && !!clipCard.modelData.imagePath
                            anchors.verticalCenter: parent.verticalCenter
                            width: 56
                            height: 44
                            fillMode: Image.PreserveAspectCrop
                            source: clipCard.modelData.imagePath ? ("file://" + clipCard.modelData.imagePath) : ""
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - (clipCard.modelData.type === "image" ? 114 : 48))
                            text: String(clipCard.modelData.preview || clipCard.modelData.text || "")
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                            elide: Text.ElideRight
                        }

                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            iconText: "✕"
                            variant: "ghost"
                            buttonSize: 32
                            accessibleLabel: "Delete entry"
                            onClicked: {
                                if (root.clipboardService) root.clipboardService.deleteEntry(clipCard.modelData.id);
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: 44
                        onClicked: {
                            if (root.clipboardService) root.clipboardService.copyEntry(clipCard.modelData.id);
                            root.close();
                        }
                    }
                }
            }

            Text {
                visible: root.filteredEntries.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "Clipboard is empty"
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
            }
        }
    }
}
