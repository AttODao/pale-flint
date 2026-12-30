pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/Strings.js" as Strings
import "../../core/FilesAppModel.js" as FilesAppModel
import "../../components"

// Mineral v2 Extract Archive & Create Archive (Compress) modals.
Item {
    id: root

    property var service: null
    property string mode: "" // "extract" | "compress"
    property var targetArchive: null // { archive, name, format, entryCount, unpackedBytes, encrypted, multiRoot }
    property var targetSources: []
    property var selectedInnerEntries: []
    property var ui: FilesAppModel.uiMetrics(false)

    signal closeRequested()

    // Extract form state
    property string extractDest: ""
    property bool smartFolder: true
    property string conflictPolicy: "ask" // "ask" | "overwrite" | "skip" | "rename"
    property string extractPassword: ""
    property bool openAfterExtract: true
    property bool extractOnlySelected: false

    // Compress form state
    property string archiveStem: "archive"
    property string archiveFormat: "tar.zst"
    property string archiveLevel: "normal"
    property bool encryptArchive: false
    property string compressPassword: ""
    property bool excludeJunk: true

    readonly property bool _supportsEncrypt: FilesAppModel.formatSupportsEncryption(root.archiveFormat)
    readonly property string _computedOutputName: FilesAppModel.archiveOutputFilename(root.archiveStem, root.archiveFormat)
    readonly property string _computedExtractOutDir: {
        const base = root.extractDest || (root.service ? String(root.service.currentUri || "/") : "/");
        const arcName = (root.targetArchive && (root.targetArchive.name || root.targetArchive.archive || root.targetArchive.path))
            ? String(root.targetArchive.name || root.targetArchive.archive || root.targetArchive.path)
            : "archive.tar.zst";
        const multi = root.targetArchive ? (root.targetArchive.multiRoot !== false) : true;
        return FilesAppModel.computeSmartExtractDir(base, arcName, multi, root.smartFolder);
    }

    readonly property int _cardW: Math.min(500, Math.max(260, root.width - 16))
    readonly property int _cardH: Math.min(560, Math.max(220, root.height - 16))

    onModeChanged: {
        if (mode === "extract") {
            const cur = root.service ? String(root.service.currentUri || "/") : "/";
            root.extractDest = FilesAppModel.detectScheme(cur) === "local" ? cur : "/tmp";
            root.extractPassword = "";
            root.extractOnlySelected = ListUtil.toArray(root.selectedInnerEntries).length > 0;
        } else if (mode === "compress") {
            const srcs = ListUtil.toArray(root.targetSources);
            if (srcs.length === 1 && srcs[0]) {
                root.archiveStem = String(srcs[0]).split("/").pop() || "archive";
            } else {
                root.archiveStem = "archive";
            }
            root.compressPassword = "";
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        ForgivingTapHandler { onActivated: root.closeRequested() }
    }

    ChamferSurface {
        id: modalBox
        objectName: root.mode === "compress" ? "filesCompressModalCard" : "filesExtractModalCard"
        width: root._cardW
        height: root._cardH
        anchors.centerIn: parent
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: Theme.chamferMd
        fillColor: Theme.flintBase
        borderColor: Theme.hairlineOuter
        insetHairline: true
        cornerNotch: true
        sparkColor: Theme.sparkAmber
        clip: true

        TapHandler { /* swallow backdrop tap */ }

        // Header
        Item {
            id: hdr
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.ui.navRowH + 10

            Text {
                anchors.left: parent.left
                anchors.leftMargin: root.ui.cardPad
                anchors.right: closeBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: root.mode === "compress"
                    ? Strings.t("files.archive.compressTitle", Config.locale)
                    : Strings.t("files.archive.extractTitle", Config.locale)
                color: Theme.chalkText
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(root.ui.titlePx)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            InlayBadge {
                id: closeBtn
                anchors.right: parent.right
                anchors.rightMargin: root.ui.cardPad
                anchors.verticalCenter: parent.verticalCenter
                text: "×"
                fontPixelSize: Theme.px(root.ui.bodyPx)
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

        // Scrollable form body
        Flickable {
            id: formFlick
            anchors.top: hdr.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: footBar.top
            contentWidth: width
            contentHeight: formCol.implicitHeight + root.ui.cardPad * 2
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

            Column {
                id: formCol
                x: root.ui.cardPad
                y: root.ui.cardPad
                width: Math.max(0, formFlick.width - root.ui.cardPad * 2)
                spacing: 10

                // ==================== EXTRACT MODE ====================
                Column {
                    visible: root.mode === "extract"
                    width: parent.width
                    spacing: 10

                    RecessedWell {
                        width: parent.width
                        height: extInfoRow.implicitHeight + 16
                        clip: true

                        Column {
                            id: extInfoRow
                            x: 8
                            y: 8
                            width: Math.max(0, parent.width - 16)
                            spacing: 4

                            Row {
                                width: parent.width
                                spacing: 6

                                InlayBadge {
                                    id: fmtBadge
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String((root.targetArchive && (root.targetArchive.format || root.targetArchive.archiveFormat)) || "ARCHIVE").toUpperCase()
                                    fontPixelSize: Theme.px(root.ui.captionPx)
                                    inactiveFillColor: Theme.sparkDim
                                    inactiveTextColor: Theme.sparkAmber
                                    borderColor: Theme.sparkAmber
                                }

                                Text {
                                    width: Math.max(0, parent.width - fmtBadge.implicitWidth - 6)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String((root.targetArchive && (root.targetArchive.name || root.targetArchive.archive || root.targetArchive.path)) || "archive")
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideMiddle
                                }
                            }

                            Text {
                                width: parent.width
                                text: "→ " + root._computedExtractOutDir
                                color: Theme.sparkAmber
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.monoSmallPx)
                                elide: Text.ElideMiddle
                            }
                        }
                    }

                    // Destination input
                    Column {
                        width: parent.width
                        spacing: 4

                        Text {
                            width: parent.width
                            text: Strings.t("files.archive.extractDest", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }

                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true

                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.extractDest
                                color: Theme.chalkText
                                selectionColor: Theme.sparkDim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.extractDest = text
                            }
                        }
                    }

                    // Smart extract toggle
                    ChamferSurface {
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
                                width: Math.max(0, parent.width - smartBtn.implicitWidth - 6)
                                anchors.verticalCenter: parent.verticalCenter
                                text: Strings.t("files.archive.smartFolder", Config.locale)
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                elide: Text.ElideRight
                            }

                            InlayBadge {
                                id: smartBtn
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.smartFolder ? "ON" : "OFF"
                                active: root.smartFolder
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                clickable: true
                                onClicked: root.smartFolder = !root.smartFolder
                            }
                        }
                    }

                    // Conflict policy
                    SegmentedChoiceRow {
                        width: parent.width
                        title: Strings.t("files.archive.conflictLabel", Config.locale)
                        currentValue: root.conflictPolicy
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "ask", label: Strings.t("files.archive.conflict.ask", Config.locale) },
                            { value: "overwrite", label: Strings.t("files.archive.conflict.overwrite", Config.locale) },
                            { value: "skip", label: Strings.t("files.archive.conflict.skip", Config.locale) },
                            { value: "rename", label: Strings.t("files.archive.conflict.rename", Config.locale) }
                        ]
                        onSelected: function(v) { root.conflictPolicy = String(v); }
                    }

                    // Conditional password field when encrypted
                    Column {
                        visible: !!(root.targetArchive && root.targetArchive.encrypted)
                        width: parent.width
                        spacing: 4

                        Text {
                            width: parent.width
                            text: Strings.t("files.archive.password", Config.locale)
                            color: Theme.sparkAmber
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }

                        RecessedWell {
                            width: parent.width
                            height: root.ui.controlH + 4
                            clip: true

                            TextInput {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                text: root.extractPassword
                                color: Theme.chalkText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                onTextEdited: root.extractPassword = text
                            }
                        }
                    }
                }

                // ==================== COMPRESS MODE ====================
                Column {
                    visible: root.mode === "compress"
                    width: parent.width
                    spacing: 10

                    // Filename + live extension preview
                    Column {
                        width: parent.width
                        spacing: 4

                        Text {
                            width: parent.width
                            text: Strings.t("files.archive.filename", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.captionPx)
                            elide: Text.ElideRight
                        }

                        Row {
                            width: parent.width
                            spacing: 6

                            RecessedWell {
                                width: Math.max(80, parent.width - extLiveBadge.implicitWidth - 6)
                                height: root.ui.controlH + 4
                                clip: true

                                TextInput {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.archiveStem
                                    color: Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(root.ui.bodyPx)
                                    onTextEdited: root.archiveStem = text
                                }
                            }

                            InlayBadge {
                                id: extLiveBadge
                                anchors.verticalCenter: parent.verticalCenter
                                text: "." + root.archiveFormat
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                inactiveFillColor: Theme.sparkDim
                                inactiveTextColor: Theme.sparkAmber
                                borderColor: Theme.sparkAmber
                            }
                        }
                    }

                    // Format selector (5 formats)
                    SegmentedChoiceRow {
                        width: parent.width
                        title: Strings.t("files.archive.format", Config.locale)
                        currentValue: root.archiveFormat
                        monospace: true
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "zip", label: "ZIP" },
                            { value: "tar.zst", label: "TAR.ZST" },
                            { value: "tar.gz", label: "TAR.GZ" },
                            { value: "7z", label: "7Z" },
                            { value: "tar.xz", label: "TAR.XZ" }
                        ]
                        onSelected: function(v) {
                            root.archiveFormat = String(v);
                            if (!FilesAppModel.formatSupportsEncryption(root.archiveFormat)) {
                                root.encryptArchive = false;
                            }
                        }
                    }

                    // Compression level (4 levels)
                    SegmentedChoiceRow {
                        width: parent.width
                        title: Strings.t("files.archive.level", Config.locale)
                        currentValue: root.archiveLevel
                        fontSize: Theme.px(root.ui.captionPx)
                        optionHeight: root.ui.controlH
                        options: [
                            { value: "store", label: Strings.t("files.archive.level.store", Config.locale) },
                            { value: "fast", label: Strings.t("files.archive.level.fast", Config.locale) },
                            { value: "normal", label: Strings.t("files.archive.level.normal", Config.locale) },
                            { value: "max", label: Strings.t("files.archive.level.max", Config.locale) }
                        ]
                        onSelected: function(v) { root.archiveLevel = String(v); }
                    }

                    // Password protection (AES-256) toggle for zip / 7z
                    ChamferSurface {
                        width: parent.width
                        height: root.ui.controlH + 6
                        opacity: root._supportsEncrypt ? 1.0 : 0.45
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
                                width: Math.max(0, parent.width - encBtn.implicitWidth - 6)
                                anchors.verticalCenter: parent.verticalCenter
                                text: Strings.t("files.archive.password", Config.locale)
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                elide: Text.ElideRight
                            }

                            InlayBadge {
                                id: encBtn
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.encryptArchive ? "ON" : "OFF"
                                active: root.encryptArchive
                                enabled: root._supportsEncrypt
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                clickable: root._supportsEncrypt
                                onClicked: root.encryptArchive = !root.encryptArchive
                            }
                        }
                    }

                    RecessedWell {
                        visible: root._supportsEncrypt && root.encryptArchive
                        width: parent.width
                        height: root.ui.controlH + 4
                        clip: true

                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            text: root.compressPassword
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(root.ui.bodyPx)
                            onTextEdited: root.compressPassword = text
                        }
                    }

                    // Exclude junk toggle
                    ChamferSurface {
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
                                width: Math.max(0, parent.width - junkBtn.implicitWidth - 6)
                                anchors.verticalCenter: parent.verticalCenter
                                text: Strings.t("files.archive.excludeJunk", Config.locale)
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(root.ui.bodyPx)
                                elide: Text.ElideRight
                            }

                            InlayBadge {
                                id: junkBtn
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.excludeJunk ? "ON" : "OFF"
                                active: root.excludeJunk
                                fontPixelSize: Theme.px(root.ui.captionPx)
                                clickable: true
                                onClicked: root.excludeJunk = !root.excludeJunk
                            }
                        }
                    }
                }
            }
        }

        // Footer bar
        Rectangle {
            id: footBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.ui.controlH + 16
            color: Theme.flintWell

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.hairlineInner
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: root.ui.cardPad
                anchors.rightMargin: root.ui.cardPad
                spacing: 8

                InlayBadge {
                    id: guardBadge
                    visible: root.width >= 400
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mode === "compress" ? "AES-256 / ZSTD" : "ZIP-SLIP GUARD"
                    fontPixelSize: Theme.px(Math.max(9, root.ui.captionPx - 1))
                    inactiveFillColor: Theme.flintPlate
                    inactiveTextColor: "#9EC4A6"
                    borderColor: "#2E4635"
                }

                Item {
                    width: Math.max(0, parent.width - (guardBadge.visible ? guardBadge.implicitWidth + 8 : 0) - runBtn.implicitWidth - 8)
                    height: 1
                }

                InlayBadge {
                    id: runBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: root.ui.controlH
                    text: root.mode === "compress"
                        ? Strings.t("files.archive.createBtn", Config.locale)
                        : Strings.t("files.archive.extractBtn", Config.locale)
                    active: true
                    activeFillColor: Theme.sparkAmber
                    activeTextColor: Theme.inkOnChalk
                    uppercase: false
                    fontPixelSize: Theme.px(root.ui.bodyPx)
                    clickable: true
                    onClicked: {
                        if (!root.service) {
                            root.closeRequested();
                            return;
                        }
                        if (root.mode === "extract") {
                            root.service.startExtractArchive({
                                archive: root.targetArchive ? String(root.targetArchive.archive || root.targetArchive.path || "") : "",
                                dest: root.extractDest,
                                smartFolder: root.smartFolder,
                                conflict: root.conflictPolicy,
                                password: root.extractPassword,
                                openAfter: root.openAfterExtract,
                                entries: root.extractOnlySelected ? ListUtil.toArray(root.selectedInnerEntries) : []
                            });
                        } else {
                            const base = String(root.service.currentUri || "/tmp").replace(/\/+$/, "");
                            root.service.startCreateArchive({
                                output: base + "/" + root._computedOutputName,
                                format: root.archiveFormat,
                                level: root.archiveLevel,
                                excludeJunk: root.excludeJunk,
                                password: (root._supportsEncrypt && root.encryptArchive) ? root.compressPassword : "",
                                sources: ListUtil.toArray(root.targetSources)
                            });
                        }
                        root.closeRequested();
                    }
                }
            }
        }
    }
}
