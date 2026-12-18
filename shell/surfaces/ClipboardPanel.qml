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
    property int selectedIndex: 0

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

    onQueryTextChanged: selectedIndex = 0
    onFilteredEntriesChanged: {
        if (filteredEntries.length === 0) {
            selectedIndex = 0;
        } else if (selectedIndex >= filteredEntries.length) {
            selectedIndex = filteredEntries.length - 1;
        } else if (selectedIndex < 0) {
            selectedIndex = 0;
        }
    }

    function open() {
        queryText = "";
        selectedIndex = 0;
        active = true;
        if (clipboardService) clipboardService.refresh();
        focusTimer.restart();
    }

    function close() {
        active = false;
        queryText = "";
        selectedIndex = 0;
    }

    function toggle() {
        if (active) close();
        else open();
    }

    function moveSelection(delta) {
        const len = filteredEntries.length;
        if (len <= 0) return;
        selectedIndex = (selectedIndex + delta + len) % len;
        clipList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function copySelected() {
        if (!clipboardService || selectedIndex < 0 || selectedIndex >= filteredEntries.length) return;
        const item = filteredEntries[selectedIndex];
        if (!item || !item.id) return;
        clipboardService.copyEntry(item.id);
        close();
    }

    function deleteSelected() {
        if (!clipboardService || selectedIndex < 0 || selectedIndex >= filteredEntries.length) return;
        const item = filteredEntries[selectedIndex];
        if (!item || !item.id) return;
        clipboardService.deleteEntry(item.id);
    }

    function togglePinSelected() {
        if (!clipboardService || selectedIndex < 0 || selectedIndex >= filteredEntries.length) return;
        const item = filteredEntries[selectedIndex];
        if (!item || !item.id) return;
        clipboardService.togglePin(item.id);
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
                    Keys.onDownPressed: root.moveSelection(1)
                    Keys.onUpPressed: root.moveSelection(-1)
                    Keys.onReturnPressed: root.copySelected()
                    Keys.onEnterPressed: root.copySelected()
                    Keys.onPressed: function(event) {
                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N) {
                            root.moveSelection(1);
                            event.accepted = true;
                        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                            root.moveSelection(-1);
                            event.accepted = true;
                        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D) {
                            root.togglePinSelected();
                            event.accepted = true;
                        } else if ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Delete) {
                            root.deleteSelected();
                            event.accepted = true;
                        }
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: searchInput.text.length === 0
                        text: "Search clipboard..."
                        color: Theme.inkFaint
                        font.family: Theme.fontSans
                        font.pixelSize: 14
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
                    required property int index

                    readonly property bool isSelected: clipCard.index === root.selectedIndex
                    readonly property bool isPinned: !!clipCard.modelData.pinned

                    width: clipList.width
                    implicitHeight: clipRow.implicitHeight + 20
                    height: implicitHeight
                    elevation: "tonal"
                    radius: Theme.radiusMd

                    Rectangle {
                        anchors.fill: parent
                        radius: clipCard.radius
                        color: clipCard.isSelected ? Theme.accent : "transparent"
                        opacity: clipCard.isSelected ? 0.14 : 0.0
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: clipCard.radius
                        color: "transparent"
                        border.width: clipCard.isSelected ? 1 : 0
                        border.color: Theme.focusRing
                    }

                    Row {
                        id: clipRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 8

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
                            width: Math.max(80, parent.width - (clipCard.modelData.type === "image" ? 148 : 84))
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
                            iconText: clipCard.isPinned ? "󰐃" : "󰤱"
                            variant: clipCard.isPinned ? "accent" : "ghost"
                            buttonSize: 32
                            accessibleLabel: clipCard.isPinned ? "Unpin entry" : "Pin entry"
                            onClicked: {
                                if (root.clipboardService) root.clipboardService.togglePin(clipCard.modelData.id);
                            }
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
                        anchors.rightMargin: 84
                        onClicked: {
                            root.selectedIndex = clipCard.index;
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
