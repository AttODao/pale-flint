pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../components"

// Clipboard history overlay panel (text + image previews, search, click-to-copy, delete, clear).
OverlayPanelWindow {
    id: root

    property var clipboardService: null
    property var oskAutoService: null
    property string queryText: ""
    property int selectedIndex: 0
    property bool confirmClear: false

    panelNamespace: "pale-flint-clipboard"
    onDismissRequested: root.close()

    function _syncOskFocus() {
        if (root.oskAutoService) {
            const focused = !!(searchInput.activeFocus && root.active);
            root.oskAutoService.setShellInputFocused(focused, "clipboard", focused ? searchInput : null);
        }
    }

    onActiveChanged: {
        if (!active) {
            confirmClear = false;
            confirmClearTimer.stop();
        }
        _syncOskFocus();
    }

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
        confirmClear = false;
        confirmClearTimer.stop();
        queryText = "";
        selectedIndex = 0;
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

    Timer {
        id: confirmClearTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmClear = false
    }

    ChamferSurface {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Profile.navBarHeight / 2)
        width: Math.min(parent.width - 32, Profile.isTablet ? 560 : 480)
        height: Math.min(parent.height - 96 - Profile.navBarHeight, 560)
        chamferTL: false
        chamferTR: true
        chamferBL: true
        chamferBR: false
        chamferSize: Theme.chamferLg
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true
        topSparkActive: true
        sparkColor: Theme.sparkAmber

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Header
            Item {
                width: parent.width
                height: Profile.isTablet ? 44 : 36

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CLIPBOARD"
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(12)
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                }

                IconButton {
                    objectName: "clipboardClearBtn"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰩺"
                    variant: root.confirmClear ? "dangerConfirm" : "danger"
                    confirmLabel: "全消去"
                    radius: Theme.chamferSm
                    buttonSize: Profile.isTablet ? 44 : 34
                    accessibleLabel: root.confirmClear ? "履歴の全消去を確定" : "履歴をすべて消去"
                    onClicked: {
                        if (!root.confirmClear) {
                            root.confirmClear = true;
                            confirmClearTimer.restart();
                        } else {
                            root.confirmClear = false;
                            confirmClearTimer.stop();
                            if (root.clipboardService) root.clipboardService.clearAll();
                        }
                    }
                }
            }

            // Search box
            RecessedWell {
                width: parent.width
                height: Profile.isTablet ? 48 : 42
                fillColor: Theme.flintWell
                topBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellBorder
                bottomBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: Text.AlignVCenter
                    text: root.queryText
                    onTextChanged: root.queryText = text
                    onActiveFocusChanged: root._syncOskFocus()
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "クリップボード履歴を検索"
                    color: Theme.chalkText
                    selectionColor: Theme.chalkSurface
                    selectedTextColor: Theme.inkOnChalk
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(13)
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
                        text: "履歴を検索..."
                        color: Theme.flintTextMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(14)
                    }
                }
            }

            // Entries list inside RecessedWell
            RecessedWell {
                width: parent.width
                height: parent.height - (Profile.isTablet ? 116 : 102)
                fillColor: Theme.flintWell

                ListView {
                    id: clipList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 6
                    boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                    boundsMovement: Flickable.FollowBoundsBehavior
                    flickDeceleration: Theme.flickDeceleration
                    maximumFlickVelocity: Theme.flickMaxVelocity
                    rebound: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.elasticReboundMs
                            easing.type: Easing.OutQuint
                        }
                    }
                    model: root.filteredEntries

                    delegate: ChamferSurface {
                        id: clipCard
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: clipCard.index === root.selectedIndex
                        readonly property bool isPinned: !!clipCard.modelData.pinned

                        width: clipList.width
                        implicitHeight: clipRow.implicitHeight + 20
                        height: implicitHeight
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: clipCard.isSelected
                            ? Theme.chalkSurface
                            : ((!Profile.isTablet && clipCardMouse.containsMouse) ? Theme.surfaceHigh : Theme.flintPlate)
                        borderColor: clipCard.isSelected ? Theme.sparkAmber : Theme.hairlineOuter
                        borderWidth: Theme.borderWidth
                        cornerNotch: clipCard.isSelected
                        sparkColor: Theme.sparkAmber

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

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(80, parent.width - (clipCard.modelData.type === "image" ? (Profile.isTablet ? 172 : 148) : (Profile.isTablet ? 108 : 84)))
                                spacing: 4

                                InlayBadge {
                                    visible: clipCard.isPinned
                                    text: "PIN"
                                    active: true
                                    showCornerNotch: false
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(9)
                                    horizontalPadding: 6
                                    verticalPadding: 1
                                    activeFillColor: clipCard.isSelected ? Theme.flintBase : Theme.sparkAmber
                                    activeTextColor: clipCard.isSelected ? Theme.sparkAmber : Theme.inkOnChalk
                                    borderColor: clipCard.isSelected ? Theme.flintBase : Theme.sparkAmber
                                }

                                Text {
                                    width: parent.width
                                    text: String(clipCard.modelData.preview || clipCard.modelData.text || "")
                                    color: clipCard.isSelected ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(12)
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideRight
                                }
                            }

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconText: clipCard.isPinned ? "󰐃" : "󰤱"
                                variant: clipCard.isPinned ? "accent" : "ghost"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 32
                                accessibleLabel: clipCard.isPinned ? "ピン留めを解除" : "ピン留め"
                                onClicked: {
                                    if (root.clipboardService) root.clipboardService.togglePin(clipCard.modelData.id);
                                }
                            }

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconText: "✕"
                                variant: "ghost"
                                radius: Theme.chamferSm
                                buttonSize: Profile.isTablet ? 44 : 32
                                accessibleLabel: "履歴を削除"
                                onClicked: {
                                    if (root.clipboardService) root.clipboardService.deleteEntry(clipCard.modelData.id);
                                }
                            }
                        }

                        MouseArea {
                            id: clipCardMouse
                            anchors.fill: parent
                            anchors.rightMargin: Profile.isTablet ? 108 : 84
                            hoverEnabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedIndex = clipCard.index;
                                if (root.clipboardService) root.clipboardService.copyEntry(clipCard.modelData.id);
                                root.close();
                            }
                        }
                    }
                }

                Text {
                    objectName: "clipboardEmptyText"
                    visible: root.filteredEntries.length === 0
                    anchors.centerIn: parent
                    text: root.queryText.trim().length > 0
                        ? "一致する履歴がありません"
                        : "クリップボードは空です"
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(11)
                    font.letterSpacing: 0.8
                }
            }
        }
    }
}
