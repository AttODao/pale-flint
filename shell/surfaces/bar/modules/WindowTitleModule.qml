import QtQuick
import "../../../core"
import "../../../compositor"
import "../../../components"

// RecessedWell showing monochrome glyph + APP // context, cleanly elided.
Item {
    id: root

    property var bar: null
    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string rawClass: activeWin
        ? String(activeWin.className || activeWin.appId || "").replace(/\.desktop$/i, "").trim()
        : ""
    readonly property string rawTitle: activeWin ? String(activeWin.title || "").trim() : ""
    readonly property string appLabel: rawClass.length > 0 ? rawClass.toUpperCase() : ""
    readonly property string titleText: {
        if (appLabel.length > 0 && rawTitle.length > 0 && rawTitle.toUpperCase() !== appLabel) {
            return appLabel + " // " + rawTitle;
        }
        return rawTitle.length > 0 ? rawTitle : appLabel;
    }
    readonly property bool hideOnTabletHome: Profile.isTabletFullscreen && !!(bar && bar.isHomeVisible)
    readonly property bool hideForMultitaskPill: Profile.isTabletFullscreen && !!(bar && bar.useTabletSlimBar && !bar.isHomeVisible)
    readonly property bool moduleVisible: !hideOnTabletHome && !hideForMultitaskPill && titleText.length > 0
    readonly property real maxTitleWidth: Profile.isTabletFullscreen
        ? ((bar && bar.width > 0) ? Math.min(300, bar.width * 0.34) : 240)
        : (Profile.isTabletWindowed ? 220 : 280)

    implicitWidth: Math.min(maxTitleWidth, titleContent.implicitWidth + 16)
    implicitHeight: Profile.isTabletWindowed ? 28 : 22
    width: implicitWidth
    height: implicitHeight

    RecessedWell {
        anchors.fill: parent

        Row {
            id: titleContent
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰖯"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: 11
            }

            Text {
                id: titleLabel
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, titleContent.width - 20)
                text: root.titleText
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Profile.isTablet ? 11 : Theme.px(10)
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: Profile.isTabletFullscreen ? Text.AlignHCenter : Text.AlignLeft
            }
        }
    }
}
