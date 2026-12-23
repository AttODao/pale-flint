pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/SysmonAppModel.js" as SysmonAppModel
import "../../components"

// Cleanup tab: presets, sticky amber summary/dry-run/execution card,
// and 3 safety-tiered groups (SAFE, SYSTEM / NIX with policy selector, REVIEW).
Column {
    id: root

    property var service: null
    property string paneMode: "sidebar"
    property var selectedMap: ({})
    property bool _selectionInitialized: false
    property bool _downloadsExpanded: false
    property var selectedDownloadFiles: ({})

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property var ui: SysmonAppModel.uiMetrics(isTabletContext)

    spacing: root.ui.sectionGap

    readonly property var _items: root.service ? ListUtil.toArray(root.service.cleanupItems) : []
    readonly property string _phase: root.service ? String(root.service.cleanupPhase || "idle") : "idle"
    readonly property bool _running: !!(root.service && root.service.cleanupRunning)
    readonly property int _nixGen: root.service ? (Number(root.service.nixGeneration) || 0) : 0
    readonly property string _nixPolicy: root.service ? String(root.service.nixPolicy || "7d") : "7d"
    readonly property var _logLines: root.service ? ListUtil.toArray(root.service.cleanupLogLines) : []

    readonly property var _summary: SysmonAppModel.summarizeCleanupSelection(root._items, root.selectedMap)
    readonly property var _dryRunLines: SysmonAppModel.formatDryRunLines(root._items, root.selectedMap, root._nixGen)

    readonly property var _safeItems: _itemsByGroup("safe")
    readonly property var _systemItems: _itemsByGroup("system")
    readonly property var _reviewItems: _itemsByGroup("review")

    function _itemsByGroup(grp) {
        const out = [];
        for (let i = 0; i < root._items.length; i++) {
            if (root._items[i] && String(root._items[i].group || "") === grp) {
                out.push(root._items[i]);
            }
        }
        return out;
    }

    function _initSelectionIfNeeded() {
        if (root._items.length === 0) return;
        if (!root._selectionInitialized) {
            root.selectedMap = SysmonAppModel.defaultSelectionMap(root._items);
            root._selectionInitialized = true;
        }
    }

    function applyPreset(preset) {
        root.selectedMap = SysmonAppModel.applyCleanupPreset(root._items, preset);
        root._selectionInitialized = true;
    }

    function toggleItem(id, available) {
        if (!available || root._running) return;
        const next = {};
        for (let k in root.selectedMap) {
            if (Object.prototype.hasOwnProperty.call(root.selectedMap, k)) {
                next[k] = root.selectedMap[k];
            }
        }
        next[String(id)] = !next[String(id)];
        root.selectedMap = next;
    }

    function toggleDownloadFile(name) {
        const next = {};
        for (let k in root.selectedDownloadFiles) {
            if (Object.prototype.hasOwnProperty.call(root.selectedDownloadFiles, k)) {
                next[k] = root.selectedDownloadFiles[k];
            }
        }
        next[String(name)] = !next[String(name)];
        root.selectedDownloadFiles = next;
    }

    function _selectedIdsList() {
        const out = [];
        const sel = root._summary.selectedItems || [];
        for (let i = 0; i < sel.length; i++) {
            if (sel[i] && sel[i].id) out.push(String(sel[i].id));
        }
        return out;
    }

    function _selectedDownloadFilesList() {
        const out = [];
        for (let k in root.selectedDownloadFiles) {
            if (Object.prototype.hasOwnProperty.call(root.selectedDownloadFiles, k) && root.selectedDownloadFiles[k]) {
                out.push(k);
            }
        }
        return out;
    }

    on_ItemsChanged: _initSelectionIfNeeded()
    Component.onCompleted: _initSelectionIfNeeded()

    // 1. Preset Chips + Rescan
    Flow {
        id: presetFlow
        width: parent.width
        spacing: root.isTabletContext ? 8 : 6

        Repeater {
            model: [
                { id: "safe", key: "sysmon.cleanup.preset.safe" },
                { id: "recommended", key: "sysmon.cleanup.preset.recommended" },
                { id: "none", key: "sysmon.cleanup.preset.none" }
            ]

            delegate: InlayBadge {
                id: presetBtn
                required property var modelData
                maxWidth: Math.max(60, presetFlow.width)
                height: Math.max(root.ui.controlH, implicitHeight)
                text: Strings.t(presetBtn.modelData.key, Config.locale)
                uppercase: false
                active: false
                clickable: !root._running
                enabled: !root._running
                fontPixelSize: Theme.px(root.ui.bodyPx)
                horizontalPadding: root.ui.badgePadH
                verticalPadding: root.ui.badgePadV
                onClicked: root.applyPreset(presetBtn.modelData.id)
            }
        }

        InlayBadge {
            maxWidth: Math.max(60, presetFlow.width)
            height: Math.max(root.ui.controlH, implicitHeight)
            text: Strings.t("sysmon.refresh", Config.locale)
            uppercase: false
            active: false
            clickable: !root._running && !(root.service && root.service.cleanupScanning)
            enabled: !root._running && !(root.service && root.service.cleanupScanning)
            fontPixelSize: Theme.px(root.ui.bodyPx)
            horizontalPadding: root.ui.badgePadH
            verticalPadding: root.ui.badgePadV
            onClicked: {
                if (root.service && typeof root.service.scanCleanup === "function") {
                    root.service.scanCleanup();
                }
            }
        }
    }

    // 2. Sticky Execution Summary + Inline Dry-Run Confirmation + Live NDJSON Log Card
    ChamferSurface {
        id: execCard
        objectName: "sysmonCleanupExecCard"
        width: parent.width
        implicitHeight: execCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: root._phase === "error" ? Theme.dangerOxide : Theme.sparkAmber
        borderWidth: Theme.borderWidth
        cornerNotch: true
        sparkColor: root._phase === "error" ? Theme.dangerOxide : Theme.sparkAmber

        Column {
            id: execCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: 10

            // Summary header
            Flow {
                width: parent.width
                spacing: 10

                Column {
                    width: Math.max(100, execCol.width >= (root.isTabletContext ? 460 : 380) ? (execCol.width - previewBtn.implicitWidth - 14) : execCol.width)
                    spacing: 2

                    Text {
                        width: parent.width
                        text: "+ " + SysmonAppModel.formatBytes(root._summary.totalBytes)
                        color: Theme.sparkAmber
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.kpiPx)
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: root._summary.selectedCount > 0
                            ? (root._summary.selectedCount + " · "
                                + (root._summary.needsPolkit
                                    ? Strings.t("sysmon.cleanup.needsPolkit", Config.locale)
                                    : "user-only"))
                            : Strings.t("sysmon.cleanup.nothingSelected", Config.locale)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        wrapMode: Text.Wrap
                    }
                }

                InlayBadge {
                    id: previewBtn
                    objectName: "sysmonCleanupPreviewBtn"
                    visible: root._phase === "idle" || root._phase === "done" || root._phase === "error" || root._phase === "cancelled"
                    maxWidth: Math.max(80, execCol.width)
                    height: Math.max(root.ui.controlH, implicitHeight)
                    text: Strings.t("sysmon.cleanup.previewBtn", Config.locale)
                    uppercase: false
                    active: root._summary.selectedCount > 0
                    showCornerNotch: true
                    clickable: root._summary.selectedCount > 0 && !root._running
                    enabled: root._summary.selectedCount > 0 && !root._running
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    horizontalPadding: root.ui.badgePadH
                    verticalPadding: root.ui.badgePadV
                    activeFillColor: Theme.sparkAmber
                    activeTextColor: Theme.inkOnChalk
                    borderColor: root._summary.selectedCount > 0 ? Theme.sparkAmber : Theme.hairlineOuter
                    onClicked: {
                        if (root.service && typeof root.service.setCleanupPhase === "function") {
                            root.service.setCleanupPhase("confirm");
                        }
                    }
                }
            }

            // Inline Dry-Run Confirmation Panel
            RecessedWell {
                id: confirmPanel
                objectName: "sysmonCleanupConfirmPanel"
                visible: root._phase === "confirm"
                width: parent.width
                implicitHeight: confirmCol.implicitHeight + (root.isTabletContext ? 24 : 16)
                height: visible ? implicitHeight : 0
                clip: true
                topBorderColor: Theme.sparkAmber
                bottomBorderColor: Theme.sparkDim

                Column {
                    id: confirmCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: root.isTabletContext ? 12 : 8
                    spacing: root.isTabletContext ? 8 : 6

                    Text {
                        width: parent.width
                        text: Strings.t("sysmon.cleanup.confirmTitle", Config.locale)
                        color: Theme.sparkAmber
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.titlePx)
                        font.weight: Font.Bold
                        wrapMode: Text.Wrap
                    }

                    Text {
                        width: parent.width
                        text: Strings.t("sysmon.cleanup.confirmBody", Config.locale)
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        wrapMode: Text.Wrap
                    }

                    Repeater {
                        model: root._dryRunLines

                        delegate: Text {
                            required property var modelData
                            width: confirmCol.width
                            text: String(modelData || "")
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            wrapMode: Text.WrapAnywhere
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        InlayBadge {
                            objectName: "sysmonCleanupCancelBtn"
                            maxWidth: Math.max(80, confirmCol.width)
                            height: Math.max(root.ui.controlH, implicitHeight)
                            text: Strings.t("cancel", Config.locale)
                            uppercase: false
                            active: false
                            clickable: true
                            fontPixelSize: Theme.px(root.ui.bodyPx)
                            horizontalPadding: root.ui.badgePadH
                            verticalPadding: root.ui.badgePadV
                            onClicked: {
                                if (root.service && typeof root.service.resetCleanupPhase === "function") {
                                    root.service.resetCleanupPhase();
                                }
                            }
                        }

                        InlayBadge {
                            objectName: "sysmonCleanupExecuteBtn"
                            maxWidth: Math.max(80, confirmCol.width)
                            height: Math.max(root.ui.controlH, implicitHeight)
                            text: Strings.t("sysmon.cleanup.executeBtn", Config.locale)
                                + " (" + SysmonAppModel.formatBytes(root._summary.totalBytes) + ")"
                            uppercase: false
                            active: false
                            clickable: root._summary.selectedCount > 0
                            enabled: root._summary.selectedCount > 0
                            fontPixelSize: Theme.px(root.ui.bodyPx)
                            horizontalPadding: root.ui.badgePadH
                            verticalPadding: root.ui.badgePadV
                            inactiveFillColor: Theme.dangerFill
                            inactiveTextColor: Theme.dangerFg
                            borderColor: Theme.dangerOxide
                            onClicked: {
                                if (root.service && typeof root.service.runCleanup === "function") {
                                    root.service.runCleanup(root._selectedIdsList(), root._selectedDownloadFilesList());
                                }
                            }
                        }
                    }
                }
            }

            // Live Execution Progress & Completion Log
            RecessedWell {
                id: logPanel
                objectName: "sysmonCleanupLogPanel"
                visible: root._phase === "running" || root._phase === "done" || root._phase === "error" || root._phase === "cancelled"
                width: parent.width
                implicitHeight: logCol.implicitHeight + (root.isTabletContext ? 24 : 16)
                height: visible ? implicitHeight : 0
                clip: true

                Column {
                    id: logCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: root.isTabletContext ? 12 : 8
                    spacing: 4

                    Text {
                        width: parent.width
                        text: root._phase === "running"
                            ? Strings.t("sysmon.cleanup.running", Config.locale)
                            : (root._phase === "done"
                                ? Strings.t("sysmon.cleanup.done", Config.locale, {
                                    size: SysmonAppModel.formatBytes(root.service ? root.service.cleanupLastFreedBytes : 0)
                                })
                                : (root._phase === "cancelled"
                                    ? Strings.t("sysmon.cleanup.cancelled", Config.locale)
                                    : Strings.t("sysmon.cleanup.partialError", Config.locale, {
                                        failed: root.service ? (Number(root.service.cleanupFailedCount) || 1) : 1
                                    })))
                        color: root._phase === "error" ? Theme.dangerOxide : Theme.sparkAmber
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.titlePx)
                        font.weight: Font.Bold
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: root._phase === "error" && !!(root.service && String(root.service.lastError || "").length > 0)
                        width: parent.width
                        text: root.service ? String(root.service.lastError || "") : ""
                        color: Theme.dangerFg
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        wrapMode: Text.WrapAnywhere
                    }

                    Repeater {
                        model: root._logLines.slice(-12)

                        delegate: Text {
                            required property var modelData
                            width: logCol.width
                            text: String(modelData || "")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }
            }
        }
    }

    // Helper Component for a single cleanup item row
    Component {
        id: cleanupItemDelegate

        Rectangle {
            id: itemRow
            property var itemData: ({})
            readonly property string itemId: String(itemData.id || "")
            readonly property bool avail: !!itemData.available
            readonly property bool checked: !!(avail && root.selectedMap[itemId])
            readonly property var previewFiles: ListUtil.toArray(itemData.previewFiles)
            readonly property int _estW: root.isTabletContext ? 92 : 74

            width: parent ? parent.width : 200
            implicitHeight: Math.max(root.isTabletContext ? 64 : 46, itemCol.implicitHeight + (root.isTabletContext ? 20 : 14))
            height: implicitHeight
            radius: 0
            clip: true
            color: checked ? Theme.surfaceHigh : Theme.flintWell
            border.width: 1
            border.color: checked ? Theme.sparkAmber : Theme.hairlineInner
            opacity: avail ? 1.0 : 0.48

            Column {
                id: itemCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.isTabletContext ? 10 : 7
                spacing: root.isTabletContext ? 6 : 4

                Row {
                    width: parent.width
                    spacing: root.isTabletContext ? 10 : 8

                    // Square architectural checkbox
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.ui.checkboxSize
                        height: root.ui.checkboxSize
                        radius: 0
                        color: itemRow.checked ? Theme.sparkAmber : Theme.flintBase
                        border.width: 1
                        border.color: itemRow.checked ? Theme.sparkAmber : Theme.controlBorder

                        Text {
                            anchors.centerIn: parent
                            visible: itemRow.checked
                            text: "✓"
                            color: Theme.inkOnChalk
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.weight: Font.Bold
                        }
                    }

                    Column {
                        width: Math.max(60, parent.width - root.ui.checkboxSize - itemRow._estW - (root.isTabletContext ? 20 : 16))
                        spacing: 2

                        Text {
                            width: parent.width
                            text: Strings.t("sysmon.cleanup.item." + itemRow.itemId, Config.locale)
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(root.ui.titlePx)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: String(itemRow.itemData.pathSummary || "")
                                + (itemRow.itemData.needsPolkit ? " · pkexec" : "")
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: itemRow._estW
                        horizontalAlignment: Text.AlignRight
                        text: SysmonAppModel.formatBytes(Number(itemRow.itemData.estimatedBytes) || 0)
                        color: itemRow.checked ? Theme.sparkAmber : Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }
                }

                // Expandable preview files list for REVIEW Downloads item
                Column {
                    visible: itemRow.itemId === "downloads" && itemRow.previewFiles.length > 0
                    width: parent.width
                    spacing: root.isTabletContext ? 6 : 3

                    Repeater {
                        model: itemRow.previewFiles.slice(0, 6)

                        delegate: Row {
                            id: dlRow
                            required property var modelData
                            readonly property string fName: String(dlRow.modelData.name || "")
                            readonly property bool fChecked: !!root.selectedDownloadFiles[fName]
                            readonly property int _dlSizeW: root.isTabletContext ? 84 : 68
                            width: itemCol.width
                            height: root.isTabletContext ? 32 : 20
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(40, parent.width - dlRow._dlSizeW - 6)
                                text: (dlRow.fChecked ? "[x] " : "[ ] ") + dlRow.fName
                                color: dlRow.fChecked ? Theme.sparkAmber : Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                elide: Text.ElideMiddle
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: dlRow._dlSizeW
                                horizontalAlignment: Text.AlignRight
                                text: SysmonAppModel.formatBytes(Number(dlRow.modelData.bytes) || 0)
                                color: Theme.flintTextMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.toggleDownloadFile(dlRow.fName)
                            }
                        }
                    }
                }
            }

            TapHandler {
                enabled: itemRow.avail && !root._running
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.toggleItem(itemRow.itemId, itemRow.avail)
            }
        }
    }

    // 3. SAFE Group
    ChamferSurface {
        width: parent.width
        implicitHeight: safeCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: safeCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: root.isTabletContext ? 8 : 6

            Text {
                width: parent.width
                text: Strings.t("sysmon.cleanup.group.safe", Config.locale)
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.Bold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: root._safeItems
                delegate: Loader {
                    required property var modelData
                    width: safeCol.width
                    sourceComponent: cleanupItemDelegate
                    onLoaded: item.itemData = modelData
                    onModelDataChanged: if (item) item.itemData = modelData
                }
            }
        }
    }

    // 4. SYSTEM / NIX Group (with Nix retention policy selector)
    ChamferSurface {
        width: parent.width
        implicitHeight: sysCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: sysCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: root.isTabletContext ? 10 : 8

            Text {
                width: parent.width
                text: Strings.t("sysmon.cleanup.group.system", Config.locale)
                    + (root._nixGen > 0 ? ("  ·  GEN #" + root._nixGen) : "")
                color: Theme.sparkAmber
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.Bold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            SegmentedChoiceRow {
                width: parent.width
                title: Strings.t("sysmon.cleanup.nixPolicy", Config.locale)
                currentValue: root._nixPolicy
                optionHeight: root.ui.controlH
                fontSize: Theme.px(root.ui.bodyPx)
                accentBorder: true
                options: [
                    { value: "7d", label: Strings.t("sysmon.cleanup.nixPolicy.7d", Config.locale) },
                    { value: "14d", label: Strings.t("sysmon.cleanup.nixPolicy.14d", Config.locale) },
                    { value: "keep3", label: Strings.t("sysmon.cleanup.nixPolicy.keep3", Config.locale) }
                ]
                onSelected: function(val) {
                    if (root.service && typeof root.service.setNixPolicy === "function") {
                        root.service.setNixPolicy(String(val));
                    }
                }
            }

            Repeater {
                model: root._systemItems
                delegate: Loader {
                    required property var modelData
                    width: sysCol.width
                    sourceComponent: cleanupItemDelegate
                    onLoaded: item.itemData = modelData
                    onModelDataChanged: if (item) item.itemData = modelData
                }
            }
        }
    }

    // 5. REVIEW Group
    ChamferSurface {
        width: parent.width
        implicitHeight: revCol.implicitHeight + root.ui.cardPad * 2
        height: implicitHeight
        clip: true
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        borderWidth: Theme.borderWidth
        insetHairline: true

        Column {
            id: revCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.ui.cardPad
            spacing: root.isTabletContext ? 8 : 6

            Text {
                width: parent.width
                text: Strings.t("sysmon.cleanup.group.review", Config.locale)
                color: Theme.dangerOxide
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(root.ui.sectionPx)
                font.weight: Font.Bold
                font.letterSpacing: 0.8
                elide: Text.ElideRight
            }

            Repeater {
                model: root._reviewItems
                delegate: Loader {
                    required property var modelData
                    width: revCol.width
                    sourceComponent: cleanupItemDelegate
                    onLoaded: item.itemData = modelData
                    onModelDataChanged: if (item) item.itemData = modelData
                }
            }
        }
    }
}
