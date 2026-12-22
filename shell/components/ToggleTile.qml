pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"

// Architectural Mineral chamfered Quick Settings toggle tile (chamferTR: true).
// OFF = flintPlate + muted label; ON = solid chalkSurface inlay + inkOnChalk + sparkAmber notch.
// Supports optional 3-state progress indicator (stateSteps / stateIndex) and long-press deep-link.
// Uses Qt6 TapHandler (ReleaseWithinBounds) + desktop-only HoverHandler.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconText: ""
    property bool checked: false
    property bool autoToggle: true
    property bool hasExpand: false
    property int stateSteps: 0
    property int stateIndex: -1
    property color stateAccentColor: Theme.sparkAmber
    property bool focusHighlight: false

    signal toggled(bool nextChecked)
    signal expandClicked()
    signal longPressed()

    implicitWidth: 180
    implicitHeight: 56

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.subtitle.length > 0 ? (root.title + " (" + root.subtitle + ")") : root.title
    Accessible.checkable: true
    Accessible.checked: root.checked

    readonly property bool _pressed: mainTap.pressed || expandTap.pressed
    readonly property bool _showFocusRing: root.activeFocus || root.focusHighlight
    readonly property bool _hasMultiState: root.stateSteps > 1 && root.stateIndex >= 0
    readonly property color color: _fillColor
    readonly property color _fillColor: {
        if (checked) {
            return (mainTap.pressed || (!Profile.isTablet && mainHover.hovered))
                ? Theme.chalkText
                : Theme.chalkSurface;
        }
        return mainTap.pressed
            ? Theme.surfacePress
            : ((!Profile.isTablet && mainHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate);
    }

    function _triggerToggle() {
        const next = !root.checked;
        if (root.autoToggle) {
            root.checked = next;
        }
        root.toggled(next);
    }

    Keys.onReturnPressed: function(event) {
        if ((event.modifiers & Qt.ShiftModifier) && root.hasExpand) {
            root.expandClicked();
        } else {
            root._triggerToggle();
        }
        event.accepted = true;
    }
    Keys.onEnterPressed: function(event) {
        if ((event.modifiers & Qt.ShiftModifier) && root.hasExpand) {
            root.expandClicked();
        } else {
            root._triggerToggle();
        }
        event.accepted = true;
    }
    Keys.onSpacePressed: function(event) {
        root._triggerToggle();
        event.accepted = true;
    }
    Keys.onMenuPressed: function(event) {
        if (root.hasExpand) {
            root.expandClicked();
        } else {
            root.longPressed();
        }
        event.accepted = true;
    }

    ChamferSurface {
        id: plate
        anchors.fill: parent
        y: root._pressed ? 1 : 0
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: root._fillColor
        borderColor: root._showFocusRing
            ? Theme.focusRing
            : (root.checked ? Theme.chalkSurface : Theme.controlBorder)
        borderWidth: root._showFocusRing ? 2 : Theme.borderWidth
        cornerNotch: root.checked || (root._hasMultiState && root.stateIndex >= root.stateSteps - 1)
        sparkColor: root.stateAccentColor

        Behavior on y {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: root.hasExpand ? (Profile.isTablet ? 52 : 48) : 14
            spacing: 10

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: root.checked
                    ? Theme.inkOnChalk
                    : (root._hasMultiState ? root.stateAccentColor : Theme.chalkText)
                font.family: Theme.fontMono
                font.pixelSize: 18
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(40, parent.width - 34)
                spacing: 2

                Text {
                    width: parent.width
                    text: root.title
                    color: root.checked ? Theme.inkOnChalk : Theme.chalkText
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(13)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.subtitle.length > 0
                    width: parent.width
                    text: root.subtitle
                    color: root.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                    opacity: root.checked ? 0.78 : 1.0
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(10)
                    font.letterSpacing: 0.4
                    elide: Text.ElideRight
                }

                Row {
                    objectName: "toggleTileStateBars"
                    visible: root._hasMultiState
                    spacing: 3
                    topPadding: 1

                    Repeater {
                        model: root._hasMultiState ? root.stateSteps : 0

                        Rectangle {
                            required property int index
                            readonly property bool lit: index <= root.stateIndex
                            width: 12
                            height: 3
                            radius: 0
                            color: lit
                                ? (root.checked ? Theme.inkOnChalk : root.stateAccentColor)
                                : (root.checked
                                    ? Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.48)
                                    : Qt.rgba(Theme.flintTextMuted.r, Theme.flintTextMuted.g, Theme.flintTextMuted.b, 0.78))
                        }
                    }
                }
            }
        }

        Item {
            id: mainArea
            objectName: "toggleTileMain"
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: root.hasExpand ? expandArea.left : parent.right

            HoverHandler {
                id: mainHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: mainTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root._triggerToggle()
                onLongPressed: root.longPressed()
            }
        }

        Item {
            id: expandArea
            objectName: "toggleTileExpand"
            visible: root.hasExpand
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Profile.isTablet ? 48 : 44
            activeFocusOnTab: root.hasExpand && root.activeFocusOnTab
            Accessible.role: Accessible.Button
            Accessible.name: root.title + " の詳細"

            Keys.onReturnPressed: function(event) {
                root.expandClicked();
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                root.expandClicked();
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                root.expandClicked();
                event.accepted = true;
            }

            Rectangle {
                anchors.fill: parent
                visible: expandArea.activeFocus
                color: "transparent"
                border.width: 2
                border.color: Theme.sparkAmber
                z: 2
            }

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                anchors.rightMargin: 1
                visible: expandTap.pressed || (!Profile.isTablet && expandHover.hovered)
                color: expandTap.pressed
                    ? (root.checked ? Theme.chalkText : Theme.surfacePress)
                    : Qt.rgba(Theme.chalkText.r, Theme.chalkText.g, Theme.chalkText.b, 0.08)
            }

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: Math.round(parent.height * 0.56)
                color: root.checked
                    ? Qt.rgba(Theme.inkOnChalk.r, Theme.inkOnChalk.g, Theme.inkOnChalk.b, 0.24)
                    : Theme.hairlineOuter
            }

            Text {
                anchors.centerIn: parent
                text: "›"
                color: root.checked ? Theme.inkOnChalk : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 18
            }

            HoverHandler {
                id: expandHover
                enabled: !Profile.isTablet
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: expandTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.expandClicked()
            }
        }
    }
}
