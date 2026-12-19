pragma ComponentBehavior: Bound

import QtQuick
import "../core"
import "../compositor"
import "../components"
import "../core/HomeLayoutModel.js" as HomeLayoutModel
import "../core/DateFormat.js" as DateFormat

// Inner content of Tablet HomeScreen, decoupled from PanelWindow/WlrLayershell so
// qmltestrunner can verify fade/zoom hiding behind fullscreen apps and Qt6 QVariantList handling.
Item {
    id: root

    property var appRegistry: null
    property var mprisService: null
    property var powerService: null
    property var notificationService: null
    property var calendarEvents: []
    property bool isHomeVisible: true
    property bool tailscaleConnected: false
    property string weatherSummary: ""
    property int attosJobsRunning: 0

    property int currentPage: 0
    property var activeFolder: null
    property real _dragStartX: 0

    signal calendarRequested()
    signal notificationsRequested()
    signal attosJobsRequested()
    signal appLaunched(string appId)

    readonly property bool isPortrait: Profile.isPortrait || (height > width && width > 0)
    readonly property bool showAndroidBadge: !Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false

    readonly property var metrics: HomeLayoutModel.layoutMetrics(
        width > 0 ? width : (isPortrait ? 1068 : 1600),
        height > 0 ? height : (isPortrait ? 1600 : 1068),
        isPortrait,
        Profile.navBarHeight,
        (Config.tablet && Config.tablet.homeGrid) ? Config.tablet.homeGrid : null
    )

    function _toList(val) {
        if (!val || typeof val === "string" || typeof val.length !== "number") return [];
        const out = [];
        for (let i = 0; i < val.length; i++) out.push(val[i]);
        return out;
    }

    readonly property var configuredWidgets: {
        const list = Config.tablet ? _toList(Config.tablet.homeWidgets) : [];
        return list.length > 0 ? list : HomeLayoutModel.DEFAULT_WIDGETS;
    }

    readonly property var widgetPlan: HomeLayoutModel.widgetLayout(
        configuredWidgets,
        metrics.contentWidth,
        isPortrait
    )

    readonly property var persistedFolders: (Config.stateData && Config.stateData.home)
        ? _toList(Config.stateData.home.folders)
        : []

    readonly property var allEntries: HomeLayoutModel.buildHomeEntries(
        appRegistry ? appRegistry.apps : [],
        persistedFolders
    )

    readonly property var pages: HomeLayoutModel.paginateEntries(allEntries, metrics.appsPerPage)

    readonly property var currentEntries: {
        const idx = Math.max(0, Math.min(currentPage, pages.length - 1));
        return pages[idx] || [];
    }

    onPagesChanged: {
        if (currentPage >= pages.length) {
            currentPage = Math.max(0, pages.length - 1);
        }
    }

    onIsHomeVisibleChanged: {
        if (!isHomeVisible) {
            activeFolder = null;
        } else {
            const now = new Date();
            clockTime = DateFormat.formatTime(now);
            clockDate = DateFormat.formatJaDate(now);
        }
    }

    property string clockTime: DateFormat.formatTime(new Date())
    property string clockDate: DateFormat.formatJaDate(new Date())

    Timer {
        interval: 15000
        repeat: true
        running: root.visible && root.isHomeVisible
        onTriggered: {
            const now = new Date();
            root.clockTime = DateFormat.formatTime(now);
            root.clockDate = DateFormat.formatJaDate(now);
        }
    }

    function openFolder(folderEntry) {
        activeFolder = HomeLayoutModel.expandFolder(folderEntry);
    }

    function closeFolder() {
        activeFolder = null;
    }

    function nextPage() {
        if (currentPage < pages.length - 1) currentPage++;
    }

    function prevPage() {
        if (currentPage > 0) currentPage--;
    }

    function _launch(appEntry) {
        if (!appEntry) return;
        const target = appEntry.app || appEntry;
        if (appRegistry) {
            appRegistry.launchApp(target);
        } else if (target.id) {
            CompositorAdapter.execApp(target.execString || target.id);
        }
        closeFolder();
        appLaunched(String(target.id || ""));
    }

    // Main content container strictly inset from StatusBar, Dock, and 52px NavBar.
    Item {
        id: homeWrap
        objectName: "homeWrap"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: root.metrics.topMargin
        anchors.bottomMargin: root.metrics.bottomMargin
        anchors.leftMargin: root.metrics.sideMargin
        anchors.rightMargin: root.metrics.sideMargin
        opacity: root.isHomeVisible ? 1.0 : 0.0
        scale: root.isHomeVisible ? 1.0 : 0.96
        enabled: root.isHomeVisible

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : 180
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : 200
                easing.type: Easing.OutCubic
            }
        }

        // ==================== WIDGET ROW ====================
        Item {
            id: widgetArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.widgetPlan.totalHeight

            Repeater {
                model: root.widgetPlan.items

                delegate: Item {
                    id: wSlot
                    required property var modelData

                    x: wSlot.modelData.x
                    y: wSlot.modelData.y
                    width: wSlot.modelData.width
                    height: wSlot.modelData.height

                    // Hero Clock / Date / Tailscale / Battery card (#211E55)
                    Rectangle {
                        visible: wSlot.modelData.id === "clock"
                        anchors.fill: parent
                        radius: 24
                        color: Theme.accent

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.calendarRequested()
                        }

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 22
                            anchors.rightMargin: 22
                            anchors.topMargin: 18
                            anchors.bottomMargin: 18

                            Column {
                                id: clockLeftCol
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(120, parent.width - clockRightCol.width - 14)
                                spacing: 4

                                Text {
                                    text: root.clockTime
                                    color: Theme.accentFg
                                    font.family: Theme.fontSans
                                    font.pixelSize: 52
                                    font.weight: Font.Light
                                }

                                Text {
                                    width: parent.width
                                    text: root.clockDate
                                    color: Theme.accentFg
                                    opacity: 0.82
                                    font.family: Theme.fontSans
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            Column {
                                id: clockRightCol
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(136, Math.floor(parent.width * 0.42))
                                spacing: 8

                                Text {
                                    visible: root.weatherSummary.length > 0
                                    anchors.right: parent.right
                                    width: parent.width
                                    horizontalAlignment: Text.AlignRight
                                    text: root.weatherSummary
                                    color: Theme.accentFg
                                    opacity: 0.85
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Row {
                                    anchors.right: parent.right
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 7
                                        height: 7
                                        radius: 4
                                        color: root.tailscaleConnected ? Theme.accentFg : Theme.inkFaint
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Tailscale"
                                        color: Theme.accentFg
                                        opacity: 0.82
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    spacing: 5
                                    visible: !!(root.powerService && root.powerService.hasBattery)

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.powerService ? root.powerService.batteryIcon : "󰁹"
                                        color: Theme.accentFg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 14
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.powerService ? (Math.round(root.powerService.percentage) + "%") : ""
                                        color: Theme.accentFg
                                        opacity: 0.88
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                }

                                // Compact peripheral battery chips (up to 2, only when peripherals exist)
                                Row {
                                    visible: !!(root.powerService && root.powerService.hasPeripheralBatteries)
                                    anchors.right: parent.right
                                    spacing: 5

                                    Repeater {
                                        model: (root.powerService && root.powerService.peripheralBatteries)
                                            ? root._toList(root.powerService.peripheralBatteries).slice(0, 2)
                                            : []

                                        delegate: Rectangle {
                                            id: homePeriphChip
                                            required property var modelData
                                            width: homePeriphRow.implicitWidth + 12
                                            height: 22
                                            radius: 11
                                            color: homePeriphChip.modelData.low
                                                ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
                                                : Qt.rgba(1, 1, 1, 0.14)
                                            border.width: 1
                                            border.color: homePeriphChip.modelData.low
                                                ? Theme.danger
                                                : Qt.rgba(1, 1, 1, 0.18)

                                            Row {
                                                id: homePeriphRow
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(homePeriphChip.modelData.iconText || "󰂯")
                                                    color: Theme.accentFg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(homePeriphChip.modelData.percentage) + "%"
                                                    color: Theme.accentFg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Calendar Agenda card (Radicale AttODao, wired in Wave 5)
                    Surface {
                        visible: wSlot.modelData.id === "calendar"
                        anchors.fill: parent
                        radius: 24
                        elevation: "panel"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.calendarRequested()
                        }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 12

                            Item {
                                width: parent.width
                                height: 18

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "AttODao"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰃭"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 9

                                Repeater {
                                    model: root._toList(root.calendarEvents).slice(0, 3)

                                    delegate: Row {
                                        id: agRow
                                        required property var modelData
                                        width: parent.width
                                        spacing: 10

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 6
                                            height: 6
                                            radius: 3
                                            color: Theme.isLight ? Theme.accent : Theme.inkHi
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 42
                                            text: String(agRow.modelData.time || "")
                                            color: Theme.inkMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(40, parent.width - 68)
                                            text: String(agRow.modelData.title || "")
                                            color: Theme.ink
                                            font.family: Theme.fontSans
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Text {
                                    visible: root._toList(root.calendarEvents).length === 0
                                    text: "No upcoming events"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }

                    // MPRIS Media Player card (vertical in landscape, compact horizontal spanning 2 cols in portrait)
                    Surface {
                        visible: wSlot.modelData.id === "mpris"
                        anchors.fill: parent
                        radius: 24
                        elevation: "panel"

                        readonly property bool compact: !!wSlot.modelData.compactHorizontal

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.notificationsRequested()
                        }

                        // Compact horizontal portrait layout
                        Item {
                            visible: parent.compact
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18

                            Row {
                                anchors.left: parent.left
                                anchors.right: compactCtrls.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14

                                Rectangle {
                                    width: 52
                                    height: 52
                                    radius: 14
                                    color: Theme.accent
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        source: (root.mprisService && root.mprisService.trackArtUrl) ? root.mprisService.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source.toString().length > 0
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                        text: "󰎈"
                                        color: Theme.accentFg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 22
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 66)
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackTitle || "Now Playing")
                                            : "Media"
                                        color: Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                            : "Not playing"
                                        color: Theme.inkMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Row {
                                id: compactCtrls
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                IconButton {
                                    iconText: "󰒮"
                                    variant: "tonal"
                                    buttonSize: 40
                                    accessibleLabel: "Previous track"
                                    onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                }

                                IconButton {
                                    iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                    variant: "accent"
                                    buttonSize: 40
                                    accessibleLabel: "Play or pause"
                                    onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                }

                                IconButton {
                                    iconText: "󰒭"
                                    variant: "tonal"
                                    buttonSize: 40
                                    accessibleLabel: "Next track"
                                    onClicked: { if (root.mprisService) root.mprisService.next(); }
                                }
                            }
                        }

                        // Standard landscape vertical layout
                        Column {
                            visible: !parent.compact
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 10

                            Item {
                                width: parent.width
                                height: 16

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (root.mprisService && root.mprisService.activePlayer && root.mprisService.activePlayer.identity)
                                        ? String(root.mprisService.activePlayer.identity)
                                        : "Media"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰎈"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 14
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    width: 48
                                    height: 48
                                    radius: 13
                                    color: Theme.accent
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        source: (root.mprisService && root.mprisService.trackArtUrl) ? root.mprisService.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source.toString().length > 0
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(root.mprisService && root.mprisService.trackArtUrl)
                                        text: "󰎈"
                                        color: Theme.accentFg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 20
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 60)
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackTitle || "Now Playing")
                                            : "Not playing"
                                        color: Theme.inkHi
                                        font.family: Theme.fontSans
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: (root.mprisService && root.mprisService.hasPlayer)
                                            ? (root.mprisService.trackArtist || root.mprisService.trackAlbum || "")
                                            : ""
                                        color: Theme.inkMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Row {
                                spacing: 6

                                IconButton {
                                    iconText: "󰒮"
                                    variant: "tonal"
                                    buttonSize: 38
                                    accessibleLabel: "Previous track"
                                    onClicked: { if (root.mprisService) root.mprisService.previous(); }
                                }

                                IconButton {
                                    iconText: (root.mprisService && root.mprisService.isPlaying) ? "󰏤" : "󰐊"
                                    variant: "accent"
                                    buttonSize: 38
                                    accessibleLabel: "Play or pause"
                                    onClicked: { if (root.mprisService) root.mprisService.togglePlaying(); }
                                }

                                IconButton {
                                    iconText: "󰒭"
                                    variant: "tonal"
                                    buttonSize: 38
                                    accessibleLabel: "Next track"
                                    onClicked: { if (root.mprisService) root.mprisService.next(); }
                                }
                            }
                        }
                    }

                    // Optional attos-jobs widget
                    Surface {
                        visible: wSlot.modelData.id === "attos-jobs"
                        anchors.fill: parent
                        radius: 24
                        elevation: "panel"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.attosJobsRequested()
                        }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 8

                            Text {
                                text: "attos-jobs"
                                color: Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: root.attosJobsRunning > 0
                                    ? (root.attosJobsRunning + " active")
                                    : "Idle"
                                color: Theme.inkHi
                                font.family: Theme.fontSans
                                font.pixelSize: 20
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }

        // ==================== PAGED APP GRID + FOLDERS ====================
        Item {
            id: gridContainer
            anchors.top: widgetArea.bottom
            anchors.topMargin: root.metrics.sectionGap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: pageDots.top
            anchors.bottomMargin: 12
            clip: true

            DragHandler {
                id: pageSwipe
                target: null
                yAxis.enabled: false
                onActiveChanged: {
                    if (active) {
                        root._dragStartX = centroid.position.x;
                    } else {
                        const dx = centroid.position.x - root._dragStartX;
                        if (dx < -64) root.nextPage();
                        else if (dx > 64) root.prevPage();
                    }
                }
            }

            Grid {
                id: appGrid
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                columns: root.metrics.appColumns
                columnSpacing: root.metrics.appColGap
                rowSpacing: root.metrics.appRowGap

                readonly property real cellWidth: Math.max(
                    72,
                    Math.floor((width - (columns - 1) * columnSpacing) / Math.max(1, columns))
                )

                Repeater {
                    model: root.currentEntries

                    delegate: Item {
                        id: tile
                        required property var modelData
                        width: appGrid.cellWidth
                        height: root.metrics.appRowHeight

                        Column {
                            anchors.centerIn: parent
                            spacing: 8

                            // Folder squircle preview (2x2 mini dots)
                            Rectangle {
                                visible: !!tile.modelData.isFolder
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 60
                                height: 60
                                radius: 16
                                color: Theme.surfaceTonal
                                border.width: 1
                                border.color: Theme.hairline

                                Grid {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    columns: 2
                                    rows: 2
                                    spacing: 5

                                    Repeater {
                                        model: 4
                                        delegate: Rectangle {
                                            required property int index
                                            width: 17
                                            height: 17
                                            radius: 5
                                            color: index === 0 ? Theme.accent : Theme.inkFaint
                                            opacity: (tile.modelData.apps && index < tile.modelData.apps.length) ? 0.9 : 0.35
                                        }
                                    }
                                }
                            }

                            // Standard Linux or Droidloom Android app squircle
                            AppIcon {
                                visible: !tile.modelData.isFolder
                                anchors.horizontalCenter: parent.horizontalCenter
                                appId: String(tile.modelData.id || "")
                                label: String(tile.modelData.name || "")
                                iconSource: String(tile.modelData.iconSource || "")
                                iconSize: 60
                                isAndroid: root.showAndroidBadge && !!tile.modelData.isAndroid
                                badgeCount: root.notificationService
                                    ? root.notificationService.badgeCountFor(String(tile.modelData.id || ""))
                                    : 0
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.max(72, tile.width - 8)
                                horizontalAlignment: Text.AlignHCenter
                                text: String(tile.modelData.name || "")
                                color: Theme.ink
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (tile.modelData.isFolder) {
                                    root.openFolder(tile.modelData);
                                } else {
                                    root._launch(tile.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== PAGE INDICATOR DOTS ====================
        Row {
            id: pageDots
            objectName: "homePageDots"
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 7
            height: 10
            opacity: root.isHomeVisible ? 1.0 : 0.0
            enabled: root.isHomeVisible

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.reducedMotion ? 0 : 180
                    easing.type: Easing.OutCubic
                }
            }

            Repeater {
                model: root.pages.length
                delegate: Rectangle {
                    id: dotItem
                    required property int index
                    width: dotItem.index === root.currentPage ? 20 : 6
                    height: 6
                    radius: 3
                    color: dotItem.index === root.currentPage
                        ? (Theme.isLight ? Theme.accent : Theme.inkHi)
                        : Theme.inkFaint

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: root.currentPage = dotItem.index
                    }
                }
            }
        }
    }

    // ==================== FOLDER POPUP OVERLAY ====================
    PopupScrim {
        anchors.fill: parent
        active: root.isHomeVisible && root.activeFolder !== null
        onDismissed: root.closeFolder()
    }

    Surface {
        id: folderPopup
        objectName: "homeFolderPopup"
        opacity: (root.isHomeVisible && root.activeFolder !== null) ? 1.0 : 0.0
        visible: opacity > 0.01
        enabled: root.isHomeVisible && root.activeFolder !== null
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 360)
        height: folderCol.implicitHeight + 44
        radius: 26
        elevation: "panel"

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : 180
                easing.type: Easing.OutCubic
            }
        }

        Column {
            id: folderCol
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            Item {
                width: parent.width
                height: 36

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.activeFolder ? String(root.activeFolder.name || "Folder") : ""
                    color: Theme.inkHi
                    font.family: Theme.fontSans
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰅖"
                    variant: "tonal"
                    buttonSize: 36
                    accessibleLabel: "Close folder"
                    onClicked: root.closeFolder()
                }
            }

            Grid {
                width: parent.width
                columns: root.activeFolder ? Math.max(2, root.activeFolder.columns) : 3
                columnSpacing: 16
                rowSpacing: 14

                Repeater {
                    model: root.activeFolder ? root.activeFolder.apps : []
                    delegate: Item {
                        id: fTile
                        required property var modelData
                        width: 92
                        height: 92

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            AppIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                appId: String(fTile.modelData.id || "")
                                label: String(fTile.modelData.name || "")
                                iconSource: String(fTile.modelData.iconSource || "")
                                iconSize: 54
                                isAndroid: root.showAndroidBadge && !!fTile.modelData.isAndroid
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 88
                                horizontalAlignment: Text.AlignHCenter
                                text: String(fTile.modelData.name || "")
                                color: Theme.ink
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root._launch(fTile.modelData)
                        }
                    }
                }
            }
        }
    }
}
