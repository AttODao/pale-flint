import QtQuick
import "../core"

// Compact chamfered badge / choice chip with tabular mono typography.
// Inactive: flintPlate + chalkText; Active: chalkSurface + inkOnChalk + optional amber notch.
Item {
    id: root

    property string text: ""
    property bool active: false
    property bool showCornerNotch: true
    property bool chamferTL: false
    property bool chamferTR: true
    property bool chamferBL: false
    property bool chamferBR: false
    property real chamferSize: Theme.chamferSm
    property color inactiveFillColor: Theme.flintPlate
    property color activeFillColor: Theme.chalkSurface
    property color inactiveTextColor: Theme.chalkText
    property color activeTextColor: Theme.inkOnChalk
    property color borderColor: active ? Theme.chalkSurface : Theme.hairlineOuter
    property int fontPixelSize: Theme.px(10)
    property bool uppercase: true
    property int horizontalPadding: 8
    property int verticalPadding: 3
    property bool clickable: false
    property real maxWidth: 0

    signal clicked()

    implicitWidth: root.maxWidth > 0
        ? Math.min(root.maxWidth, badgeText.implicitWidth + horizontalPadding * 2)
        : (badgeText.implicitWidth + horizontalPadding * 2)
    implicitHeight: Math.max(18, badgeText.implicitHeight + verticalPadding * 2)

    readonly property color resolvedFillColor: root.active
        ? root.activeFillColor
        : (root.clickable && tapHandler.pressed ? Theme.surfacePress : root.inactiveFillColor)
    readonly property color resolvedTextColor: root.active ? root.activeTextColor : root.inactiveTextColor
    readonly property string displayText: root.uppercase ? String(root.text || "").toUpperCase() : String(root.text || "")

    ChamferSurface {
        id: plate
        anchors.fill: parent
        y: (root.clickable && tapHandler.pressed) ? 1 : 0
        chamferTL: root.chamferTL
        chamferTR: root.chamferTR
        chamferBL: root.chamferBL
        chamferBR: root.chamferBR
        chamferSize: root.chamferSize
        fillColor: root.resolvedFillColor
        borderColor: root.borderColor
        borderWidth: Theme.borderWidth
        cornerNotch: root.active && root.showCornerNotch && root.chamferTR
        sparkColor: Theme.sparkAmber

        Behavior on y {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Text {
            id: badgeText
            objectName: "inlayBadgeText"
            anchors.centerIn: parent
            width: root.maxWidth > 0
                ? Math.min(implicitWidth, Math.max(0, root.maxWidth - root.horizontalPadding * 2))
                : implicitWidth
            horizontalAlignment: Text.AlignHCenter
            elide: root.maxWidth > 0 ? Text.ElideRight : Text.ElideNone
            text: root.displayText
            color: root.resolvedTextColor
            font.family: Theme.fontMono
            font.pixelSize: Math.round(root.fontPixelSize)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.8
            font.features: ({ "tnum": 1 })
        }
    }

    TapHandler {
        id: tapHandler
        enabled: root.clickable
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
    }
}
