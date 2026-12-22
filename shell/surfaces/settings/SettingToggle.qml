pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../components"

// Architectural Mineral chamfered ON/OFF toggle button (zero pill radius).
ChamferSurface {
    id: root

    property bool checked: false
    property bool enabledToggle: true
    property string onLabel: "ON"
    property string offLabel: "OFF"

    signal toggled(bool nextChecked)

    implicitWidth: Profile.isTablet ? 84 : 68
    implicitHeight: Profile.isTablet ? 48 : 32
    activeFocusOnTab: root.enabledToggle
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.name: root.checked ? root.onLabel : root.offLabel
    chamferTL: false
    chamferTR: true
    chamferBL: false
    chamferBR: false
    chamferSize: Theme.chamferSm
    fillColor: !root.enabledToggle
        ? Theme.flintBase
        : (root.checked
            ? Theme.chalkSurface
            : (toggleTap.pressed
                ? Theme.surfacePress
                : ((!Profile.isTablet && toggleHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)))
    borderColor: root.activeFocus
        ? Theme.focusRing
        : (!root.enabledToggle ? Theme.hairlineInner : (root.checked ? Theme.chalkSurface : Theme.controlBorder))
    borderWidth: root.activeFocus ? 2 : Theme.borderWidth
    cornerNotch: root.checked && root.enabledToggle
    sparkColor: Theme.sparkAmber
    opacity: root.enabledToggle ? 1.0 : 0.45

    Keys.onReturnPressed: function(event) {
        if (root.enabledToggle) {
            root.toggled(!root.checked);
            event.accepted = true;
        }
    }
    Keys.onEnterPressed: function(event) {
        if (root.enabledToggle) {
            root.toggled(!root.checked);
            event.accepted = true;
        }
    }
    Keys.onSpacePressed: function(event) {
        if (root.enabledToggle) {
            root.toggled(!root.checked);
            event.accepted = true;
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            radius: 0
            color: root.checked ? Theme.inkOnChalk : Theme.flintTextMuted
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.checked ? root.onLabel : root.offLabel
            color: root.checked ? Theme.inkOnChalk : Theme.chalkText
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(11)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6
        }
    }

    HoverHandler {
        id: toggleHover
        enabled: !Profile.isTablet
        cursorShape: root.enabledToggle ? Qt.PointingHandCursor : Qt.ForbiddenCursor
    }

    TapHandler {
        id: toggleTap
        enabled: root.enabledToggle
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.toggled(!root.checked)
    }
}
