pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Decoupled, 3-mode responsive Architectural Mineral v2 File Browser, Archive Manager,
// Network Shares & OpenCloud UI. Accepts `service` + `mockMode` for deterministic testing.
Rectangle {
    id: root

    property var service: null
    property bool mockMode: false
    property bool pickerMode: false
    property string pickerFilter: ""
    property string pickerTitle: ""

    // Deterministic modal / popover / drawer state (controllable by user actions or bounds tests)
    property string activeModal: "" // "" | "extract" | "compress" | "connect" | "share"
    property string connectProtocol: "opencloud"
    property bool showJobsPopover: false
    property bool showSortPopover: false
    property bool showDrawer: false
    property bool editingPath: false
    property string pathDraft: ""
    property var modalArchiveTarget: null
    property var modalCompressSources: []
    property var modalShareTarget: null

    signal closeRequested()
    signal filePicked(string path)
    signal pickerCancelled()

    color: Theme.flintBase
    focus: true
    clip: true

    // Day-1 tablet UI scaling (exact pattern from SysmonAppView)
    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property var ui: FilesAppModel.uiMetrics(isTabletContext)

    readonly property string paneMode: FilesAppModel.resolvePaneMode(root.width)
    readonly property bool _isSidebar: root.paneMode === "sidebar"
    readonly property bool _isRail: root.paneMode === "rail"
    readonly property bool _isDrilldown: root.paneMode === "drilldown"
    readonly property bool _canSplit: FilesAppModel.canShowSplitPane(root.width)
    readonly property bool _splitActive: !root.pickerMode && root._canSplit && !!(root.service && root.service.splitPaneEnabled)
    readonly property var _focusedItem: root.service ? root.service.focusedItem : null
    readonly property bool _focusedPickable: !!(root.pickerMode
        && root._focusedItem
        && !(root._focusedItem.isDir || String(root._focusedItem.kind || "").toLowerCase() === "folder")
        && FilesAppModel.matchesPickerFilter(root._focusedItem, root.pickerFilter)
        && String(root._focusedItem.path || "").length > 0)
    readonly property string _resolvedPickerTitle: root.pickerTitle.length > 0
        ? root.pickerTitle
        : (String(root.pickerFilter || "").toLowerCase() === "image"
            ? Strings.t("files.picker.titleImage", Config.locale)
            : Strings.t("files.picker.title", Config.locale))
    readonly property bool _showInlineInspector: root._isSidebar
        && !root._splitActive
        && root.width >= 820
        && !!(root.service && root.service.showInspector)
    readonly property bool _showOverlayInspector: !root._showInlineInspector
        && !!(root.service && root.service.showInspector && root.service.focusedItem && !root._isDrilldown && root.width >= 600)

    readonly property var _tabs: root.service ? ListUtil.toArray(root.service.tabs) : []
    readonly property int _activeTabIdx: root.service ? (Number(root.service.activeTabIndex) || 0) : 0
    readonly property string _currentUri: root.service ? String(root.service.currentUri || "/") : "/"
    readonly property string _activePane: (root._splitActive && root.service && root.service.activePane === "secondary") ? "secondary" : "primary"
    readonly property string _activeUri: (root._activePane === "secondary" && root.service) ? String(root.service.secondaryUri || "/") : root._currentUri
    readonly property bool _inArchive: !!(root.service && root.service.inArchive)
    readonly property var _archiveInfo: root.service ? root.service.archiveInfo : null
    readonly property string _archiveInner: root.service ? String(root.service.archiveInnerPath || "") : ""
    readonly property var _crumbs: FilesAppModel.buildBreadcrumbs(
        root._activeUri,
        (root._activePane === "primary" && root._inArchive) ? root._archiveInfo : null,
        (root._activePane === "primary" && root._inArchive) ? root._archiveInner : "",
        root.paneMode
    )
    readonly property var _activeJobs: root.service ? ListUtil.toArray(root.service.activeJobs) : []

    function _tabAccentColor(tab) {
        if (!tab) return Theme.chalkSurface;
        if (tab.archivePath && String(tab.archivePath).length > 0) return Theme.sparkAmber;
        const sc = FilesAppModel.detectScheme(tab.uri);
        if (sc === "opencloud") return "#8FB1D4";
        if (sc === "sftp" || sc === "smb" || sc === "webdav") return "#9EC4A6";
        if (sc === "trash") return Theme.dangerOxide;
        return Theme.chalkSurface;
    }

    function openExtractModal(archiveItem) {
        root.modalArchiveTarget = archiveItem || root._archiveInfo || ({ archive: "/tmp/sample.tar.zst", name: "sample.tar.zst", format: "tar.zst", multiRoot: true });
        root.activeModal = "extract";
    }

    function openCompressModal(sources) {
        root.modalCompressSources = ListUtil.toArray(sources);
        root.activeModal = "compress";
    }

    function openConnectModal(proto) {
        if (proto) root.connectProtocol = String(proto);
        root.activeModal = "connect";
    }

    function openShareModal(item) {
        root.modalShareTarget = item || (root.service ? root.service.focusedItem : null);
        root.activeModal = "share";
    }

    // Keyboard shortcuts
    Keys.onPressed: function(event) {
        const ctrl = !!(event.modifiers & Qt.ControlModifier);
        const alt = !!(event.modifiers & Qt.AltModifier);

        if (ctrl && event.key === Qt.Key_L) {
            root.pathDraft = root._activeUri;
            root.editingPath = true;
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_F) {
            if (root.service) root.service.showFilter = !root.service.showFilter;
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_H) {
            if (root.service) {
                root.service.showHidden = !root.service.showHidden;
                root.service.refreshCurrent();
            }
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_T) {
            if (root.service) root.service.openNewTab(root._activeUri);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_W) {
            if (root.service && root._tabs.length > 1) root.service.closeTab(root._activeTabIdx);
            event.accepted = true;
        } else if (event.key === Qt.Key_F3) {
            if (root._canSplit && root.service) root.service.toggleSplitPane();
            event.accepted = true;
        } else if (event.key === Qt.Key_F4) {
            if (root.service) root.service.openInTerminal(root._activeUri);
            event.accepted = true;
        } else if (alt && event.key === Qt.Key_Up) {
            if (root.service) root.service.navigateUp();
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!root.editingPath
                && root.activeModal === ""
                && !root.showJobsPopover
                && !root.showSortPopover
                && root.service
                && root.service.focusedItem) {
                root._activateItem(root.service.focusedItem);
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Backspace) {
            if (!root.editingPath
                && !(root.service && root.service.showFilter)
                && root.activeModal === "") {
                if (root.service) root.service.navigateUp();
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Escape) {
            if (root.activeModal.length > 0) {
                root.activeModal = "";
            } else if (root.showJobsPopover) {
                root.showJobsPopover = false;
            } else if (root.showSortPopover) {
                root.showSortPopover = false;
            } else if (root.showDrawer) {
                root.showDrawer = false;
            } else if (root.editingPath) {
                root.editingPath = false;
            } else if (root.service && root.service.selectMode) {
                root.service.clearSelection();
            } else if (root.pickerMode) {
                root.pickerCancelled();
            } else {
                root.closeRequested();
            }
            event.accepted = true;
        }
    }

    // ==================== PICKER HEADER BAR (when pickerMode === true) ====================
    Rectangle {
        id: pickerHeader
        objectName: "filesPickerHeader"
        visible: root.pickerMode
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? (root.ui.controlH + 12) : 0
        color: Theme.flintWell
        clip: true

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: 3
            color: Theme.sparkAmber
        }

        Column {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: pickerActions.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                width: parent.width
                text: root._resolvedPickerTitle
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.titlePx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root._focusedPickable
                    ? String(root._focusedItem.name || "")
                    : (String(root.pickerFilter || "").toLowerCase() === "image"
                        ? Strings.t("files.picker.hintImage", Config.locale)
                        : Strings.t("files.picker.hintFile", Config.locale))
                color: root._focusedPickable ? Theme.sparkAmber : Theme.flintTextMuted
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                elide: Text.ElideRight
            }
        }

        Row {
            id: pickerActions
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.isTabletContext ? 8 : 6

            InlayBadge {
                id: pickerCancelBtn
                objectName: "filesPickerCancelBtn"
                height: root.ui.controlH
                text: Strings.t("files.picker.cancel", Config.locale)
                uppercase: false
                fontPixelSize: Theme.px(root.ui.bodyPx)
                horizontalPadding: root.ui.badgePadH
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: root.pickerCancelled()
            }

            InlayBadge {
                id: pickerSelectBtn
                objectName: "filesPickerSelectBtn"
                height: root.ui.controlH
                text: Strings.t("files.picker.select", Config.locale)
                uppercase: false
                active: root._focusedPickable
                activeFillColor: Theme.sparkAmber
                activeTextColor: Theme.inkOnChalk
                fontPixelSize: Theme.px(root.ui.bodyPx)
                horizontalPadding: root.ui.badgePadH + 4
                tapDragThreshold: root.ui.tapDragThreshold
                enabled: root._focusedPickable
                clickable: true
                onClicked: {
                    if (root._focusedPickable) {
                        root.filePicked(String(root._focusedItem.path || ""));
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

    // ==================== TAB BAR (hidden in drilldown < 520px or pickerMode) ====================
    Rectangle {
        id: tabBar
        objectName: "filesTabBar"
        visible: !root._isDrilldown && !root.pickerMode
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? root.ui.tabbarH : 0
        color: Theme.flintWell
        clip: true

        Row {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 4

            Repeater {
                model: root._tabs

                delegate: Item {
                    id: tabChip
                    required property var modelData
                    required property int index
                    readonly property bool isActive: index === root._activeTabIdx
                    readonly property int closeBtnW: root._tabs.length > 1 ? (root.isTabletContext ? 36 : 24) : 0
                    readonly property int maxTabW: Math.max(72, Math.floor((tabBar.width - newTabBtn.width - 24) / Math.max(1, root._tabs.length)) - 4)

                    width: Math.min(200, maxTabW)
                    height: tabBar.height - 4
                    anchors.bottom: parent.bottom

                    ChamferSurface {
                        anchors.fill: parent
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: tabChip.isActive
                            ? Theme.flintBase
                            : (tabSelectTap.pressed ? Theme.surfacePress : Theme.flintPlate)
                        borderColor: tabChip.isActive ? Theme.hairlineOuter : Theme.hairlineInner
                        openBottom: tabChip.isActive
                        topSparkActive: tabChip.isActive
                        sparkColor: root._tabAccentColor(tabChip.modelData)
                    }

                    // Sibling tab selection area (never nested with tabCloseBtn)
                    Item {
                        id: tabSelectArea
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: tabCloseBtn.visible ? tabCloseBtn.left : parent.right

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: String((tabChip.modelData && tabChip.modelData.title) || "Tab")
                            color: tabChip.isActive ? Theme.chalkText : Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            font.weight: tabChip.isActive ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        ForgivingTapHandler {
                            id: tabSelectTap
                            dragThreshold: root.ui.tapDragThreshold
                            onActivated: if (root.service) root.service.switchTab(tabChip.index)
                        }
                    }

                    // Sibling tab close button
                    Item {
                        id: tabCloseBtn
                        objectName: "filesTabCloseBtn"
                        visible: root._tabs.length > 1
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        width: tabChip.closeBtnW

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            color: tabCloseTap.pressed ? Theme.surfacePress : "transparent"
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: tabCloseTap.pressed ? Theme.chalkText : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.weight: Font.DemiBold
                        }

                        ForgivingTapHandler {
                            id: tabCloseTap
                            dragThreshold: root.ui.tapDragThreshold
                            onActivated: if (root.service) root.service.closeTab(tabChip.index)
                        }
                    }
                }
            }

            InlayBadge {
                id: newTabBtn
                objectName: "filesNewTabBtn"
                anchors.verticalCenter: parent.verticalCenter
                width: root.ui.controlH
                height: Math.min(root.ui.controlH, Math.max(24, tabBar.height - 6))
                text: "+"
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.openNewTab(root._activeUri)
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

    // ==================== NAVIGATION & ACTION TOOLBAR ====================
    Rectangle {
        id: navToolbar
        objectName: "filesNavToolbar"
        anchors.top: root.pickerMode ? pickerHeader.bottom : tabBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.ui.toolbarH
        color: Theme.flintPlate
        clip: true

        Row {
            id: leftNavGroup
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.isTabletContext ? 6 : 4

            InlayBadge {
                objectName: "filesDrawerBtn"
                visible: root._isDrilldown
                height: root.ui.controlH
                text: Strings.t("files.backShort", Config.locale)
                uppercase: false
                fontPixelSize: Theme.px(root.ui.captionPx)
                horizontalPadding: root.ui.badgePadH
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: root.showDrawer = !root.showDrawer
            }

            InlayBadge {
                objectName: "filesNavBackBtn"
                visible: root._isSidebar
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "←"
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.navigateBack()
            }

            InlayBadge {
                objectName: "filesNavForwardBtn"
                visible: root._isSidebar
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "→"
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.navigateForward()
            }

            InlayBadge {
                objectName: "filesNavUpBtn"
                visible: !root._isDrilldown
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "↑"
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.navigateUp()
            }
        }

        // Right toolbar actions
        Row {
            id: rightActionGroup
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.isTabletContext ? 6 : 4

            InlayBadge {
                objectName: "filesJobsBtn"
                visible: !root.pickerMode && root._activeJobs.length > 0
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: String(root._activeJobs.length)
                active: true
                activeFillColor: Theme.sparkAmber
                activeTextColor: Theme.inkOnChalk
                fontPixelSize: Theme.px(root.ui.bodyPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: root.showJobsPopover = !root.showJobsPopover
            }

            InlayBadge {
                objectName: "filesSearchBtn"
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "\uf002"
                active: !!(root.service && root.service.showFilter)
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.showFilter = !root.service.showFilter
            }

            InlayBadge {
                objectName: "filesViewModeBtn"
                visible: root.width >= (root.isTabletContext ? 430 : 380)
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: (root.service && root.service.viewMode === "grid") ? "≡" : "⊞"
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: {
                    if (root.service) {
                        root.service.viewMode = root.service.viewMode === "grid" ? "list" : "grid";
                    }
                }
            }

            InlayBadge {
                objectName: "filesSortBtn"
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "⇅"
                active: root.showSortPopover
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: root.showSortPopover = !root.showSortPopover
            }

            InlayBadge {
                objectName: "filesSplitBtn"
                visible: !root.pickerMode && root._canSplit
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "◫"
                active: root._splitActive
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.toggleSplitPane()
            }

            InlayBadge {
                objectName: "filesSelectBtn"
                visible: !root.pickerMode && root.width >= (root.isTabletContext ? 500 : 440)
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "☑"
                active: !!(root.service && root.service.selectMode)
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: {
                    if (root.service) {
                        if (root.service.selectMode) root.service.clearSelection();
                        else root.service.selectMode = true;
                    }
                }
            }

            InlayBadge {
                objectName: "filesInspectorBtn"
                visible: root.width >= (root.isTabletContext ? 660 : 600)
                width: root.ui.toolBtnW
                height: root.ui.controlH
                text: "◨"
                active: !!(root.service && root.service.showInspector)
                fontPixelSize: Theme.px(root.ui.iconPx)
                horizontalPadding: 0
                verticalPadding: 0
                tapDragThreshold: root.ui.tapDragThreshold
                clickable: true
                onClicked: if (root.service) root.service.showInspector = !root.service.showInspector
            }
        }

        // Center Breadcrumb RecessedWell / Path edit
        RecessedWell {
            id: breadcrumbWell
            objectName: "filesBreadcrumbWell"
            anchors.left: leftNavGroup.right
            anchors.leftMargin: 8
            anchors.right: rightActionGroup.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: root.ui.controlH
            clip: true

            Row {
                visible: !root.editingPath
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 2

                Repeater {
                    model: root._crumbs

                    delegate: Row {
                        id: crumbItem
                        required property var modelData
                        required property int index
                        readonly property int maxCrumbW: Math.max(16, Math.floor((breadcrumbWell.width - 12 - (root._crumbs.length - 1) * 14) / Math.max(1, root._crumbs.length)) - 12)
                        height: breadcrumbWell.height
                        spacing: 2

                        Text {
                            visible: crumbItem.index > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "/"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                        }

                        Item {
                            id: crumbHit
                            height: breadcrumbWell.height
                            width: crumbLabel.width + 12

                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: 3
                                anchors.bottomMargin: 3
                                color: crumbTap.pressed ? Theme.surfacePress : "transparent"
                            }

                            Text {
                                id: crumbLabel
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, crumbItem.maxCrumbW)
                                text: String((crumbItem.modelData && crumbItem.modelData.label) || "")
                                color: (crumbItem.modelData && crumbItem.modelData.isArchive)
                                    ? Theme.sparkAmber
                                    : (crumbItem.index === root._crumbs.length - 1 ? Theme.chalkText : Theme.flintTextMuted)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.captionPx)
                                font.weight: crumbItem.index === root._crumbs.length - 1 ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }

                            ForgivingTapHandler {
                                id: crumbTap
                                dragThreshold: root.ui.tapDragThreshold
                                onActivated: {
                                    if (!root.service || !crumbItem.modelData) return;
                                    if (crumbItem.modelData.isArchive) {
                                        root.service.enterArchive(crumbItem.modelData.uri, crumbItem.modelData.innerPath || "");
                                    } else {
                                        root.service.navigateTo(crumbItem.modelData.uri, true);
                                    }
                                }
                            }
                        }
                    }
                }

                // Tapping empty space toggles path editor
                Item {
                    width: Math.max(12, breadcrumbWell.width - 40)
                    height: parent.height
                    ForgivingTapHandler {
                        dragThreshold: root.ui.tapDragThreshold
                        onActivated: {
                            root.pathDraft = root._activeUri;
                            root.editingPath = true;
                        }
                    }
                }
            }

            TextInput {
                visible: root.editingPath
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                text: root.pathDraft
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.captionPx)
                onTextEdited: root.pathDraft = text
                onAccepted: {
                    root.editingPath = false;
                    if (root.service && root.pathDraft.trim().length > 0) {
                        root.service.navigateTo(root.pathDraft.trim(), true);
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

    // ==================== MAIN 3-MODE WORKSPACE ====================
    Item {
        id: workspaceArea
        anchors.top: navToolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true

        // Left Sidebar (sidebar or rail mode)
        FilesSidebar {
            id: leftSidebar
            objectName: "filesLeftSidebar"
            visible: root._isSidebar || root._isRail
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: root._isSidebar ? root.ui.sidebarW : (root._isRail ? root.ui.railW : 0)
            service: root.service
            compactRail: root._isRail
            ui: root.ui
            onLocationSelected: function(uri) {
                if (root.service) root.service.navigateTo(uri, true);
            }
            onConnectRequested: root.openConnectModal("opencloud")
            onEjectRequested: function(dev) {
                if (root.service) root.service.ejectMount(dev);
            }
            onRemoveBookmarkRequested: function(id) {
                if (root.service) root.service.removeBookmark(id);
            }
        }

        // Right Inspector (inline when sidebar + wide enough)
        FilesInspector {
            id: rightInspector
            objectName: "filesRightInspector"
            visible: root._showInlineInspector
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: visible ? root.ui.inspectorW : 0
            service: root.service
            ui: root.ui
            onCloseRequested: if (root.service) root.service.showInspector = false
            onOpenItemRequested: function(item) { root._activateItem(item); }
            onExtractRequested: function(item) { root.openExtractModal(item); }
            onCompressRequested: function(item) {
                root.openCompressModal(item && item.path ? [String(item.path)] : []);
            }
            onShareRequested: function(item) { root.openShareModal(item); }
            onTogglePinRequested: function(item) {
                if (root.service && item) {
                    root.service.toggleOpencloudPin(
                        String(item.driveId || "personal"),
                        String(item.relPath || item.name || ""),
                        !!item.pinned,
                        !!item.isDir
                    );
                }
            }
        }

        // Center Pane(s)
        Item {
            id: centerWorkspace
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: leftSidebar.visible ? leftSidebar.right : parent.left
            anchors.right: rightInspector.visible ? rightInspector.left : parent.right
            clip: true

            FilesPane {
                id: primaryPane
                objectName: "filesPrimaryPane"
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: root._splitActive ? Math.floor(parent.width / 2) : parent.width
                service: root.service
                isSecondary: false
                splitMode: root._splitActive
                isFocusedPane: !root._splitActive || root._activePane === "primary"
                compactMode: root._splitActive || root._isDrilldown
                pickerMode: root.pickerMode
                pickerFilter: root.pickerFilter
                ui: root.ui
                onPaneFocused: if (root.service) root.service.activePane = "primary"
                onItemFocused: function(item) {
                    if (root.service) {
                        root.service.activePane = "primary";
                        root.service.focusItem(item);
                    }
                }
                onItemActivated: function(item) {
                    if (root.service) root.service.activePane = "primary";
                    root._activateItem(item);
                }
                onExtractRequested: function(item) { root.openExtractModal(item); }
                onCompressRequested: function(srcs) { root.openCompressModal(srcs); }
                onShareRequested: function(item) { root.openShareModal(item); }
                onConnectRequested: root.openConnectModal("opencloud")
            }

            Rectangle {
                visible: root._splitActive
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: primaryPane.right
                width: 1
                color: Theme.hairlineOuter
            }

            FilesPane {
                id: secondaryPane
                objectName: "filesSecondaryPane"
                visible: root._splitActive
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: primaryPane.right
                anchors.leftMargin: 1
                anchors.right: parent.right
                service: root.service
                isSecondary: true
                splitMode: root._splitActive
                isFocusedPane: root._splitActive && root._activePane === "secondary"
                compactMode: true
                ui: root.ui
                onPaneFocused: if (root.service) root.service.activePane = "secondary"
                onItemFocused: function(item) {
                    if (root.service) {
                        root.service.activePane = "secondary";
                        root.service.focusItem(item);
                    }
                }
                onItemActivated: function(item) {
                    if (root.service) {
                        root.service.activePane = "secondary";
                        root._activateItem(item);
                    }
                }
            }
        }

        // Drilldown Overlay Drawer
        Item {
            visible: root._isDrilldown && root.showDrawer
            anchors.fill: parent
            z: 20

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.5)
                ForgivingTapHandler { onActivated: root.showDrawer = false }
            }

            FilesSidebar {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Math.min(root.ui.sidebarW, Math.max(220, parent.width - 40))
                service: root.service
                compactRail: false
                ui: root.ui
                onLocationSelected: function(uri) {
                    root.showDrawer = false;
                    if (root.service) root.service.navigateTo(uri, true);
                }
                onConnectRequested: {
                    root.showDrawer = false;
                    root.openConnectModal("opencloud");
                }
            }
        }

        // Sort & Hidden Popover
        Item {
            visible: root.showSortPopover
            anchors.fill: parent
            z: 25

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                ForgivingTapHandler { onActivated: root.showSortPopover = false }
            }

            ChamferSurface {
                objectName: "filesSortPopover"
                width: Math.min(280, Math.max(220, parent.width - 16))
                height: sortCol.implicitHeight + 20
                anchors.top: parent.top
                anchors.topMargin: 6
                anchors.right: parent.right
                anchors.rightMargin: 8
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintBase
                borderColor: Theme.hairlineOuter
                cornerNotch: true
                sparkColor: Theme.sparkAmber
                clip: true

                TapHandler { /* swallow */ }

                Column {
                    id: sortCol
                    x: 10
                    y: 10
                    width: Math.max(0, parent.width - 20)
                    spacing: 8

                    SegmentedChoiceRow {
                        width: parent.width
                        title: Strings.t("files.toolbar.sort", Config.locale)
                        currentValue: root.service ? root.service.sortBy : "name"
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "name", label: Strings.t("files.sort.name", Config.locale) },
                            { value: "size", label: Strings.t("files.sort.size", Config.locale) },
                            { value: "mtime", label: Strings.t("files.sort.mtime", Config.locale) },
                            { value: "type", label: Strings.t("files.sort.type", Config.locale) }
                        ]
                        onSelected: function(v) { if (root.service) root.service.sortBy = String(v); }
                    }

                    SegmentedChoiceRow {
                        width: parent.width
                        currentValue: root.service ? root.service.sortDir : "asc"
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "asc", label: Strings.t("files.sort.asc", Config.locale) },
                            { value: "desc", label: Strings.t("files.sort.desc", Config.locale) }
                        ]
                        onSelected: function(v) { if (root.service) root.service.sortDir = String(v); }
                    }

                    Row {
                        width: parent.width
                        spacing: 6
                        Text {
                            width: Math.max(0, parent.width - hiddenToggle.implicitWidth - 6)
                            anchors.verticalCenter: parent.verticalCenter
                            text: Strings.t("files.sort.showHidden", Config.locale)
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        InlayBadge {
                            id: hiddenToggle
                            text: (root.service && root.service.showHidden) ? "ON" : "OFF"
                            active: !!(root.service && root.service.showHidden)
                            fontPixelSize: Theme.px(root.ui.captionPx)
                            clickable: true
                            onClicked: {
                                if (root.service) {
                                    root.service.showHidden = !root.service.showHidden;
                                    root.service.refreshCurrent();
                                }
                            }
                        }
                    }
                }
            }
        }

        // Jobs Popover
        FilesJobsPopover {
            visible: root.showJobsPopover
            anchors.fill: parent
            z: 30
            service: root.service
            ui: root.ui
            onCloseRequested: root.showJobsPopover = false
        }

        // Archive Modals (Extract / Compress)
        FilesArchiveModals {
            visible: root.activeModal === "extract" || root.activeModal === "compress"
            anchors.fill: parent
            z: 35
            service: root.service
            mode: root.activeModal
            targetArchive: root.modalArchiveTarget
            targetSources: root.modalCompressSources
            ui: root.ui
            onCloseRequested: root.activeModal = ""
        }

        // Connect Modal
        FilesConnectModal {
            visible: root.activeModal === "connect"
            anchors.fill: parent
            z: 35
            service: root.service
            protocol: root.connectProtocol
            ui: root.ui
            onCloseRequested: root.activeModal = ""
        }

        // Share Modal
        FilesShareModal {
            visible: root.activeModal === "share"
            anchors.fill: parent
            z: 35
            service: root.service
            targetItem: root.modalShareTarget
            ui: root.ui
            onCloseRequested: root.activeModal = ""
        }

        // Toast strip
        ChamferSurface {
            visible: !!(root.service && root.service.toastText && root.service.toastText.length > 0)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34
            width: Math.min(parent.width - 24, toastLbl.implicitWidth + 24)
            height: root.ui.controlH
            chamferTL: false
            chamferTR: true
            chamferBL: false
            chamferBR: false
            chamferSize: Theme.chamferSm
            fillColor: Theme.chalkSurface
            borderColor: Theme.chalkSurface
            cornerNotch: true
            sparkColor: Theme.sparkAmber
            z: 40

            Text {
                id: toastLbl
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 16)
                text: root.service ? String(root.service.toastText || "") : ""
                color: Theme.inkOnChalk
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.captionPx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
    }

    function _activateItem(item) {
        if (!item || !root.service) return;
        const isDir = !!(item.isDir || String(item.kind || "").toLowerCase() === "folder");
        if (root._inArchive && root._activePane === "primary") {
            const arcPath = root._archiveInfo ? String(root._archiveInfo.archive || root._archiveInfo.path || "") : "";
            if (isDir && arcPath.length > 0) {
                root.service.enterArchive(arcPath, String(item.innerPath || item.name || ""));
            } else {
                root.service.focusItem(item);
            }
            return;
        }
        if (isDir) {
            const target = String(item.uri || item.path || "");
            if (target.length > 0) {
                root.service.navigateTo(target, true);
            }
            return;
        }
        if (root.pickerMode) {
            if (FilesAppModel.matchesPickerFilter(item, root.pickerFilter) && item.path) {
                root.filePicked(String(item.path));
            }
            return;
        }
        if (item.isArchive || FilesAppModel.isArchiveName(item.name)) {
            if (root._activePane === "primary" && FilesAppModel.detectScheme(root._activeUri) === "local" && item.path) {
                root.service.enterArchive(String(item.path), "");
                return;
            }
        }
        if (item.path) {
            root.service.openItemExternal(String(item.path));
        }
    }
}
