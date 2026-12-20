import QtQuick
import "../../../core"
import "../../../compositor"

Item {
    id: root

    property var bar: null
    readonly property string titleText: CompositorAdapter.activeToplevel
        ? String(CompositorAdapter.activeToplevel.title || "")
        : ""
    readonly property bool hideOnTabletHome: Profile.isTabletFullscreen && !!(bar && bar.isHomeVisible)
    readonly property bool hideForMultitaskPill: Profile.isTabletFullscreen && !!(bar && bar.useTabletSlimBar && !bar.isHomeVisible)
    readonly property bool moduleVisible: !hideOnTabletHome && !hideForMultitaskPill && titleText.length > 0
    readonly property real maxTitleWidth: Profile.isTabletFullscreen
        ? ((bar && bar.width > 0) ? bar.width * 0.4 : 240)
        : (Profile.isTabletWindowed ? 240 : 260)

    implicitWidth: Math.min(titleLabel.implicitWidth, maxTitleWidth)
    implicitHeight: titleLabel.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Text {
        id: titleLabel
        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        text: root.titleText
        color: Theme.inkMuted
        font.family: Theme.fontSans
        font.pixelSize: Profile.isTablet ? 13 : Theme.px(12)
        font.weight: Profile.isTablet ? Font.Medium : Font.Normal
        elide: Text.ElideRight
        horizontalAlignment: Profile.isTabletFullscreen ? Text.AlignHCenter : Text.AlignLeft
    }
}
