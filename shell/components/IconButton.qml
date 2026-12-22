// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Chamfered Architectural Mineral icon button with tonal, accent (chalk inlay), ghost, danger, and dangerConfirm variants.
// Automatically respects Profile.minTouchTarget (48px tablet / 32px PC).
Item {
    id: root

    property string iconText: ""
    property string variant: "tonal" // "tonal" | "accent" | "ghost" | "danger" | "dangerConfirm"
    property string confirmLabel: ""
    property bool active: false
    property int buttonSize: Profile.minTouchTarget
    property real radius: Theme.chamferSm
    property string accessibleLabel: ""

    signal clicked()
    signal pressAndHold()

    readonly property bool _showConfirmLabel: variant === "dangerConfirm" && confirmLabel.length > 0
    readonly property int _baseSize: Math.max(buttonSize, Profile.minTouchTarget)

    implicitWidth: _showConfirmLabel ? Math.max(_baseSize, contentRow.implicitWidth + 20) : _baseSize
    implicitHeight: _baseSize

    activeFocusOnTab: root.enabled && root.visible
    opacity: root.enabled ? 1.0 : 0.42
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleLabel.length > 0 ? root.accessibleLabel : root.iconText
    Accessible.checkable: root.active
    Accessible.checked: root.active
    Accessible.focusable: root.enabled

    Keys.onReturnPressed: function(event) {
        if (root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }
    Keys.onEnterPressed: function(event) {
        if (root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }
    Keys.onSpacePressed: function(event) {
        if (root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }

    readonly property bool _hoveredDesktop: root.enabled && !Profile.isTablet && hoverHandler.hovered
    readonly property bool _isDangerConfirm: variant === "dangerConfirm"
    readonly property bool _isChalkActive: !_isDangerConfirm && (variant === "accent" || active)
    readonly property bool _dangerEngaged: variant === "danger" && (tapHandler.pressed || _hoveredDesktop)
    readonly property real _chamfer: Math.min(Math.max(0, radius > 0 ? radius : Theme.chamferSm), Theme.chamferMd)

    readonly property color color: _fillColor
    readonly property color _fillColor: {
        if (_isDangerConfirm) {
            return tapHandler.pressed
                ? Qt.darker(Theme.dangerFill, 1.12)
                : (_hoveredDesktop ? Qt.lighter(Theme.dangerFill, 1.08) : Theme.dangerFill);
        }
        if (_isChalkActive) {
            return (tapHandler.pressed || _hoveredDesktop) ? Theme.chalkText : Theme.chalkSurface;
        }
        if (variant === "danger") {
            if (tapHandler.pressed) {
                return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.28);
            }
            if (_hoveredDesktop) {
                return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.16);
            }
            return Theme.flintPlate;
        }
        if (variant === "ghost") {
            return tapHandler.pressed ? Theme.surfacePress : (_hoveredDesktop ? Theme.surfaceHigh : "transparent");
        }
        return tapHandler.pressed ? Theme.surfacePress : (_hoveredDesktop ? Theme.surfaceHigh : Theme.flintPlate);
    }

    readonly property color _borderColor: {
        if (root.activeFocus) return Theme.focusRing;
        if (_isDangerConfirm) return Theme.dangerOxide;
        if (_isChalkActive) return Theme.chalkSurface;
        if (variant === "danger") return Theme.dangerOxide;
        if (_hoveredDesktop) return Theme.chalkSurface;
        return Theme.controlBorder;
    }

    ChamferSurface {
        id: plate
        anchors.fill: parent
        y: tapHandler.pressed ? 1 : 0
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: root._chamfer
        fillColor: root._fillColor
        borderColor: root._borderColor
        borderWidth: root.activeFocus ? 2 : (root.variant === "ghost" && !root._hoveredDesktop ? 0 : Theme.borderWidth)
        cornerNotch: root._isChalkActive
        sparkColor: Theme.sparkAmber

        Behavior on y {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Row {
            id: contentRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: {
                    if (root._isDangerConfirm) return Theme.dangerFg;
                    if (root._isChalkActive) return Theme.inkOnChalk;
                    if (root.variant === "danger") return Theme.dangerOxide;
                    return Theme.chalkText;
                }
                font.family: Theme.fontMono
                font.pixelSize: Math.round(Math.min(root._baseSize, root.height) * 0.44)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            Text {
                objectName: "iconButtonConfirmLabel"
                visible: root._showConfirmLabel
                anchors.verticalCenter: parent.verticalCenter
                text: root.confirmLabel
                color: Theme.dangerFg
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(11)
                font.weight: Font.Bold
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    HoverHandler {
        id: hoverHandler
        enabled: !Profile.isTablet
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
    }

    TapHandler {
        id: tapHandler
        enabled: root.enabled
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
        onLongPressed: root.pressAndHold()
    }
}
