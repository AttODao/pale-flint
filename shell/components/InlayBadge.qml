// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../core"

// Compact chamfered badge / choice chip with tabular mono typography.
// Inactive: flintPlate + chalkText; Active: chalkSurface + inkOnChalk + optional amber notch.
Item {
    id: root

    property string text: ""
    property string iconText: ""
    property int iconPixelSize: Theme.px(14)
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
    property int tapDragThreshold: Profile.isTablet ? 20 : 10
    property bool insideFlickable: false

    signal clicked()

    readonly property bool _hasIcon: String(root.iconText || "").length > 0
    readonly property int _iconGap: (root._hasIcon && root.displayText.length > 0) ? 5 : 0
    readonly property real _contentImplicitWidth: root._hasIcon
        ? (badgeIcon.implicitWidth + root._iconGap + badgeText.implicitWidth)
        : badgeText.implicitWidth
    readonly property real _contentImplicitHeight: root._hasIcon
        ? Math.max(badgeIcon.implicitHeight, badgeText.implicitHeight)
        : badgeText.implicitHeight

    implicitWidth: root.maxWidth > 0
        ? Math.min(root.maxWidth, root._contentImplicitWidth + horizontalPadding * 2)
        : (root._contentImplicitWidth + horizontalPadding * 2)
    implicitHeight: Math.max(18, root._contentImplicitHeight + verticalPadding * 2)

    activeFocusOnTab: root.clickable && root.enabled && root.visible
    opacity: root.enabled ? 1.0 : 0.42
    Accessible.role: root.clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.displayText
    Accessible.checkable: root.clickable
    Accessible.checked: root.active
    Accessible.focusable: root.clickable && root.enabled

    Keys.onReturnPressed: function(event) {
        if (root.clickable && root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }
    Keys.onEnterPressed: function(event) {
        if (root.clickable && root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }
    Keys.onSpacePressed: function(event) {
        if (root.clickable && root.enabled) {
            root.clicked();
            event.accepted = true;
        }
    }

    readonly property bool _hoveredDesktop: root.clickable && root.enabled && !Profile.isTablet && hoverHandler.hovered

    readonly property color resolvedFillColor: root.active
        ? root.activeFillColor
        : (root.clickable && root.enabled && tapHandler.pressed
            ? Theme.surfacePress
            : (root._hoveredDesktop ? Theme.surfaceHigh : root.inactiveFillColor))
    readonly property color resolvedTextColor: root.active ? root.activeTextColor : root.inactiveTextColor
    readonly property string displayText: root.uppercase ? String(root.text || "").toUpperCase() : String(root.text || "")

    ChamferSurface {
        id: plate
        anchors.fill: parent
        y: (root.clickable && tapHandler.pressed) ? 1 : 0
        clip: true
        chamferTL: root.chamferTL
        chamferTR: root.chamferTR
        chamferBL: root.chamferBL
        chamferBR: root.chamferBR
        chamferSize: root.chamferSize
        fillColor: root.resolvedFillColor
        borderColor: root.activeFocus
            ? Theme.focusRing
            : (root._hoveredDesktop && !root.active ? Theme.chalkSurface : root.borderColor)
        borderWidth: root.activeFocus ? 2 : Theme.borderWidth
        cornerNotch: root.active && root.showCornerNotch && root.chamferTR
        sparkColor: Theme.sparkAmber

        Behavior on y {
            NumberAnimation {
                duration: Theme.snapFastMs
                easing.type: Easing.OutCubic
            }
        }

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: root._iconGap

            Text {
                id: badgeIcon
                objectName: "inlayBadgeIcon"
                visible: root._hasIcon
                anchors.verticalCenter: parent.verticalCenter
                text: root.iconText
                color: root.resolvedTextColor
                font.family: Theme.fontMono
                font.pixelSize: Math.round(root.iconPixelSize)
            }

            Text {
                id: badgeText
                objectName: "inlayBadgeText"
                anchors.verticalCenter: parent.verticalCenter
                width: {
                    const bound = root.maxWidth > 0
                        ? (plate.width > 0 ? Math.min(plate.width, root.maxWidth) : root.maxWidth)
                        : plate.width;
                    const iconReserve = root._hasIcon ? (badgeIcon.implicitWidth + root._iconGap) : 0;
                    return bound > 0
                        ? Math.min(implicitWidth, Math.max(0, bound - root.horizontalPadding * 2 - iconReserve))
                        : implicitWidth;
                }
                horizontalAlignment: Text.AlignHCenter
                elide: (plate.width > 0 || root.maxWidth > 0) ? Text.ElideRight : Text.ElideNone
                text: root.displayText
                color: root.resolvedTextColor
                font.family: root.uppercase ? Theme.fontMono : Theme.fontSans
                font.pixelSize: Math.round(root.fontPixelSize)
                font.weight: Font.DemiBold
                font.letterSpacing: root.uppercase ? 0.8 : 0.2
                font.features: ({ "tnum": 1 })
            }
        }
    }

    HoverHandler {
        id: hoverHandler
        enabled: root.clickable && !Profile.isTablet
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
    }

    TapHandler {
        id: tapHandler
        enabled: root.clickable && root.enabled
        gesturePolicy: root.insideFlickable ? TapHandler.DragThreshold : TapHandler.ReleaseWithinBounds
        dragThreshold: root.tapDragThreshold
        onTapped: root.clicked()
    }
}
