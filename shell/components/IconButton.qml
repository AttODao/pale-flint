import QtQuick
import "../core"

// Chamfered Architectural Mineral icon button with tonal, accent (chalk inlay), ghost, and danger variants.
// Automatically respects Profile.minTouchTarget (48px tablet / 32px PC).
Item {
    id: root

    property string iconText: ""
    property string variant: "tonal" // "tonal" | "accent" | "ghost" | "danger"
    property bool active: false
    property int buttonSize: Profile.minTouchTarget
    property real radius: Theme.chamferSm
    property string accessibleLabel: ""

    signal clicked()
    signal pressAndHold()

    implicitWidth: Math.max(buttonSize, Profile.minTouchTarget)
    implicitHeight: Math.max(buttonSize, Profile.minTouchTarget)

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
    readonly property bool _isChalkActive: variant === "accent" || active
    readonly property bool _dangerEngaged: variant === "danger" && (tapHandler.pressed || _hoveredDesktop)
    readonly property real _chamfer: Math.min(Math.max(0, radius > 0 ? radius : Theme.chamferSm), Theme.chamferMd)

    readonly property color color: _fillColor
    readonly property color _fillColor: {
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
        if (_isChalkActive) return Theme.chalkSurface;
        if (_dangerEngaged) return Theme.dangerOxide;
        if (_hoveredDesktop) return Theme.chalkSurface;
        return Theme.hairlineOuter;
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

        Text {
            anchors.centerIn: parent
            text: root.iconText
            color: {
                if (root._isChalkActive) return Theme.inkOnChalk;
                if (root._dangerEngaged) return Theme.dangerOxide;
                return Theme.chalkText;
            }
            font.family: Theme.fontMono
            font.pixelSize: Math.round(Math.min(root.width, root.height) * 0.44)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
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
