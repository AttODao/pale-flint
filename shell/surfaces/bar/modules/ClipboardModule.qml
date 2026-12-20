import QtQuick
import "../../../components"

IconButton {
    id: root

    property var bar: null
    readonly property bool moduleVisible: true

    iconText: "󰅌"
    variant: "ghost"
    buttonSize: 28
    implicitWidth: 28
    implicitHeight: 28
    accessibleLabel: "Clipboard"
    onClicked: if (root.bar) root.bar.clipboardRequested()
}
