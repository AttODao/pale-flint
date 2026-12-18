import QtQuick
import "../core"

// 56px full-pill Quick Settings toggle tile.
// OFF = surfaceTonal, ON = #211E55 accent, optional chevron popup trigger.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconText: ""
    property bool checked: false
    property bool hasExpand: false

    signal toggled(bool nextChecked)
    signal expandClicked()

    implicitWidth: 180
    implicitHeight: 56
    radius: Math.round(height / 2)

    color: {
        if (checked) {
            return mainArea.pressed ? Theme.accentHover : Theme.accent;
        }
        return mainArea.pressed ? Theme.surfacePress : Theme.surfaceTonal;
    }
    border.width: 1
    border.color: Theme.hairline

    Row {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: root.hasExpand ? 8 : 16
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
            width: Math.max(40, parent.width - (root.hasExpand ? 86 : 36))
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

    MouseArea {
        id: mainArea
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: root.hasExpand ? expandArea.left : parent.right
        onClicked: {
            root.checked = !root.checked;
            root.toggled(root.checked);
        }
    }

    Item {
        id: expandArea
        visible: root.hasExpand
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 44

        Text {
            anchors.centerIn: parent
            text: "›"
            color: root.checked ? Theme.accentFg : Theme.inkMuted
            font.family: Theme.fontSans
            font.pixelSize: 18
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.expandClicked()
        }
    }
}
