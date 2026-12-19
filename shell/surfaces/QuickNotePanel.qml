pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"

// Floating monochrome + #211E55 Quick Note markdown scratchpad (Feature J2).
// Respects 40px StatusBar and 52px 3-button NavBar; flushes save on close.
PanelWindow {
    id: root

    property var quickNoteService: null
    property var oskAutoService: null

    property bool active: false
    property bool confirmClear: false

    onActiveChanged: {
        if (!active && root.oskAutoService) {
            root.oskAutoService.setShellInputFocused(false, "quick-note");
        }
    }

    readonly property var noteStats: quickNoteService ? quickNoteService.stats : ({ lines: 0, words: 0, chars: 0 })
    readonly property bool isSaving: !!(quickNoteService && quickNoteService.saving)
    readonly property bool isDirty: !!(quickNoteService && quickNoteService.dirty)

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
    WlrLayershell.namespace: "pale-flint-quick-note"
    color: "transparent"

    function open() {
        confirmClear = false;
        if (quickNoteService && !quickNoteService.loaded) {
            quickNoteService.load();
        }
        active = true;
        if (quickNoteService && noteEdit.text !== quickNoteService.content) {
            noteEdit.text = quickNoteService.content;
        }
        noteEdit.forceActiveFocus();
    }

    function close() {
        confirmClear = false;
        if (quickNoteService) {
            quickNoteService.saveNow();
        }
        active = false;
    }

    function toggle() {
        if (active) close();
        else open();
    }

    Connections {
        target: root.quickNoteService
        function onLoadedContent() {
            if (root.quickNoteService && noteEdit.text !== root.quickNoteService.content) {
                noteEdit.text = root.quickNoteService.content;
            }
        }
        function onContentChanged() {
            if (root.quickNoteService && noteEdit.text !== root.quickNoteService.content) {
                noteEdit.text = root.quickNoteService.content;
                noteEdit.cursorPosition = noteEdit.text.length;
            }
        }
    }

    Timer {
        id: confirmClearTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmClear = false
    }

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Item {
        anchors.fill: parent
        focus: root.active
        Keys.onEscapePressed: root.close()

        Surface {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Profile.barHeight + 16
            width: Math.min(parent.width - 32, Profile.isTablet ? 580 : 520)
            height: Math.min(parent.height - Profile.barHeight - Profile.navBarHeight - 32, Profile.isTablet ? 520 : 480)
            opacity: root.active ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionStandard
                    easing.type: Easing.OutCubic
                }
            }
            radius: 22
            elevation: "panel"

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // Header: Title + status dot + 44px touch buttons
                Item {
                    width: parent.width
                    height: 44

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: (root.isSaving || root.isDirty) ? Theme.accent : Theme.inkMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Quick Note"
                            color: Theme.inkHi
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        IconButton {
                            iconText: "󰥔"
                            variant: "tonal"
                            buttonSize: 44
                            accessibleLabel: "Insert timestamp"
                            onClicked: {
                                if (root.quickNoteService) {
                                    root.quickNoteService.insertTimestamp();
                                }
                                noteEdit.forceActiveFocus();
                            }
                        }

                        IconButton {
                            iconText: "󰆏"
                            variant: "tonal"
                            buttonSize: 44
                            accessibleLabel: "Copy note"
                            onClicked: {
                                if (root.quickNoteService) {
                                    root.quickNoteService.copyAll();
                                }
                            }
                        }

                        IconButton {
                            iconText: root.confirmClear ? "󰄬" : "󰆴"
                            variant: root.confirmClear ? "accent" : "tonal"
                            buttonSize: 44
                            accessibleLabel: root.confirmClear ? "Confirm clear note" : "Clear note"
                            onClicked: {
                                if (!root.confirmClear) {
                                    root.confirmClear = true;
                                    confirmClearTimer.restart();
                                } else {
                                    root.confirmClear = false;
                                    confirmClearTimer.stop();
                                    if (root.quickNoteService) {
                                        root.quickNoteService.clearAll();
                                    }
                                    noteEdit.text = "";
                                }
                            }
                        }

                        IconButton {
                            iconText: "󰅖"
                            variant: "ghost"
                            buttonSize: 44
                            accessibleLabel: "Close Quick Note"
                            onClicked: root.close()
                        }
                    }
                }

                // Scrollable Markdown Editor
                Rectangle {
                    width: parent.width
                    height: Math.max(120, parent.height - 96)
                    radius: 14
                    color: Theme.surfaceTonal
                    border.width: 1
                    border.color: noteEdit.activeFocus ? Theme.accent : Theme.hairline
                    clip: true

                    Flickable {
                        id: editorFlick
                        anchors.fill: parent
                        anchors.margins: 12
                        contentWidth: width
                        contentHeight: Math.max(height, noteEdit.contentHeight + 24)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        TextEdit {
                            id: noteEdit
                            width: editorFlick.width
                            height: Math.max(editorFlick.height, contentHeight + 16)
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            color: Theme.inkHi
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentFg
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                            onActiveFocusChanged: {
                                if (root.oskAutoService) {
                                    root.oskAutoService.setShellInputFocused(activeFocus && root.active, "quick-note");
                                }
                            }
                            onTextChanged: {
                                if (root.quickNoteService && text !== root.quickNoteService.content) {
                                    root.quickNoteService.setContent(text);
                                }
                            }
                            onCursorRectangleChanged: {
                                const cy = cursorRectangle.y;
                                const ch = cursorRectangle.height;
                                if (cy < editorFlick.contentY) {
                                    editorFlick.contentY = cy;
                                } else if (cy + ch > editorFlick.contentY + editorFlick.height) {
                                    editorFlick.contentY = cy + ch - editorFlick.height;
                                }
                            }
                        }
                    }
                }

                // Subtle footer with stats
                Item {
                    width: parent.width
                    height: 20

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.isSaving ? "Saving…" : (root.isDirty ? "Unsaved" : "Saved")
                        color: Theme.inkMuted
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.noteStats.lines || 0) + " lines · " + (root.noteStats.chars || 0) + " chars"
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
