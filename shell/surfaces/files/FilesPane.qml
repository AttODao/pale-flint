pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Architectural Mineral v2 file listing workspace pane (List & Grid views, contextual banners,
// toggleable inline filter strip, floating contextual selection bar, and status footer).
Item {
    id: root

    property var service: null
    property bool isSecondary: false
    property bool splitMode: false
    property bool isFocusedPane: true
    property var ui: FilesAppModel.uiMetrics(false)
    property bool compactMode: false
    property bool pickerMode: false
    property string pickerFilter: ""

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice

    signal paneFocused()
    signal itemActivated(var item)
    signal itemFocused(var item)
    signal extractRequested(var item)
    signal compressRequested(var sources)
    signal shareRequested(var item)
    signal connectRequested()

    readonly property color _steelBlue: "#8FB1D4"
    readonly property color _steelDim: "#33485E"
    readonly property color _safeChalk: "#9EC4A6"
    readonly property color _safeDim: "#2E4635"

    readonly property string _uri: root.service
        ? String(root.isSecondary ? root.service.secondaryUri : root.service.currentUri)
        : "/"
    readonly property string _scheme: FilesAppModel.detectScheme(root._uri)
    readonly property bool _inArchive: !root.isSecondary && !!(root.service && root.service.inArchive)
    readonly property var _archiveInfo: root.service ? root.service.archiveInfo : null
    readonly property bool _isOpencloud: !root._inArchive && root._scheme === "opencloud"
    readonly property bool _isNetwork: !root._inArchive && (root._scheme === "sftp" || root._scheme === "smb" || root._scheme === "webdav")
    readonly property bool _isTrash: !root._inArchive && root._scheme === "trash"

    readonly property var _rawEntries: root.service
        ? ListUtil.toArray(root.isSecondary ? root.service.secondaryEntries : root.service.entries)
        : []
    readonly property var _visibleEntries: FilesAppModel.filterAndSortEntries(root._rawEntries, {
        query: root.service ? root.service.filterQuery : "",
        kind: root.service ? root.service.filterKind : "all",
        showHidden: root.service ? root.service.showHidden : false,
        sortBy: root.service ? root.service.sortBy : "name",
        sortDir: root.service ? root.service.sortDir : "asc",
        foldersFirst: root.service ? root.service.foldersFirst : true
    })
    readonly property var _nativeEntryModel: root.service
        ? (root.isSecondary ? root.service.secondaryEntryListModel : root.service.entryListModel)
        : null

    function _syncNativeEntryModel() {
        if (root._nativeEntryModel && typeof root._nativeEntryModel.setEntries === "function") {
            root._nativeEntryModel.setEntries(root._visibleEntries);
        }
    }

    on_VisibleEntriesChanged: root._syncNativeEntryModel()
    on_NativeEntryModelChanged: root._syncNativeEntryModel()
    Component.onCompleted: root._syncNativeEntryModel()

    readonly property var _selectedIds: (!root.isSecondary && root.service) ? ListUtil.toArray(root.service.selectedIds) : []
    readonly property var _selSummary: FilesAppModel.summarizeSelection(root._visibleEntries, root._selectedIds)
    readonly property bool _showSelectionBar: !root.pickerMode && !root.isSecondary && (root._selSummary.count > 0 || !!(root.service && root.service.clipboard))
    readonly property string _viewMode: (root.service && root.service.viewMode === "grid") ? "grid" : "list"
    readonly property bool _showFilter: !root.isSecondary && !!(root.service && root.service.showFilter)
    readonly property bool _selectMode: !root.pickerMode && !root.isSecondary && !!(root.service && root.service.selectMode)
    readonly property string _focusedId: (root.service && root.service.focusedItem)
        ? String(root.service.focusedItem.id !== undefined ? root.service.focusedItem.id : (root.service.focusedItem.path || root.service.focusedItem.name || ""))
        : ""

    // Responsive column thresholds to guarantee zero horizontal clipping
    readonly property bool _showExtraCols: root.width >= 580 && !root.compactMode
    readonly property bool _showMidCol: root.width >= 420
    readonly property bool _showSizeCol: root.width >= 280
    readonly property int _sizeColW: root._showSizeCol ? 74 : 0
    readonly property int _midColW: root._showMidCol ? 76 : 0
    readonly property int _extraColW: root._showExtraCols ? 116 : 0

    property bool _confirmEmptyTrash: false

    function _entryId(entry) {
        if (!entry) return "";
        return String(entry.id !== undefined ? entry.id : (entry.path || entry.innerPath || entry.name || ""));
    }

    function _isDirEntry(entry) {
        return !!(entry && (entry.isDir || String(entry.kind || "").toLowerCase() === "folder"));
    }

    function _isPickerEligible(entry) {
        if (!root.pickerMode) return true;
        return FilesAppModel.matchesPickerFilter(entry, root.pickerFilter);
    }

    function _isSelected(entry) {
        const id = _entryId(entry);
        return id.length > 0 && root._selectedIds.indexOf(id) >= 0;
    }

    function _entryIcon(entry) {
        if (!entry) return "\uf15b";
        const kind = String(entry.kind || "").toLowerCase();
        if (root._isDirEntry(entry)) return "\uf07b";
        if (entry.isArchive || kind === "archive" || FilesAppModel.isArchiveName(entry.name)) return "\uf1c6";
        if (kind === "image") return "\uf03e";
        if (kind === "video") return "\uf03d";
        if (kind === "audio") return "\uf001";
        if (kind === "code") return "\uf121";
        if (kind === "doc") return "\uf15c";
        return "\uf15b";
    }

    function _entryIconColor(entry) {
        if (!entry) return Theme.flintTextMuted;
        const kind = String(entry.kind || "").toLowerCase();
        if (root._isDirEntry(entry)) return Theme.chalkSurface;
        if (entry.isArchive || kind === "archive" || FilesAppModel.isArchiveName(entry.name)) return Theme.sparkAmber;
        if (root._isOpencloud) return root._steelBlue;
        return Theme.flintTextMuted;
    }

    clip: true

    // Pane-wide passive focus tap handler (empty folder, headers, footers, margins)
    TapHandler {
        id: paneTap
        objectName: "filesPaneTapHandler"
        gesturePolicy: TapHandler.DragThreshold
        dragThreshold: root.ui.tapDragThreshold
        onTapped: root.paneFocused()
    }

    // Pane Backdrop (recessed well when unfocused in split mode)
    Rectangle {
        id: paneBackdrop
        objectName: "filesPaneBackdrop"
        anchors.fill: parent
        z: -1
        color: (root.splitMode && !root.isFocusedPane) ? Theme.flintWell : Theme.flintBase
    }

    // Top 2px Focus Spark Bar (split mode only)
    Rectangle {
        id: paneFocusBar
        objectName: "filesPaneFocusBar"
        visible: root.splitMode
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? 2 : 0
        z: 11
        color: root.isFocusedPane ? Theme.sparkAmber : Theme.hairlineInner
    }

    // Perimeter Focus Border Overlay (split mode, focused pane only)
    Rectangle {
        id: paneFocusFrame
        objectName: "filesPaneFocusFrame"
        visible: root.splitMode && root.isFocusedPane
        anchors.fill: parent
        z: 10
        color: "transparent"
        border.width: 1
        border.color: Theme.sparkAmber
    }

    // ==================== SPLIT-MODE PANE HEADER STRIP ====================
    Rectangle {
        id: splitPaneHeader
        objectName: "filesSplitPaneHeader"
        visible: root.splitMode
        anchors.top: paneFocusBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? (root.isTabletContext ? 36 : 28) : 0
        color: root.isFocusedPane ? Theme.flintPlate : Theme.flintWell
        clip: true

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: 3
            color: root.isFocusedPane ? Theme.sparkAmber : Theme.hairlineOuter
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            InlayBadge {
                id: splitPaneBadge
                objectName: "filesSplitPaneBadge"
                anchors.verticalCenter: parent.verticalCenter
                text: root.isFocusedPane
                    ? Strings.t("files.split.active", Config.locale)
                    : (root.isSecondary
                        ? Strings.t("files.split.rightPane", Config.locale)
                        : Strings.t("files.split.leftPane", Config.locale))
                uppercase: false
                active: root.isFocusedPane
                activeFillColor: Theme.sparkAmber
                activeTextColor: Theme.inkOnChalk
                inactiveFillColor: Theme.flintBase
                inactiveTextColor: Theme.flintTextMuted
                borderColor: root.isFocusedPane ? Theme.sparkAmber : Theme.hairlineOuter
                showCornerNotch: false
                fontPixelSize: Theme.px(root.ui.captionPx)
                horizontalPadding: 6
                verticalPadding: 2
                clickable: false
            }

            Text {
                id: splitPanePathLabel
                objectName: "filesSplitPanePathLabel"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(24, parent.width - splitPaneBadge.width - 8)
                text: root._uri
                color: root.isFocusedPane ? Theme.chalkText : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: root.isFocusedPane ? Font.DemiBold : Font.Normal
                elide: Text.ElideMiddle
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: root.isFocusedPane ? Theme.hairlineOuter : Theme.hairlineInner
        }
    }

    // ==================== CONTEXTUAL TOP BANNERS ====================
    Column {
        id: topBanners
        anchors.top: root.splitMode ? splitPaneHeader.bottom : parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        // 1. Archive Virtual Banner (amber left bar)
        Rectangle {
            visible: root._inArchive
            width: parent.width
            height: arcBannerFlow.implicitHeight + 14
            color: Theme.flintPlate
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 3
                color: Theme.sparkAmber
            }

            Flow {
                id: arcBannerFlow
                x: 11
                y: 7
                width: Math.max(0, parent.width - 18)
                spacing: 8

                InlayBadge {
                    text: String((root._archiveInfo && root._archiveInfo.format) || "ARCHIVE").toUpperCase()
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    inactiveFillColor: Theme.sparkDim
                    inactiveTextColor: Theme.sparkAmber
                    borderColor: Theme.sparkAmber
                }

                Text {
                    width: Math.min(implicitWidth, arcBannerFlow.width - 10)
                    text: {
                        const info = root._archiveInfo || {};
                        return String(info.name || "archive")
                            + " · " + (Number(info.entryCount) || 0)
                            + " · " + FilesAppModel.formatRatio(Number(info.ratioPercent) || 0);
                    }
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.monoSmallPx)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                InlayBadge {
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.archive.extractAll", Config.locale)
                    uppercase: false
                    active: true
                    activeFillColor: Theme.sparkAmber
                    activeTextColor: Theme.inkOnChalk
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        root.paneFocused();
                        root.extractRequested(root._archiveInfo);
                    }
                }

                InlayBadge {
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.archive.exit", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        root.paneFocused();
                        if (root.service) root.service.exitArchive();
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineOuter
            }
        }

        // 2. OpenCloud Banner + Spaces Strip (steel-blue left bar)
        Rectangle {
            visible: root._isOpencloud
            width: parent.width
            height: ocBannerCol.implicitHeight + 14
            color: Theme.flintPlate
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 3
                color: root._steelBlue
            }

            Column {
                id: ocBannerCol
                x: 11
                y: 7
                width: Math.max(0, parent.width - 18)
                spacing: 6

                Flow {
                    width: parent.width
                    spacing: 6

                    InlayBadge {
                        text: (root.service && root.service.opencloudAccount && root.service.opencloudAccount.online)
                            ? "ONLINE"
                            : "OFFLINE"
                        fontPixelSize: Theme.px(root.ui.captionPx)
                        inactiveFillColor: root._steelDim
                        inactiveTextColor: root._steelBlue
                        borderColor: root._steelBlue
                    }

                    Text {
                        width: Math.min(implicitWidth, ocBannerCol.width - 10)
                        text: {
                            const acc = (root.service && root.service.opencloudAccount) ? root.service.opencloudAccount : {};
                            const url = String(acc.serverUrl || "cloud.attodao.cc").replace(/^https?:\/\//, "");
                            return url + " · " + FilesAppModel.formatCompactBytes(Number(acc.quotaUsedBytes) || 0)
                                + "/" + FilesAppModel.formatCompactBytes(Number(acc.quotaTotalBytes) || 0);
                        }
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }

                    InlayBadge {
                        height: root.isTabletContext ? root.ui.controlH : implicitHeight
                        text: Strings.t("files.opencloud.syncNow", Config.locale)
                        uppercase: false
                        fontPixelSize: Theme.px(root.ui.captionPx)
                        tapDragThreshold: root.ui.tapDragThreshold
                        insideFlickable: false
                        clickable: true
                        onClicked: {
                            root.paneFocused();
                            if (root.service) root.service.triggerOpencloudSync();
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: FilesAppModel.OPENCLOUD_SPACES
                        delegate: InlayBadge {
                            required property string modelData
                            height: root.isTabletContext ? root.ui.controlH : implicitHeight
                            text: Strings.t("files.opencloud.space." + modelData, Config.locale)
                            uppercase: false
                            active: !!(root.service && root.service.activeOpencloudSpace === modelData)
                            activeFillColor: root._steelBlue
                            activeTextColor: Theme.inkOnChalk
                            fontPixelSize: Theme.px(root.ui.captionPx)
                            tapDragThreshold: root.ui.tapDragThreshold
                            insideFlickable: false
                            clickable: true
                            onClicked: {
                                root.paneFocused();
                                if (root.service) root.service.selectOpencloudSpace(modelData);
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineOuter
            }
        }

        // 3. Network Banner (safe-chalk left bar)
        Rectangle {
            visible: root._isNetwork
            width: parent.width
            height: netBannerFlow.implicitHeight + 14
            color: Theme.flintPlate
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 3
                color: root._safeChalk
            }

            Flow {
                id: netBannerFlow
                x: 11
                y: 7
                width: Math.max(0, parent.width - 18)
                spacing: 8

                InlayBadge {
                    text: root._scheme.toUpperCase()
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    inactiveFillColor: root._safeDim
                    inactiveTextColor: root._safeChalk
                    borderColor: root._safeChalk
                }

                Text {
                    width: Math.min(implicitWidth, netBannerFlow.width - 10)
                    text: root._uri
                    color: Theme.chalkText
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.monoSmallPx)
                    elide: Text.ElideMiddle
                }

                InlayBadge {
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.connect.disconnect", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        root.paneFocused();
                        if (root.service) root.service.navigateTo(root.service._homeDir || "/", true);
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineOuter
            }
        }

        // 4. Trash Banner (oxide left bar + 2-step empty)
        Rectangle {
            visible: root._isTrash
            width: parent.width
            height: trashBannerFlow.implicitHeight + 14
            color: Theme.flintPlate
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 3
                color: Theme.dangerOxide
            }

            Flow {
                id: trashBannerFlow
                x: 11
                y: 7
                width: Math.max(0, parent.width - 18)
                spacing: 8

                InlayBadge {
                    text: Strings.t("files.place.trash", Config.locale)
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    inactiveFillColor: Theme.dangerFill
                    inactiveTextColor: Theme.chalkText
                    borderColor: Theme.dangerOxide
                }

                InlayBadge {
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: root._confirmEmptyTrash
                        ? Strings.t("files.confirm.emptyTrashTitle", Config.locale)
                        : Strings.t("files.action.emptyTrash", Config.locale)
                    uppercase: false
                    active: root._confirmEmptyTrash
                    activeFillColor: Theme.dangerFill
                    activeTextColor: Theme.chalkText
                    inactiveTextColor: Theme.dangerOxide
                    borderColor: Theme.dangerOxide
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        root.paneFocused();
                        if (!root._confirmEmptyTrash) {
                            root._confirmEmptyTrash = true;
                        } else {
                            root._confirmEmptyTrash = false;
                            if (root.service) root.service.emptyTrash();
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineOuter
            }
        }

        // 5. Inline Filter / Search Strip
        Rectangle {
            visible: root._showFilter
            width: parent.width
            height: filterCol.implicitHeight + 12
            color: Theme.flintWell
            clip: true

            Column {
                id: filterCol
                x: 8
                y: 6
                width: Math.max(0, parent.width - 16)
                spacing: 6

                RecessedWell {
                    width: parent.width
                    height: root.ui.controlH
                    clip: true

                    TextInput {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        text: root.service ? String(root.service.filterQuery || "") : ""
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        onTextEdited: if (root.service) root.service.filterQuery = text

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: parent.text.length === 0
                            text: Strings.t("files.search.placeholder", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            elide: Text.ElideRight
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: ["all", "folder", "archive", "image", "code", "doc"]
                        delegate: InlayBadge {
                            required property string modelData
                            height: root.isTabletContext ? root.ui.controlH : implicitHeight
                            text: Strings.t("files.filter." + modelData, Config.locale)
                            uppercase: false
                            active: !!(root.service && root.service.filterKind === modelData)
                            fontPixelSize: Theme.px(root.ui.captionPx)
                            tapDragThreshold: root.ui.tapDragThreshold
                            insideFlickable: false
                            clickable: true
                            onClicked: {
                                root.paneFocused();
                                if (root.service) root.service.filterKind = modelData;
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineInner
            }
        }
    }

    // ==================== LIST VIEW HEADER ====================
    Rectangle {
        id: listHeader
        visible: root._viewMode === "list"
        anchors.top: topBanners.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 26
        color: Theme.flintWell
        clip: true

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 6

            Text {
                width: Math.max(40, parent.width - root._sizeColW - root._midColW - root._extraColW - (root._showSizeCol ? 6 : 0) - (root._showMidCol ? 6 : 0) - (root._showExtraCols ? 6 : 0))
                anchors.verticalCenter: parent.verticalCenter
                text: Strings.t("files.col.name", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                visible: root._showMidCol
                width: root._midColW
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: root._inArchive ? Strings.t("files.col.ratio", Config.locale) : Strings.t("files.col.type", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                visible: root._showSizeCol
                width: root._sizeColW
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: Strings.t("files.col.size", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                visible: root._showExtraCols
                width: root._extraColW
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: Strings.t("files.col.modified", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.hairlineInner
        }
    }

    // ==================== MAIN LIST / GRID AREA ====================
    Item {
        id: listContainer
        anchors.top: root._viewMode === "list" ? listHeader.bottom : topBanners.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: statusFooter.top
        opacity: (root.splitMode && !root.isFocusedPane) ? 0.78 : 1.0
        clip: true

        // Empty / Error state
        Text {
            readonly property bool hasError: !root.isSecondary && !!(root.service && root.service.errorText && root.service.errorText.length > 0)
            visible: root._visibleEntries.length === 0
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 24)
            horizontalAlignment: Text.AlignHCenter
            text: hasError
                ? String(root.service.errorText)
                : (root._isTrash
                    ? Strings.t("files.empty.trash", Config.locale)
                    : ((root.service && root.service.filterQuery && root.service.filterQuery.length > 0)
                        ? Strings.t("files.empty.search", Config.locale)
                        : Strings.t("files.empty.folder", Config.locale)))
            color: hasError ? Theme.dangerOxide : Theme.flintTextMuted
            font.family: Theme.fontSans
            font.pixelSize: Theme.px(root.ui.bodyPx)
            wrapMode: Text.Wrap
        }

        // LIST VIEW
        ListView {
            id: fileList
            objectName: "filesListView"
            visible: root._viewMode === "list" && root._visibleEntries.length > 0
            anchors.fill: parent
            anchors.bottomMargin: root._showSelectionBar ? (selectionBar.height + 12) : 0
            model: root._nativeEntryModel ? root._nativeEntryModel : root._visibleEntries
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            TapHandler {
                id: listEmptyTap
                objectName: "filesListEmptyTapHandler"
                gesturePolicy: TapHandler.DragThreshold
                dragThreshold: root.ui.tapDragThreshold
                onTapped: root.paneFocused()
            }

            delegate: Item {
                id: fileRow
                required property var modelData
                required property int index
                readonly property string eid: root._entryId(modelData)
                readonly property bool isSel: root._isSelected(modelData)
                readonly property bool isFoc: root.isFocusedPane && eid.length > 0 && eid === root._focusedId
                readonly property bool isArc: !!(modelData && (modelData.isArchive || FilesAppModel.isArchiveName(modelData.name)))
                readonly property bool isPickerMatch: root._isPickerEligible(modelData)

                width: fileList.width
                height: root.ui.rowH
                opacity: fileRow.isPickerMatch ? 1.0 : 0.38

                Rectangle {
                    anchors.fill: parent
                    color: rowTap.pressed
                        ? Theme.surfacePress
                        : (fileRow.isSel
                            ? Qt.rgba(Theme.sparkAmber.r, Theme.sparkAmber.g, Theme.sparkAmber.b, 0.16)
                            : (fileRow.isFoc ? Theme.flintPlate : "transparent"))
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Theme.hairlineInner
                    opacity: 0.55
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    // Optional select checkbox
                    Rectangle {
                        visible: root._selectMode
                        width: root.ui.checkboxSize
                        height: root.ui.checkboxSize
                        anchors.verticalCenter: parent.verticalCenter
                        color: fileRow.isSel ? Theme.sparkAmber : Theme.flintWell
                        border.width: 1
                        border.color: fileRow.isSel ? Theme.sparkAmber : Theme.controlBorder

                        Text {
                            visible: fileRow.isSel
                            anchors.centerIn: parent
                            text: "✓"
                            color: Theme.inkOnChalk
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            font.weight: Font.Bold
                        }
                    }

                    // Icon
                    Text {
                        width: Math.max(18, root.ui.iconPx + 4)
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: root._entryIcon(fileRow.modelData)
                        color: root._entryIconColor(fileRow.modelData)
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.iconPx)
                    }

                    // Name
                    Text {
                        readonly property int reservedW: (root._selectMode ? (root.ui.checkboxSize + 6) : 0)
                            + Math.max(18, root.ui.iconPx + 4) + 6
                            + (root._showMidCol ? (root._midColW + 6) : 0)
                            + (root._showSizeCol ? (root._sizeColW + 6) : 0)
                            + (root._showExtraCols ? (root._extraColW + 6) : 0)
                        width: Math.max(40, parent.width - reservedW)
                        anchors.verticalCenter: parent.verticalCenter
                        text: String((fileRow.modelData && fileRow.modelData.name) || "")
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        font.weight: root._isDirEntry(fileRow.modelData) ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    // Mid column (Archive ratio / OpenCloud sync / Type)
                    Text {
                        visible: root._showMidCol
                        width: root._midColW
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignRight
                        text: {
                            const m = fileRow.modelData || {};
                            if (root._inArchive) return FilesAppModel.formatRatio(Number(m.ratioPercent) || 0);
                            if (root._isOpencloud && m.sync) return String(m.sync).toUpperCase();
                            if (fileRow.isArc) return String(m.archiveFormat || "ARC").toUpperCase();
                            return String(m.ext || m.kind || "").toUpperCase();
                        }
                        color: fileRow.isArc ? Theme.sparkAmber : (root._isOpencloud ? root._steelBlue : Theme.flintTextMuted)
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }

                    // Size
                    Text {
                        visible: root._showSizeCol
                        width: root._sizeColW
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignRight
                        text: root._isDirEntry(fileRow.modelData)
                            ? "-"
                            : FilesAppModel.formatCompactBytes(Number(fileRow.modelData && fileRow.modelData.sizeBytes) || 0)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }

                    // Modified
                    Text {
                        visible: root._showExtraCols
                        width: root._extraColW
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignRight
                        text: String((fileRow.modelData && fileRow.modelData.mtimeText) || "")
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }
                }

                TapHandler {
                    id: rowTap
                    dragThreshold: root.ui.tapDragThreshold
                    longPressThreshold: root.isTabletContext ? 500 : 800
                    onTapped: function(eventPoint) {
                        root.paneFocused();
                        if (root._selectMode && root.service) {
                            root.service.toggleItemSelected(fileRow.eid);
                            return;
                        }
                        if (tapCount >= 2) {
                            return;
                        }
                        if (root.pickerMode && !fileRow.isPickerMatch) {
                            return;
                        }
                        const isTouch = !!(eventPoint && eventPoint.device && eventPoint.device.type === PointerDevice.TouchScreen);
                        if (isTouch) {
                            if (root._isDirEntry(fileRow.modelData) || fileRow.isFoc) {
                                root.itemActivated(fileRow.modelData);
                            } else {
                                root.itemFocused(fileRow.modelData);
                            }
                        } else {
                            root.itemFocused(fileRow.modelData);
                        }
                    }
                    onDoubleTapped: function(eventPoint) {
                        root.paneFocused();
                        if (root._selectMode) return;
                        if (root.pickerMode && !fileRow.isPickerMatch) return;
                        const isTouch = !!(eventPoint && eventPoint.device && eventPoint.device.type === PointerDevice.TouchScreen);
                        if (isTouch) return;
                        root.itemActivated(fileRow.modelData);
                    }
                    onLongPressed: {
                        root.paneFocused();
                        if (!root.pickerMode && root.service) {
                            root.service.selectMode = true;
                            root.service.toggleItemSelected(fileRow.eid);
                        }
                    }
                }
            }
        }

        // GRID VIEW
        GridView {
            id: fileGrid
            objectName: "filesGridView"
            visible: root._viewMode === "grid" && root._visibleEntries.length > 0
            anchors.fill: parent
            anchors.margins: 8
            anchors.bottomMargin: root._showSelectionBar ? (selectionBar.height + 16) : 8
            readonly property int cols: Math.max(1, Math.floor(width / Math.max(110, root.ui.gridCellMinW)))
            cellWidth: Math.max(110, Math.floor(width / cols))
            cellHeight: root.ui.rowH * 2 + 24
            model: root._nativeEntryModel ? root._nativeEntryModel : root._visibleEntries
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            TapHandler {
                id: gridEmptyTap
                objectName: "filesGridEmptyTapHandler"
                gesturePolicy: TapHandler.DragThreshold
                dragThreshold: root.ui.tapDragThreshold
                onTapped: root.paneFocused()
            }

            delegate: Item {
                id: gridCell
                required property var modelData
                readonly property string eid: root._entryId(modelData)
                readonly property bool isSel: root._isSelected(modelData)
                readonly property bool isFoc: root.isFocusedPane && eid.length > 0 && eid === root._focusedId
                readonly property bool isArc: !!(modelData && (modelData.isArchive || FilesAppModel.isArchiveName(modelData.name)))
                readonly property bool isPickerMatch: root._isPickerEligible(modelData)

                width: fileGrid.cellWidth
                height: fileGrid.cellHeight
                opacity: gridCell.isPickerMatch ? 1.0 : 0.38

                ChamferSurface {
                    anchors.fill: parent
                    anchors.margins: 4
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: gridTap.pressed
                        ? Theme.surfacePress
                        : ((gridCell.isSel || gridCell.isFoc) ? Theme.surfaceHigh : Theme.flintPlate)
                    borderColor: gridCell.isSel
                        ? Theme.sparkAmber
                        : (gridCell.isFoc ? Theme.chalkSurface : Theme.hairlineOuter)
                    cornerNotch: gridCell.isSel || gridCell.isArc
                    sparkColor: Theme.sparkAmber
                    clip: true

                    Column {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6

                        Row {
                            width: parent.width
                            spacing: 6

                            Text {
                                text: root._entryIcon(gridCell.modelData)
                                color: root._entryIconColor(gridCell.modelData)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.headingPx)
                            }

                            Item {
                                width: Math.max(0, parent.width - 28 - (gridBadge.visible ? gridBadge.implicitWidth + 6 : 0))
                                height: 1
                            }

                            InlayBadge {
                                id: gridBadge
                                visible: gridCell.isArc || (root._isOpencloud && !!(gridCell.modelData && gridCell.modelData.sync))
                                text: gridCell.isArc
                                    ? String((gridCell.modelData && gridCell.modelData.archiveFormat) || "ARC").toUpperCase()
                                    : String((gridCell.modelData && gridCell.modelData.sync) || "").toUpperCase()
                                fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                                horizontalPadding: 4
                                verticalPadding: 1
                                inactiveTextColor: gridCell.isArc ? Theme.sparkAmber : root._steelBlue
                            }
                        }

                        Text {
                            width: parent.width
                            text: String((gridCell.modelData && gridCell.modelData.name) || "")
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }

                    TapHandler {
                        id: gridTap
                        dragThreshold: root.ui.tapDragThreshold
                        longPressThreshold: root.isTabletContext ? 500 : 800
                        onTapped: function(eventPoint) {
                            root.paneFocused();
                            if (root._selectMode && root.service) {
                                root.service.toggleItemSelected(gridCell.eid);
                                return;
                            }
                            if (tapCount >= 2) {
                                return;
                            }
                            if (root.pickerMode && !gridCell.isPickerMatch) {
                                return;
                            }
                            const isTouch = !!(eventPoint && eventPoint.device && eventPoint.device.type === PointerDevice.TouchScreen);
                            if (isTouch) {
                                if (root._isDirEntry(gridCell.modelData) || gridCell.isFoc) {
                                    root.itemActivated(gridCell.modelData);
                                } else {
                                    root.itemFocused(gridCell.modelData);
                                }
                            } else {
                                root.itemFocused(gridCell.modelData);
                            }
                        }
                        onDoubleTapped: function(eventPoint) {
                            root.paneFocused();
                            if (root._selectMode) return;
                            if (root.pickerMode && !gridCell.isPickerMatch) return;
                            const isTouch = !!(eventPoint && eventPoint.device && eventPoint.device.type === PointerDevice.TouchScreen);
                            if (isTouch) return;
                            root.itemActivated(gridCell.modelData);
                        }
                        onLongPressed: {
                            root.paneFocused();
                            if (!root.pickerMode && root.service) {
                                root.service.selectMode = true;
                                root.service.toggleItemSelected(gridCell.eid);
                            }
                        }
                    }
                }
            }
        }

        // FLOATING BOTTOM CONTEXTUAL ACTION BAR
        ChamferSurface {
            id: selectionBar
            objectName: "filesSelectionActionBar"
            visible: root._showSelectionBar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: Math.min(parent.width - 16, Math.max(220, selBarFlow.implicitWidth + 20))
            height: selBarFlow.implicitHeight + 14
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: Theme.flintPlate
            borderColor: Theme.sparkAmber
            cornerNotch: true
            sparkColor: Theme.sparkAmber
            z: 5
            clip: true

            Flow {
                id: selBarFlow
                x: 10
                y: 7
                width: Math.max(0, parent.width - 20)
                spacing: 6

                Text {
                    text: Strings.t("files.select.count", Config.locale, {
                        count: root._selSummary.count,
                        size: FilesAppModel.formatCompactBytes(root._selSummary.totalBytes)
                    })
                    color: Theme.sparkAmber
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.px(root.ui.captionPx)
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }

                InlayBadge {
                    visible: !root._inArchive && !root._isTrash && root._selSummary.count > 0
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.action.compress", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        const paths = [];
                        for (let i = 0; i < root._visibleEntries.length; i++) {
                            const e = root._visibleEntries[i];
                            if (root._isSelected(e) && e.path) paths.push(String(e.path));
                        }
                        root.compressRequested(paths);
                    }
                }

                InlayBadge {
                    visible: root._inArchive && root._selSummary.count > 0
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.archive.extractSelected", Config.locale)
                    uppercase: false
                    active: true
                    activeFillColor: Theme.sparkAmber
                    activeTextColor: Theme.inkOnChalk
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        root.paneFocused();
                        root.extractRequested(root._archiveInfo);
                    }
                }

                InlayBadge {
                    visible: !root._inArchive && !root._isTrash && root._selSummary.count > 0
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.action.trash", Config.locale)
                    uppercase: false
                    inactiveTextColor: Theme.dangerOxide
                    borderColor: Theme.dangerFill
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        if (!root.service) return;
                        const paths = [];
                        for (let i = 0; i < root._visibleEntries.length; i++) {
                            const e = root._visibleEntries[i];
                            if (root._isSelected(e) && e.path) paths.push(String(e.path));
                        }
                        root.service.trashPaths(paths);
                    }
                }

                InlayBadge {
                    visible: root._isTrash && root._selSummary.count > 0
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.action.restore", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: {
                        if (!root.service) return;
                        const names = [];
                        for (let i = 0; i < root._visibleEntries.length; i++) {
                            const e = root._visibleEntries[i];
                            if (root._isSelected(e) && e.trashName) names.push(String(e.trashName));
                        }
                        root.service.restoreTrashNames(names);
                    }
                }

                InlayBadge {
                    height: root.isTabletContext ? root.ui.controlH : implicitHeight
                    text: Strings.t("files.select.clear", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.captionPx)
                    tapDragThreshold: root.ui.tapDragThreshold
                    insideFlickable: false
                    clickable: true
                    onClicked: if (root.service) root.service.clearSelection()
                }
            }
        }
    }

    // ==================== BOTTOM STATUS FOOTER ====================
    Rectangle {
        id: statusFooter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 26
        color: Theme.flintWell
        clip: true

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.hairlineInner
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Text {
                width: Math.floor(parent.width * 0.5)
                anchors.verticalCenter: parent.verticalCenter
                text: root._visibleEntries.length + " items"
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }

            Text {
                width: Math.max(0, parent.width - Math.floor(parent.width * 0.5) - 8)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: {
                    if (root._inArchive) return "ARCHIVE";
                    if (root._scheme !== "local") return root._scheme.toUpperCase();
                    const fb = root.service ? Number(root.isSecondary ? root.service.secondaryFreeBytes : root.service.freeBytes) : 0;
                    return fb > 0 ? (FilesAppModel.formatCompactBytes(fb) + " free") : "LOCAL";
                }
                color: Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }
        }
    }
}
