import QtQuick
import "../../../core"
import "../../../core/SysmonModel.js" as SysmonModel

Rectangle {
    id: root

    property var bar: null
    readonly property var sysmonService: bar ? bar.sysmonService : null
    readonly property var cfg: (Config.bar && Config.bar.sysmon) ? Config.bar.sysmon : ({})
    readonly property string pillText: sysmonService
        ? SysmonModel.formatCompactPill(
            {
                cpuPercent: sysmonService.cpuPercent,
                memPercent: sysmonService.memPercent,
                tempCelsius: sysmonService.tempCelsius
            },
            {
                showCpu: cfg.showCpu !== false,
                showMemory: cfg.showMemory !== false,
                showTemp: cfg.showTemp !== false
            }
        )
        : ""
    readonly property bool highLoad: !!(sysmonService && (
        (cfg.showCpu !== false && sysmonService.cpuPercent >= 85)
        || (cfg.showMemory !== false && sysmonService.memPercent >= 85)
        || (cfg.showTemp !== false && sysmonService.tempCelsius >= 85)
    ))
    readonly property bool moduleVisible: sysmonService !== null && pillText.length > 0

    implicitWidth: sysmonLbl.implicitWidth + 16
    implicitHeight: 24
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusPill
    color: sysmonTap.pressed
        ? Theme.surfacePress
        : (sysmonHover.hovered ? Theme.surfaceHigh : Theme.surfaceTonal)
    border.width: 1
    border.color: highLoad
        ? Theme.accent
        : (sysmonHover.hovered ? Theme.hairlineTop : Theme.hairline)

    Text {
        id: sysmonLbl
        anchors.centerIn: parent
        text: root.pillText
        color: root.highLoad ? "#D97706" : Theme.ink
        font.family: Theme.fontMono
        font.pixelSize: Theme.px(11)
        font.weight: Font.Medium
    }

    HoverHandler {
        id: sysmonHover
        enabled: !Profile.isTablet
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: sysmonTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (root.bar) root.bar.systemTabRequested()
    }
}
