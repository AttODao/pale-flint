pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Architectural Mineral v2 right Inspector / Quick Preview panel.
Rectangle {
    id: root

    property var service: null
    property var ui: FilesAppModel.uiMetrics(false)

    signal closeRequested()
    signal openItemRequested(var item)
    signal extractRequested(var item)
    signal compressRequested(var item)
    signal shareRequested(var item)
    signal togglePinRequested(var item)

    readonly property color _steelBlue: "#8FB1D4"
    readonly property color _safeChalk: "#9EC4A6"

    readonly property var _item: root.service ? root.service.focusedItem : null
    readonly property var _preview: root.service ? root.service.previewData : null
    readonly property string _scheme: root.service ? FilesAppModel.detectScheme(root.service.currentUri) : "local"
    readonly property bool _isDir: !!(_item && (_item.isDir || String(_item.kind || "").toLowerCase() === "folder"))
    readonly property bool _isArchive: !!(_item && (_item.isArchive || FilesAppModel.isArchiveName(_item.name)))
    readonly property bool _isOpencloud: root._scheme === "opencloud"
    readonly property bool _isLocalImage: !!(_item
        && !_isDir
        && root._scheme === "local"
        && String(_item.path || "").length > 0
        && (String(_item.kind || "").toLowerCase() === "image" || FilesAppModel.isImageName(_item.name)))
    readonly property string _sha256: root.service ? String(root.service.sha256Value || "") : ""
    readonly property bool _shaLoading: !!(root.service && root.service.sha256Loading)

    color: Theme.flintWell
    clip: true

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 1
        color: Theme.hairlineOuter
        z: 2
    }

    // Header
    Item {
        id: headRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.leftMargin: 1
        anchors.right: parent.right
        height: Math.max(root.ui.navRowH + 4, root.ui.controlH + 8)

        Text {
            anchors.left: parent.left
            anchors.leftMargin: root.ui.cardPad
            anchors.right: closeBtn.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: Strings.t("files.inspector.title", Config.locale)
            color: Theme.flintTextMuted
            font.family: Theme.fontMono
            font.pixelSize: Theme.px(root.ui.captionPx)
            font.weight: Font.DemiBold
            font.letterSpacing: 1.0
            elide: Text.ElideRight
        }

        InlayBadge {
            id: closeBtn
            objectName: "filesInspectorCloseBtn"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: root.ui.controlH
            height: root.ui.controlH
            text: "×"
            fontPixelSize: Theme.px(root.ui.iconPx)
            horizontalPadding: 0
            verticalPadding: 0
            tapDragThreshold: root.ui.tapDragThreshold
            clickable: true
            onClicked: root.closeRequested()
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.hairlineInner
        }
    }

    Flickable {
        id: inspFlick
        anchors.top: headRow.bottom
        anchors.left: parent.left
        anchors.leftMargin: 1
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: inspCol.implicitHeight + root.ui.cardPad * 2
        clip: true
        boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

        Column {
            id: inspCol
            x: root.ui.cardPad
            y: root.ui.cardPad
            width: Math.max(0, inspFlick.width - root.ui.cardPad * 2)
            spacing: 10

            Text {
                visible: !root._item
                width: parent.width
                topPadding: 24
                horizontalAlignment: Text.AlignHCenter
                text: Strings.t("files.inspector.empty", Config.locale)
                color: Theme.flintTextMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.bodyPx)
                wrapMode: Text.Wrap
            }

            // Visual preview RecessedWell
            RecessedWell {
                visible: !!root._item
                width: parent.width
                height: root._isLocalImage ? 168 : 112
                clip: true

                Column {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    Text {
                        width: parent.width
                        text: {
                            if (root._isArchive) return Strings.t("files.inspector.archiveStats", Config.locale);
                            return Strings.t("files.inspector.preview", Config.locale);
                        }
                        color: root._isArchive ? Theme.sparkAmber : (root._isOpencloud ? root._steelBlue : Theme.flintTextMuted)
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Image {
                        id: imagePreview
                        objectName: "filesInspectorImagePreview"
                        visible: root._isLocalImage && status !== Image.Error
                        width: parent.width
                        height: Math.max(0, parent.height - 24)
                        source: root._isLocalImage ? ("file://" + String(root._item.path)) : ""
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Text {
                        visible: !root._isArchive && (!root._isLocalImage || imagePreview.status === Image.Error)
                        width: parent.width
                        height: Math.max(0, parent.height - 24)
                        text: {
                            if (root._preview && root._preview.previewKind === "text" && root._preview.text) {
                                return String(root._preview.text).slice(0, 260);
                            }
                            if (root._preview && root._preview.previewKind === "image") {
                                return String(root._preview.imageFormat || "IMG").toUpperCase()
                                    + " · " + (Number(root._preview.imageWidth) || 0)
                                    + " × " + (Number(root._preview.imageHeight) || 0);
                            }
                            if (root._item) {
                                return String(root._item.mime || root._item.kind || "file");
                            }
                            return "";
                        }
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        clip: true
                    }

                    Column {
                        visible: root._isArchive
                        width: parent.width
                        spacing: 6

                        Text {
                            width: parent.width
                            text: {
                                const fmt = String((root._item && root._item.archiveFormat) || "ARCHIVE").toUpperCase();
                                const sz = FilesAppModel.formatBytes(Number(root._item && root._item.sizeBytes) || 0);
                                return fmt + " · " + sz;
                            }
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }

                        SegmentedMeter {
                            width: parent.width
                            height: 8
                            segments: 10
                            value: Math.max(0.1, Math.min(1.0, (Number(root._item && root._item.ratioPercent) || 64) / 100.0))
                            fillColor: Theme.sparkAmber
                            emptyColor: Theme.hairlineOuter
                        }
                    }
                }
            }

            // Filename & kind
            Text {
                visible: !!root._item
                width: parent.width
                text: root._item ? String(root._item.name || "") : ""
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.titlePx)
                font.weight: Font.DemiBold
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // Primary 2-button action row
            Row {
                visible: !!root._item
                width: parent.width
                spacing: 6

                readonly property int btnW: Math.max(40, Math.floor((width - 6) / 2))

                InlayBadge {
                    width: parent.btnW
                    height: root.ui.controlH
                    maxWidth: parent.btnW
                    text: Strings.t("files.action.open", Config.locale)
                    active: true
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: true
                    onClicked: if (root._item) root.openItemRequested(root._item)
                }

                InlayBadge {
                    width: parent.btnW
                    height: root.ui.controlH
                    maxWidth: parent.btnW
                    text: root._isArchive
                        ? Strings.t("files.action.extract", Config.locale)
                        : (root._isOpencloud
                            ? Strings.t("files.action.share", Config.locale)
                            : Strings.t("files.action.compress", Config.locale))
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    inactiveFillColor: Theme.flintPlate
                    inactiveTextColor: root._isArchive ? Theme.sparkAmber : (root._isOpencloud ? root._steelBlue : Theme.chalkText)
                    borderColor: root._isArchive ? Theme.sparkDim : Theme.controlBorder
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: true
                    onClicked: {
                        if (!root._item) return;
                        if (root._isArchive) root.extractRequested(root._item);
                        else if (root._isOpencloud) root.shareRequested(root._item);
                        else root.compressRequested(root._item);
                    }
                }
            }

            // OpenCloud offline pin toggle
            ChamferSurface {
                visible: !!root._item && root._isOpencloud
                width: parent.width
                height: root.ui.controlH + 6
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintPlate
                borderColor: Theme.hairlineOuter

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        width: Math.max(0, parent.width - pinToggleBadge.implicitWidth - 6)
                        anchors.verticalCenter: parent.verticalCenter
                        text: Strings.t("files.action.pinOffline", Config.locale)
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(root.ui.bodyPx)
                        elide: Text.ElideRight
                    }

                    InlayBadge {
                        id: pinToggleBadge
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root._item && root._item.pinned) ? "ON" : "OFF"
                        active: !!(root._item && root._item.pinned)
                        fontPixelSize: Theme.px(root.ui.captionPx)
                        insideFlickable: true
                        tapDragThreshold: root.ui.tapDragThreshold
                        clickable: true
                        onClicked: if (root._item) root.togglePinRequested(root._item)
                    }
                }
            }

            // Tabular metadata card
            ChamferSurface {
                visible: !!root._item
                width: parent.width
                height: metaCol.implicitHeight + 16
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.flintPlate
                borderColor: Theme.hairlineOuter

                Column {
                    id: metaCol
                    x: 8
                    y: 8
                    width: Math.max(0, parent.width - 16)
                    spacing: 5

                    Text {
                        width: parent.width
                        text: Strings.t("files.inspector.details", Config.locale)
                        color: Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.captionPx)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Row {
                        width: parent.width
                        spacing: 6
                        Text {
                            width: Math.floor(parent.width * 0.4)
                            text: Strings.t("files.col.size", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        Text {
                            width: Math.max(0, parent.width - Math.floor(parent.width * 0.4) - 6)
                            horizontalAlignment: Text.AlignRight
                            text: FilesAppModel.formatBytes(Number(root._item && root._item.sizeBytes) || 0)
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 6
                        Text {
                            width: Math.floor(parent.width * 0.4)
                            text: Strings.t("files.col.modified", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        Text {
                            width: Math.max(0, parent.width - Math.floor(parent.width * 0.4) - 6)
                            horizontalAlignment: Text.AlignRight
                            text: String((root._item && root._item.mtimeText) || "-")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        visible: !!(root._item && root._item.perms)
                        width: parent.width
                        spacing: 6
                        Text {
                            width: Math.floor(parent.width * 0.4)
                            text: Strings.t("files.inspector.perms", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }
                        Text {
                            width: Math.max(0, parent.width - Math.floor(parent.width * 0.4) - 6)
                            horizontalAlignment: Text.AlignRight
                            text: String((root._item && root._item.perms) || "")
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.monoSmallPx)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        visible: root._sha256.length > 0
                        width: parent.width
                        text: "SHA-256: " + root._sha256
                        color: root._safeChalk
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(root.ui.monoSmallPx)
                        elide: Text.ElideMiddle
                    }
                }
            }

            // Secondary actions
            Column {
                visible: !!root._item
                width: parent.width
                spacing: 6

                InlayBadge {
                    width: parent.width
                    height: root.ui.controlH
                    maxWidth: parent.width
                    text: Strings.t("files.action.copyPath", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: true
                    onClicked: {
                        if (root.service && root._item) {
                            root.service.copyTextToClipboard(String(root._item.path || root._item.innerPath || root._item.name || ""));
                        }
                    }
                }

                InlayBadge {
                    visible: root._scheme === "local" && !root._isDir
                    width: parent.width
                    height: root.ui.controlH
                    maxWidth: parent.width
                    text: root._shaLoading ? "SHA-256..." : Strings.t("files.inspector.computeSha", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: !root._shaLoading
                    onClicked: {
                        if (root.service && root._item && root._item.path) {
                            root.service.computeSha256(String(root._item.path));
                        }
                    }
                }

                InlayBadge {
                    visible: root._scheme === "local"
                    width: parent.width
                    height: root.ui.controlH
                    maxWidth: parent.width
                    text: Strings.t("files.action.openTerminal", Config.locale)
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    insideFlickable: true
                    tapDragThreshold: root.ui.tapDragThreshold
                    clickable: true
                    onClicked: {
                        if (root.service) {
                            const dir = (root._isDir && root._item && root._item.path)
                                ? String(root._item.path)
                                : String(root.service.currentUri || "");
                            root.service.openInTerminal(dir);
                        }
                    }
                }
            }
        }
    }
}
