import QtQuick
import "../core"

// Chamfered Architectural Mineral icon button with tonal, accent (chalk inlay), ghost, and danger variants.
// Automatically respects Profile.minTouchTarget (48px tablet / 32px PC).
Item {
    id: root

    property string iconText: ""
    property string variant: "tonal" // "tonal" | "accent" | "ghost" | "danger"
    property bool circular: false
    property bool active: false
    property int buttonSize: Profile.minTouchTarget
    property real radius: Theme.chamferSm
    property string accessibleLabel: ""

    signal clicked()
    signal pressAndHold()

    implicitWidth: Math.max(buttonSize, Profile.minTouchTarget)
    implicitHeight: Math.max(buttonSize, Profile.minTouchTarget)

    readonly property bool _isChalkActive: variant === "accent" || active
    readonly property bool _dangerEngaged: variant === "danger" && (tapHandler.pressed || (!Profile.isTablet && hoverHandler.hovered))
    readonly property real _chamfer: Math.min(Math.max(0, radius > 0 ? radius : Theme.chamferSm), Theme.chamferMd)

    readonly property color color: _fillColor
    readonly property color _fillColor: {
        if (_isChalkActive) {
            return tapHandler.pressed ? Theme.chalkText : Theme.chalkSurface;
        }
        if (variant === "danger") {
            if (tapHandler.pressed) {
                return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.28);
            }
            if (!Profile.isTablet && hoverHandler.hovered) {
                return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.16);
            }
            return Theme.flintPlate;
        }
        if (variant === "ghost") {
            return tapHandler.pressed ? Theme.surfacePress : "transparent";
        }
        return tapHandler.pressed ? Theme.surfacePress : Theme.flintPlate;
    }

    readonly property color _borderColor: {
        if (_isChalkActive) return Theme.chalkSurface;
        if (_dangerEngaged) return Theme.dangerOxide;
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
        borderWidth: root.variant === "ghost" ? 0 : Theme.borderWidth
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
    }

    TapHandler {
        id: tapHandler
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
        onLongPressed: root.pressAndHold()
    }
}
