pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Architectural Mineral v2 left sidebar / compact icon rail for Files.
// Sections: PLACES, CLOUD (OpenCloud), NETWORK (SFTP/SMB/WebDAV), STORAGE, pinned bottom Trash.
Rectangle {
    id: root

    property var service: null
    property bool compactRail: false
    property var ui: FilesAppModel.uiMetrics(false)

    signal locationSelected(string uri)
    signal connectRequested()
    signal ejectRequested(string deviceOrMount)
    signal removeBookmarkRequested(string bookmarkId)

    readonly property color _steelBlue: "#8FB1D4"
    readonly property color _steelDim: "#33485E"
    readonly property color _safeChalk: "#9EC4A6"
    readonly property color _safeDim: "#2E4635"

    readonly property string _currentUri: root.service ? String(root.service.currentUri || "") : ""
    readonly property var _places: root.service ? ListUtil.toArray(root.service.places) : []
    readonly property var _bookmarks: root.service ? ListUtil.toArray(root.service.bookmarks) : []
    readonly property var _mounts: root.service ? ListUtil.toArray(root.service.mounts) : []
    readonly property var _trash: (root.service && root.service.trashSummary)
        ? root.service.trashSummary
        : ({ uri: "trash:///", count: 0, bytes: 0 })
    readonly property var _ocAccount: (root.service && root.service.opencloudAccount)
        ? root.service.opencloudAccount
        : ({ configured: false, online: false, serverUrl: "", quotaUsedBytes: 0, quotaTotalBytes: 0 })
    readonly property bool _syncRunning: !!(root.service && root.service.syncDaemonRunning)

    color: Theme.flintWell
    clip: true

    function _placeIcon(placeId) {
        const id = String(placeId || "").toLowerCase();
        if (id === "home") return "\uf015";
        if (id === "downloads") return "\uf019";
        if (id === "documents") return "\uf15c";
        if (id === "pictures") return "\uf03e";
        if (id === "videos") return "\uf03d";
        if (id === "workspace") return "\uf121";
        if (id === "droidloom" || id === "android") return "\uf17b";
        return "\uf07b";
    }

    function _isActive(uri) {
        const a = String(uri || "").replace(/\/+$/, "");
        const b = String(root._currentUri || "").replace(/\/+$/, "");
        return a.length > 0 && a === b;
    }

    // Right hairline border
    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 1
        color: Theme.hairlineOuter
        z: 2
    }

    // Main scrollable sections
    Flickable {
        id: navFlick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: trashDock.top
        contentWidth: width
        contentHeight: navCol.implicitHeight + 16
        clip: true
        boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

        Column {
            id: navCol
            width: Math.max(0, navFlick.width - 12)
            x: 6
            y: 8
            spacing: 4

            // ---- PLACES ----
            Text {
                visible: !root.compactRail
                width: parent.width
                leftPadding: 6
                topPadding: 2
                bottomPadding: 2
                text: Strings.t("files.sidebar.places", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                elide: Text.ElideRight
            }

            Repeater {
                model: root._places

                delegate: Item {
                    id: placeRow
                    required property var modelData
                    readonly property string itemPath: String((modelData && modelData.path) || "")
                    readonly property string itemName: String((modelData && modelData.name) || "")
                    readonly property bool active: root._isActive(itemPath)

                    width: navCol.width
                    height: root.ui.navRowH

                    ChamferSurface {
                        anchors.fill: parent
                        chamferTL: false
                        chamferTR: placeRow.active
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: placeRow.active ? Theme.chalkSurface : (placeTap.pressed ? Theme.surfacePress : "transparent")
                        borderColor: placeRow.active ? Theme.chalkSurface : "transparent"
                        borderWidth: placeRow.active ? 1 : 0
                        cornerNotch: placeRow.active
                        sparkColor: Theme.sparkAmber
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: root.compactRail ? 0 : 8
                        anchors.rightMargin: root.compactRail ? 0 : 8
                        spacing: 8

                        Text {
                            width: root.compactRail ? parent.width : Math.max(18, root.ui.iconPx + 4)
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: root._placeIcon(placeRow.modelData ? placeRow.modelData.id : "")
                            color: placeRow.active ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.iconPx)
                        }

                        Text {
                            visible: !root.compactRail
                            width: Math.max(0, parent.width - Math.max(18, root.ui.iconPx + 4) - 8)
                            anchors.verticalCenter: parent.verticalCenter
                            text: placeRow.itemName
                            color: placeRow.active ? Theme.inkOnChalk : Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.weight: placeRow.active ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    ForgivingTapHandler {
                        insideFlickable: true
                        id: placeTap
                        dragThreshold: root.ui.tapDragThreshold
                        onActivated: root.locationSelected(placeRow.itemPath)
                    }
                }
            }

            // ---- CLOUD (OPENCLOUD) ----
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            Text {
                visible: !root.compactRail
                width: parent.width
                leftPadding: 6
                topPadding: 4
                bottomPadding: 2
                text: Strings.t("files.sidebar.opencloud", Config.locale)
                color: root._steelBlue
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                elide: Text.ElideRight
            }

            Item {
                id: ocRow
                width: navCol.width
                height: root.compactRail ? root.ui.navRowH : (root.ui.navRowH + 16)
                readonly property bool isOcActive: FilesAppModel.detectScheme(root._currentUri) === "opencloud"
                readonly property real quotaFrac: {
                    const tot = Number(root._ocAccount.quotaTotalBytes) || 0;
                    const used = Number(root._ocAccount.quotaUsedBytes) || 0;
                    return tot > 0 ? Math.max(0, Math.min(1, used / tot)) : 0;
                }

                ChamferSurface {
                    anchors.fill: parent
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: ocRow.isOcActive ? root._steelDim : (ocTap.pressed ? Theme.surfacePress : Theme.flintPlate)
                    borderColor: ocRow.isOcActive ? root._steelBlue : Theme.hairlineOuter
                    borderWidth: 1
                    cornerNotch: ocRow.isOcActive
                    sparkColor: root._steelBlue
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: root.compactRail ? 4 : 6
                    spacing: 4

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: root.compactRail ? parent.width : Math.max(18, root.ui.iconPx + 2)
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: "\uf0c2"
                            color: root._steelBlue
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.iconPx)
                        }

                        Text {
                            visible: !root.compactRail
                            width: Math.max(0, parent.width - Math.max(18, root.ui.iconPx + 2) - (syncChip.visible ? syncChip.implicitWidth + 12 : 6))
                            anchors.verticalCenter: parent.verticalCenter
                            text: "OpenCloud"
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        InlayBadge {
                            id: syncChip
                            visible: !root.compactRail
                            anchors.verticalCenter: parent.verticalCenter
                            text: root._syncRunning ? "SYNC" : "OFF"
                            fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                            horizontalPadding: 5
                            verticalPadding: 2
                            inactiveFillColor: root._syncRunning ? root._safeDim : Theme.flintWell
                            inactiveTextColor: root._syncRunning ? root._safeChalk : Theme.flintTextMuted
                            borderColor: root._syncRunning ? root._safeChalk : Theme.hairlineOuter
                        }
                    }

                    SegmentedMeter {
                        visible: !root.compactRail
                        width: parent.width
                        height: 4
                        segments: 8
                        value: ocRow.quotaFrac
                        fillColor: root._steelBlue
                        emptyColor: Theme.hairlineOuter
                    }
                }

                ForgivingTapHandler {
                    insideFlickable: true
                    id: ocTap
                    dragThreshold: root.ui.tapDragThreshold
                    onActivated: {
                        const host = (root._ocAccount && root._ocAccount.serverUrl)
                            ? String(root._ocAccount.serverUrl).replace(/^https?:\/\//, "").replace(/\/+$/, "")
                            : "cloud.attodao.cc";
                        root.locationSelected("opencloud://" + host + "/personal");
                    }
                }
            }

            // ---- NETWORK ----
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            Item {
                width: navCol.width
                height: Math.max(root.ui.navRowH, root.ui.smallBtnSize + 4)

                Text {
                    visible: !root.compactRail
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.right: addNetBtn.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: Strings.t("files.sidebar.network", Config.locale)
                    color: Theme.flintTextMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.0
                    elide: Text.ElideRight
                }

                InlayBadge {
                    id: addNetBtn
                    objectName: "filesAddNetworkBtn"
                    anchors.right: parent.right
                    anchors.left: root.compactRail ? parent.left : undefined
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.compactRail ? parent.width : root.ui.smallBtnSize
                    height: root.ui.smallBtnSize
                    text: "+"
                    fontPixelSize: Theme.px(root.ui.iconPx)
                    horizontalPadding: 0
                    verticalPadding: 0
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: true
                    onClicked: root.connectRequested()
                }
            }

            Repeater {
                model: root._bookmarks

                delegate: Item {
                    id: bmRow
                    required property var modelData
                    readonly property string bmId: String((modelData && modelData.id) || "")
                    readonly property string bmName: String((modelData && modelData.name) || "")
                    readonly property string bmUri: String((modelData && modelData.uri) || "")
                    readonly property string bmProto: String((modelData && modelData.protocol) || "sftp").toUpperCase()
                    readonly property bool active: root._isActive(bmUri)

                    width: navCol.width
                    height: Math.max(root.ui.navRowH, root.ui.smallBtnSize + 6)

                    ChamferSurface {
                        anchors.fill: parent
                        chamferTL: false
                        chamferTR: bmRow.active
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: bmRow.active ? root._safeDim : (bmTap.pressed ? Theme.surfacePress : "transparent")
                        borderColor: bmRow.active ? root._safeChalk : "transparent"
                        borderWidth: bmRow.active ? 1 : 0
                        cornerNotch: bmRow.active
                        sparkColor: root._safeChalk
                    }

                    // Sibling navigation area (never nested with bmRemoveBtn)
                    Item {
                        id: bmNavArea
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: bmRemoveBtn.visible ? bmRemoveBtn.left : parent.right
                        anchors.rightMargin: bmRemoveBtn.visible ? 4 : 0

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: root.compactRail ? 0 : 8
                            anchors.rightMargin: root.compactRail ? 0 : 4
                            spacing: 6

                            Text {
                                width: root.compactRail ? parent.width : Math.max(18, root.ui.iconPx + 2)
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: "\uf233"
                                color: root._safeChalk
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.iconPx)
                            }

                            Text {
                                visible: !root.compactRail
                                width: Math.max(0, parent.width - Math.max(18, root.ui.iconPx + 2) - protoBadge.implicitWidth - 12)
                                anchors.verticalCenter: parent.verticalCenter
                                text: bmRow.bmName
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                elide: Text.ElideRight
                            }

                            InlayBadge {
                                id: protoBadge
                                visible: !root.compactRail
                                anchors.verticalCenter: parent.verticalCenter
                                text: bmRow.bmProto
                                fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                                horizontalPadding: 4
                                verticalPadding: 1
                                inactiveFillColor: Theme.flintPlate
                                inactiveTextColor: root._safeChalk
                                borderColor: root._safeDim
                            }
                        }

                        ForgivingTapHandler {
                            insideFlickable: true
                            id: bmTap
                            dragThreshold: root.ui.tapDragThreshold
                            onActivated: root.locationSelected(bmRow.bmUri)
                        }
                    }

                    // Sibling bookmark remove button
                    InlayBadge {
                        id: bmRemoveBtn
                        objectName: "filesBookmarkRemoveBtn"
                        visible: !root.compactRail && bmRow.bmId.length > 0
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.ui.smallBtnSize
                        height: root.ui.smallBtnSize
                        text: "×"
                        fontPixelSize: Theme.px(root.ui.bodyPx)
                        horizontalPadding: 0
                        verticalPadding: 0
                        insideFlickable: true
                        tapDragThreshold: root.ui.tapDragThreshold
                        clickable: true
                        onClicked: root.removeBookmarkRequested(bmRow.bmId)
                    }
                }
            }

            // ---- STORAGE ----
            Rectangle {
                visible: root._mounts.length > 0
                width: parent.width
                height: 1
                color: Theme.hairlineInner
            }

            Text {
                visible: !root.compactRail && root._mounts.length > 0
                width: parent.width
                leftPadding: 6
                topPadding: 4
                bottomPadding: 2
                text: Strings.t("files.sidebar.storage", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                elide: Text.ElideRight
            }

            Repeater {
                model: root._mounts

                delegate: Item {
                    id: mntRow
                    required property var modelData
                    readonly property string mntPath: String((modelData && modelData.mountpoint) || "/")
                    readonly property string mntLabel: String((modelData && (modelData.label || modelData.mountpoint)) || "/")
                    readonly property real mntPct: Math.max(0, Math.min(1, (Number(modelData && modelData.percent) || 0) / 100.0))
                    readonly property bool ejectable: !!(modelData && (modelData.ejectable || modelData.removable))

                    width: navCol.width
                    height: root.compactRail ? root.ui.navRowH : Math.max(root.ui.navRowH + 10, root.ui.smallBtnSize + 14)

                    Rectangle {
                        anchors.fill: parent
                        color: mntTap.pressed ? Theme.surfacePress : "transparent"
                    }

                    // Sibling mount navigation area (never nested with ejectBtn)
                    Item {
                        id: mntNavArea
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: ejectBtn.visible ? ejectBtn.left : parent.right
                        anchors.rightMargin: ejectBtn.visible ? 4 : 0

                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: root.compactRail ? 0 : 8
                            anchors.rightMargin: root.compactRail ? 0 : 4
                            anchors.topMargin: 4
                            spacing: 4

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    width: root.compactRail ? parent.width : Math.max(18, root.ui.iconPx + 2)
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "\uf0a0"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.iconPx)
                                }

                                Text {
                                    visible: !root.compactRail
                                    width: Math.max(0, parent.width - Math.max(18, root.ui.iconPx + 2) - 6)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mntRow.mntLabel
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    elide: Text.ElideRight
                                }
                            }

                            SegmentedMeter {
                                visible: !root.compactRail
                                width: parent.width
                                height: 4
                                segments: 8
                                value: mntRow.mntPct
                                low: mntRow.mntPct >= 0.85
                                fillColor: Theme.chalkSurface
                                emptyColor: Theme.hairlineOuter
                            }
                        }

                        ForgivingTapHandler {
                            insideFlickable: true
                            id: mntTap
                            dragThreshold: root.ui.tapDragThreshold
                            onActivated: root.locationSelected(mntRow.mntPath)
                        }
                    }

                    // Sibling eject button
                    InlayBadge {
                        id: ejectBtn
                        objectName: "filesMountEjectBtn"
                        visible: !root.compactRail && mntRow.ejectable
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.ui.smallBtnSize
                        height: root.ui.smallBtnSize
                        text: "⏏"
                        fontPixelSize: Theme.px(root.ui.bodyPx)
                        horizontalPadding: 0
                        verticalPadding: 0
                        insideFlickable: true
                        tapDragThreshold: root.ui.tapDragThreshold
                        clickable: true
                        onClicked: root.ejectRequested(String((mntRow.modelData && (mntRow.modelData.device || mntRow.modelData.mountpoint)) || ""))
                    }
                }
            }
        }
    }

    // ---- PINNED BOTTOM TRASH ----
    Rectangle {
        id: trashDock
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: parent.bottom
        height: root.ui.navRowH + 12
        color: root._isActive("trash:///") ? Theme.dangerFill : Theme.flintPlate

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.hairlineOuter
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: root.compactRail ? 0 : 10
            anchors.rightMargin: root.compactRail ? 0 : 10
            spacing: 6

            Text {
                width: root.compactRail ? parent.width : Math.max(18, root.ui.iconPx + 2)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "\uf1f8"
                color: root._isActive("trash:///") ? Theme.chalkText : Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.iconPx)
            }

            Text {
                visible: !root.compactRail
                width: Math.max(0, parent.width - Math.max(18, root.ui.iconPx + 2) - (trashBadge.visible ? trashBadge.implicitWidth + 12 : 6))
                anchors.verticalCenter: parent.verticalCenter
                text: Strings.t("files.place.trash", Config.locale)
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.bodyPx)
                font.weight: root._isActive("trash:///") ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            InlayBadge {
                id: trashBadge
                visible: !root.compactRail && (Number(root._trash.count) || 0) > 0
                anchors.verticalCenter: parent.verticalCenter
                text: FilesAppModel.formatCompactBytes(Number(root._trash.bytes) || 0)
                fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                horizontalPadding: 5
                verticalPadding: 1
                inactiveFillColor: Theme.flintWell
                inactiveTextColor: Theme.dangerOxide
                borderColor: Theme.dangerFill
            }
        }

        ForgivingTapHandler {
            insideFlickable: true
            dragThreshold: root.ui.tapDragThreshold
            onActivated: root.locationSelected("trash:///")
        }
    }
}
