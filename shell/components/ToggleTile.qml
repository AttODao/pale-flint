import QtQuick
import "../core"

// 56px full-pill Quick Settings toggle tile.
// OFF = surfaceTonal, ON = #211E55 accent, optional chevron popup trigger.
// Uses Qt6 TapHandler (ReleaseWithinBounds) + desktop-only HoverHandler.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconText: ""
    property bool checked: false
    property bool autoToggle: true
    property bool hasExpand: false

    signal toggled(bool nextChecked)
    signal expandClicked()

    implicitWidth: 180
    implicitHeight: 56
    radius: Math.round(height / 2)

    color: {
        if (checked) {
            return (mainTap.pressed || (!Profile.isTablet && mainHover.hovered))
                ? Theme.accentHover
                : Theme.accent;
        }
        return mainTap.pressed ? Theme.surfacePress : Theme.surfaceTonal;
    }
    border.width: 1
    border.color: Theme.hairline

    Row {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: root.hasExpand ? (Profile.isTablet ? 52 : 48) : 16
        spacing: 12

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.iconText
            color: root.checked ? Theme.accentFg : Theme.ink
            font.family: Theme.fontMono
            font.pixelSize: 18
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, parent.width - 36)
            spacing: 1

            Text {
                width: parent.width
                text: root.title
                color: root.checked ? Theme.accentFg : Theme.inkHi
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                visible: root.subtitle.length > 0
                width: parent.width
                text: root.subtitle
                color: root.checked ? Theme.accentFg : Theme.inkMuted
                opacity: root.checked ? 0.82 : 1.0
                font.family: Theme.fontSans
                font.pixelSize: 11
                elide: Text.ElideRight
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
        }

        TapHandler {
            id: mainTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                const next = !root.checked;
                if (root.autoToggle) {
                    root.checked = next;
                }
                root.toggled(next);
            }
        }
    }

    Rectangle {
        id: expandArea
        objectName: "toggleTileExpand"
        visible: root.hasExpand
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Profile.isTablet ? 48 : 44
        topRightRadius: root.radius
        bottomRightRadius: root.radius
        color: expandTap.pressed
            ? (root.checked ? Theme.accentHover : Theme.surfacePress)
            : ((!Profile.isTablet && expandHover.hovered)
                ? Qt.rgba(Theme.inkHi.r, Theme.inkHi.g, Theme.inkHi.b, 0.08)
                : "transparent")

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Math.round(parent.height * 0.52)
            color: root.checked
                ? Qt.rgba(Theme.accentFg.r, Theme.accentFg.g, Theme.accentFg.b, 0.24)
                : Theme.hairline
        }

        Text {
            anchors.centerIn: parent
            text: "›"
            color: root.checked ? Theme.accentFg : Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 18
        }

        HoverHandler {
            id: expandHover
            enabled: !Profile.isTablet
        }

        TapHandler {
            id: expandTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.expandClicked()
        }
    }
}
