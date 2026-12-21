pragma ComponentBehavior: Bound

import QtQuick
import "../../core"
import "../../components"

// Architectural Mineral section group card for Settings pages.
Column {
    id: root

    property string title: ""
    property string badgeText: ""
    property bool badgeAmber: false
    property string actionLabel: ""
    property int bodySpacing: 10
    property int bodyPadding: 14

    signal actionClicked()

    default property alias content: contentCol.data

    spacing: 6

    Item {
        visible: root.title.length > 0 || root.badgeText.length > 0 || root.actionLabel.length > 0
        width: parent.width
        implicitHeight: Math.max(
            Profile.isTablet && root.actionLabel.length > 0 ? 48 : 22,
            titleRow.implicitHeight
        )
        height: implicitHeight

        Row {
            id: titleRow
            anchors.left: parent.left
            anchors.right: actionSlot.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.title || "").toUpperCase()
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            InlayBadge {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.badgeText.length > 0
                text: root.badgeText
                active: root.badgeAmber
                showCornerNotch: root.badgeAmber
                chamferSize: Theme.chamferSm
                fontPixelSize: Theme.px(9)
                horizontalPadding: 6
                verticalPadding: 2
                inactiveFillColor: Theme.flintWell
                inactiveTextColor: Theme.flintTextMuted
                activeFillColor: Theme.flintWell
                activeTextColor: Theme.sparkAmber
                borderColor: root.badgeAmber ? Theme.sparkAmber : Theme.hairlineOuter
            }
        }

        Item {
            id: actionSlot
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.actionLabel.length > 0
            implicitWidth: visible ? actionBadge.implicitWidth : 0
            implicitHeight: visible ? (Profile.isTablet ? 48 : actionBadge.implicitHeight) : 0
            width: implicitWidth
            height: implicitHeight

            InlayBadge {
                id: actionBadge
                anchors.centerIn: parent
                text: root.actionLabel
                uppercase: false
                clickable: true
                chamferSize: Theme.chamferSm
                fontPixelSize: Theme.px(10)
                horizontalPadding: 8
                verticalPadding: Profile.isTablet ? 10 : 3
                inactiveFillColor: Theme.flintWell
                inactiveTextColor: Theme.chalkText
                borderColor: Theme.hairlineOuter
                onClicked: root.actionClicked()
            }
        }
    }

    ChamferSurface {
        id: card
        width: parent.width
        implicitHeight: contentCol.implicitHeight + root.bodyPadding * 2
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.bodyPadding
            spacing: root.bodySpacing
        }
    }
}
