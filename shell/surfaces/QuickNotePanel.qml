pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../components"

// Floating Architectural Mineral Quick Note markdown scratchpad (Feature J2).
// Respects StatusBar and NavBar; flushes save on close.
OverlayPanelWindow {
    id: root

    property var quickNoteService: null
    property var oskAutoService: null

    property bool confirmClear: false
    property bool copiedFeedback: false

    onActiveChanged: {
        if (!active && root.oskAutoService) {
            root.oskAutoService.setShellInputFocused(false, "quick-note");
        }
    }

    readonly property var noteStats: quickNoteService ? quickNoteService.stats : ({ lines: 0, words: 0, chars: 0 })
    readonly property bool isSaving: !!(quickNoteService && quickNoteService.saving)
    readonly property bool isDirty: !!(quickNoteService && quickNoteService.dirty)

    panelNamespace: "pale-flint-quick-note"
    fadeOutDuration: Theme.motionStandard
    onDismissRequested: root.close()

    function open() {
        confirmClear = false;
        copiedFeedback = false;
        copiedFeedbackTimer.stop();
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
        copiedFeedback = false;
        copiedFeedbackTimer.stop();
        if (quickNoteService) {
            quickNoteService.saveNow();
        }
        active = false;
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
        function onCopied() {
            root.copiedFeedback = true;
            copiedFeedbackTimer.restart();
        }
    }

    Timer {
        id: copiedFeedbackTimer
        interval: 1500
        repeat: false
        onTriggered: root.copiedFeedback = false
    }

    Timer {
        id: confirmClearTimer
        interval: 3000
        repeat: false
        onTriggered: root.confirmClear = false
    }

    ChamferSurface {
        readonly property int _oskReserve: (Profile.isTablet && noteEdit.activeFocus) ? 280 : 0
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Profile.barHeight + 16
        width: Math.min(parent.width - 32, Profile.isTablet ? 580 : 520)
        height: Math.max(180, Math.min(parent.height - Profile.barHeight - Profile.navBarHeight - _oskReserve - 32, Profile.isTablet ? 520 : 480))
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
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionStandard
                easing.type: Easing.OutCubic
            }
        }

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
                            width: 7
                            height: 7
                            radius: 0
                            color: (root.isSaving || root.isDirty) ? Theme.sparkAmber : Theme.flintTextMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "QUICK NOTE"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Bold
                            font.letterSpacing: 1.0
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
                            accessibleLabel: "タイムスタンプを挿入"
                            onClicked: {
                                if (root.quickNoteService) {
                                    root.quickNoteService.insertTimestamp();
                                }
                                noteEdit.forceActiveFocus();
                            }
                        }

                        IconButton {
                            objectName: "quickNoteCopyBtn"
                            enabled: noteEdit.text.length > 0
                            iconText: root.copiedFeedback ? "󰄬" : "󰆏"
                            variant: "tonal"
                            active: root.copiedFeedback
                            buttonSize: 44
                            accessibleLabel: root.copiedFeedback ? "コピーしました" : "メモをコピー"
                            onClicked: {
                                if (root.quickNoteService) {
                                    root.quickNoteService.copyAll();
                                }
                            }
                        }

                        IconButton {
                            objectName: "quickNoteClearBtn"
                            enabled: noteEdit.text.length > 0
                            iconText: "󰆴"
                            variant: root.confirmClear ? "dangerConfirm" : "danger"
                            confirmLabel: "消去"
                            buttonSize: 44
                            accessibleLabel: root.confirmClear ? "メモの消去を確定" : "メモを消去"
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
                            accessibleLabel: "クイックノートを閉じる"
                            onClicked: root.close()
                        }
                    }
                }

                // Scrollable Markdown Editor inside RecessedWell
                RecessedWell {
                    width: parent.width
                    height: Math.max(120, parent.height - 96)
                    fillColor: Theme.flintWell
                    topBorderColor: noteEdit.activeFocus ? Theme.sparkAmber : Theme.wellBorder
                    bottomBorderColor: noteEdit.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight
                    clip: true

                    Flickable {
                        id: editorFlick
                        anchors.fill: parent
                        anchors.margins: 12
                        contentWidth: width
                        contentHeight: Math.max(height, noteEdit.contentHeight + 24)
                        clip: true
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

                        TextEdit {
                            id: noteEdit
                            width: editorFlick.width
                            height: Math.max(editorFlick.height, contentHeight + 16)
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "クイックノート"
                            color: Theme.chalkText
                            selectionColor: Theme.chalkSurface
                            selectedTextColor: Theme.inkOnChalk

                            Text {
                                objectName: "quickNotePlaceholder"
                                anchors.left: parent.left
                                anchors.top: parent.top
                                visible: noteEdit.text.length === 0
                                text: "メモを入力..."
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(13)
                            }
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(14)
                            onActiveFocusChanged: {
                                if (root.oskAutoService) {
                                    const focused = !!(activeFocus && root.active);
                                    root.oskAutoService.setShellInputFocused(focused, "quick-note", focused ? noteEdit : null);
                                }
                            }
                            onTextChanged: {
                                if (text.length === 0 && root.confirmClear) {
                                    root.confirmClear = false;
                                    confirmClearTimer.stop();
                                }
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
                        text: root.isSaving ? "SAVING…" : (root.isDirty ? "UNSAVED" : "SAVED")
                        color: (root.isSaving || root.isDirty) ? Theme.sparkAmber : Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.letterSpacing: 0.6
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.noteStats.lines || 0) + " LINES · " + (root.noteStats.chars || 0) + " CHARS"
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
    }
}
