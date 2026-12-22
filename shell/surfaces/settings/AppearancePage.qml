pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ThemeTokens.js" as ThemeTokens
import "../../core/WallpaperModel.js" as WallpaperModel
import "../../components"

// Category 4: Appearance (dark-only, zero Light Mode toggle, zero unwired placebo controls).
// Legacy Corner Style & Surface Opacity controls are hidden when Theme.isMineral === true.
Column {
    id: root

    property var ctx: ({})
    property string highlightItemId: ""
    property int _cfgRev: 0

    readonly property var wallpaperSvc: (ctx && ctx.wallpaperService) ? ctx.wallpaperService : null
    readonly property string wallpaperMode: (Config.wallpaper && Config.wallpaper.mode === "builtin")
        ? "builtin"
        : "external"
    readonly property string wallpaperPath: WallpaperModel.normalizeLocalPath(
        (Config.wallpaper && Config.wallpaper.path) ? Config.wallpaper.path : "",
        Config.homeDir
    )
    readonly property string wallpaperSourceUrl: WallpaperModel.toImageSourceUrl(
        root.wallpaperPath,
        Config.homeDir
    )
    readonly property string nixDefaultWallpaperPath: {
        void root._cfgRev;
        return WallpaperModel.normalizeLocalPath(
            Config.nixBaseValue("wallpaper.path") || "",
            Config.homeDir
        );
    }
    readonly property var galleryItems: {
        void root._cfgRev;
        if (root.wallpaperSvc && ListUtil.isListLike(root.wallpaperSvc.galleryItems)) {
            const list = ListUtil.toArray(root.wallpaperSvc.galleryItems);
            if (list.length > 0) return list;
        }
        return WallpaperModel.mergeGalleryEntries(
            [],
            root.wallpaperPath,
            root.nixDefaultWallpaperPath,
            Config.homeDir,
            WallpaperModel.MAX_GALLERY_ITEMS
        );
    }

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    Component.onCompleted: {
        if (root.wallpaperSvc
                && typeof root.wallpaperSvc.scanGallery === "function"
                && (!ListUtil.isListLike(root.wallpaperSvc.galleryItems) || root.wallpaperSvc.galleryItems.length === 0)) {
            root.wallpaperSvc.scanGallery();
        }
    }

    function _applyWallpaperPath(path) {
        const normalized = WallpaperModel.normalizeLocalPath(path, Config.homeDir);
        if (normalized.length === 0) return;
        if (root.wallpaperSvc && typeof root.wallpaperSvc.setWallpaper === "function") {
            root.wallpaperSvc.setWallpaper(normalized);
        } else {
            Config.setStateValue("wallpaper.path", normalized);
            if (Config.wallpaper && Config.wallpaper.mode !== "builtin") {
                Config.setStateValue("wallpaper.mode", "builtin");
            }
        }
    }

    function _clearWallpaper() {
        if (root.wallpaperSvc && typeof root.wallpaperSvc.clearWallpaper === "function") {
            root.wallpaperSvc.clearWallpaper();
        } else {
            Config.setStateValue("wallpaper.path", "");
        }
    }

    function _setWallpaperMode(nextMode) {
        const mode = String(nextMode || "");
        if (root.wallpaperSvc && typeof root.wallpaperSvc.setMode === "function") {
            root.wallpaperSvc.setMode(mode);
        } else {
            Config.setStateValue("wallpaper.mode", mode);
        }
    }

    spacing: 16

    // Dark-only theme indicator
    RecessedWell {
        width: parent.width
        height: 38
        clip: true
        fillColor: Theme.flintWell

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 0
                color: Theme.sparkAmber
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - 14)
                elide: Text.ElideRight
                text: Theme.isMineral
                    ? "ARCHITECTURAL MINERAL // DARK"
                    : (Theme.preset.toUpperCase() + " // DARK")
                color: Theme.chalkText
                font.family: Theme.fontMono
                font.pixelSize: Theme.px(11)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }
        }
    }

    SettingSection {
        width: parent.width
        title: "WALLPAPER // BACKDROP"

        SettingRow {
            id: wallpaperPathRow
            configKey: "wallpaper.path"
            label: "壁紙 (Wallpaper)"
            description: {
                const name = WallpaperModel.displayName(root.wallpaperPath, Config.locale);
                const shortP = WallpaperModel.shortenPath(root.wallpaperPath, Config.homeDir);
                const base = shortP.length > 0 ? (name + " · " + shortP) : name;
                return root.wallpaperMode === "external"
                    ? (base + "（外部デーモンモードのため非表示）")
                    : base;
            }
            stacked: true
            highlighted: root.highlightItemId === "wallpaper.path"
            valueFormatter: function(val) {
                return WallpaperModel.displayName(val, Config.locale);
            }

            Column {
                id: wallpaperCtrlCol
                width: parent.width
                spacing: 10

                // 16:10 live preview card with Architectural Mineral gradient fallback
                ChamferSurface {
                    id: wallpaperPreviewCard
                    objectName: "wallpaperPreviewCard"
                    width: Math.min(parent.width, 360)
                    height: Math.round(width * 0.58)
                    clip: true
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferMd
                    fillColor: Theme.canvas
                    borderColor: (root.wallpaperMode === "builtin" && root.wallpaperSourceUrl.length > 0)
                        ? Theme.sparkAmber
                        : Theme.hairlineOuter
                    borderWidth: Theme.borderWidth
                    cornerNotch: root.wallpaperMode === "builtin" && root.wallpaperSourceUrl.length > 0
                    sparkColor: Theme.sparkAmber

                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.canvas }
                            GradientStop { position: 0.68; color: Theme.canvas }
                            GradientStop {
                                position: 1.0
                                color: Qt.rgba(Theme.sparkAmber.r, Theme.sparkAmber.g, Theme.sparkAmber.b, 0.14)
                            }
                        }
                    }

                    Image {
                        id: wallpaperPreviewImg
                        objectName: "wallpaperPreviewImage"
                        anchors.fill: parent
                        anchors.margins: 1
                        visible: root.wallpaperSourceUrl.length > 0 && status === Image.Ready
                        source: root.wallpaperSourceUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    InlayBadge {
                        objectName: "wallpaperPreviewBadge"
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 8
                        anchors.bottomMargin: 8
                        maxWidth: Math.max(60, parent.width - 16)
                        text: root.wallpaperMode === "external"
                            ? "EXTERNAL"
                            : (root.wallpaperSourceUrl.length > 0 ? "ACTIVE" : "GRADIENT")
                        active: root.wallpaperMode === "builtin" && root.wallpaperSourceUrl.length > 0
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(9)
                        horizontalPadding: 6
                        verticalPadding: 2
                        inactiveFillColor: Qt.rgba(0.05, 0.06, 0.07, 0.85)
                        inactiveTextColor: Theme.chalkText
                        activeFillColor: Qt.rgba(0.05, 0.06, 0.07, 0.88)
                        activeTextColor: Theme.sparkAmber
                        borderColor: (root.wallpaperMode === "builtin" && root.wallpaperSourceUrl.length > 0)
                            ? Theme.sparkAmber
                            : Theme.hairlineOuter
                    }
                }

                // Touch-friendly (>=48px tablet / 32px desktop) keyboard-focusable action buttons
                Flow {
                    id: wallpaperActionFlow
                    width: parent.width
                    spacing: 8

                    InlayBadge {
                        id: wallpaperBrowseBtn
                        objectName: "wallpaperBrowseBtn"
                        height: Profile.isTablet ? 48 : 32
                        maxWidth: Math.max(80, wallpaperActionFlow.width)
                        text: (root.wallpaperSvc && root.wallpaperSvc.picking) ? "選択中..." : "画像を選択..."
                        uppercase: false
                        clickable: true
                        enabled: !(root.wallpaperSvc && root.wallpaperSvc.picking)
                        active: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 12
                        verticalPadding: 4
                        inactiveFillColor: Theme.flintPlate
                        inactiveTextColor: Theme.chalkText
                        borderColor: Theme.controlBorder
                        onClicked: {
                            if (root.wallpaperSvc && typeof root.wallpaperSvc.pickFile === "function") {
                                root.wallpaperSvc.pickFile();
                            }
                        }
                    }

                    InlayBadge {
                        id: wallpaperClearBtn
                        objectName: "wallpaperClearBtn"
                        height: Profile.isTablet ? 48 : 32
                        maxWidth: Math.max(80, wallpaperActionFlow.width)
                        text: "既定背景 (画像なし)"
                        uppercase: false
                        clickable: true
                        active: root.wallpaperPath.length === 0
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 12
                        verticalPadding: 4
                        inactiveFillColor: Theme.flintPlate
                        inactiveTextColor: Theme.chalkText
                        activeFillColor: Theme.chalkSurface
                        activeTextColor: Theme.inkOnChalk
                        borderColor: root.wallpaperPath.length === 0 ? Theme.chalkSurface : Theme.hairlineOuter
                        onClicked: root._clearWallpaper()
                    }

                    InlayBadge {
                        id: wallpaperRefreshBtn
                        objectName: "wallpaperRefreshBtn"
                        height: Profile.isTablet ? 48 : 32
                        maxWidth: Math.max(80, wallpaperActionFlow.width)
                        text: (root.wallpaperSvc && root.wallpaperSvc.scanning) ? "更新中..." : "一覧を更新"
                        uppercase: false
                        clickable: true
                        enabled: !(root.wallpaperSvc && root.wallpaperSvc.scanning)
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 12
                        verticalPadding: 4
                        inactiveFillColor: Theme.flintPlate
                        inactiveTextColor: Theme.chalkText
                        borderColor: Theme.hairlineOuter
                        onClicked: {
                            if (root.wallpaperSvc && typeof root.wallpaperSvc.scanGallery === "function") {
                                root.wallpaperSvc.scanGallery();
                            }
                        }
                    }
                }

                Text {
                    objectName: "wallpaperErrorText"
                    visible: !!(root.wallpaperSvc && String(root.wallpaperSvc.lastError || "").length > 0)
                    width: parent.width
                    text: root.wallpaperSvc ? String(root.wallpaperSvc.lastError || "") : ""
                    color: Theme.dangerOxide
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.px(11)
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }

                // Responsive local wallpaper gallery grid (2/3/4 columns, zero horizontal overflow)
                Flow {
                    id: wallpaperGalleryFlow
                    objectName: "wallpaperGalleryFlow"
                    visible: root.galleryItems.length > 0
                    width: parent.width
                    spacing: 8

                    readonly property int cols: width >= 600 ? 4 : (width >= 380 ? 3 : 2)
                    readonly property int tileWidth: width > 0
                        ? Math.max(1, Math.min(
                            Math.floor(width),
                            Math.max(96, Math.floor((width - (cols - 1) * spacing) / cols))
                        ))
                        : 96

                    Repeater {
                        model: root.galleryItems

                        delegate: Item {
                            id: galleryTile
                            required property var modelData
                            required property int index
                            readonly property bool isCurrent: !!modelData.isCurrent
                            readonly property bool isNixDefault: !!modelData.isNixDefault
                            readonly property string tilePath: String(modelData.path || "")
                            readonly property string tileName: String(modelData.name || "")

                            objectName: "wallpaperGalleryTile_" + galleryTile.index
                            width: wallpaperGalleryFlow.tileWidth
                            height: Math.round(width * 0.62)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: galleryTile.tileName

                            Keys.onReturnPressed: function(event) {
                                root._applyWallpaperPath(galleryTile.tilePath);
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: function(event) {
                                root._applyWallpaperPath(galleryTile.tilePath);
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: function(event) {
                                root._applyWallpaperPath(galleryTile.tilePath);
                                event.accepted = true;
                            }

                            ChamferSurface {
                                anchors.fill: parent
                                clip: true
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: Theme.flintBase
                                borderColor: (galleryTile.isCurrent || galleryTile.activeFocus)
                                    ? Theme.sparkAmber
                                    : Theme.hairlineOuter
                                borderWidth: (galleryTile.isCurrent || galleryTile.activeFocus) ? 2 : Theme.borderWidth
                                cornerNotch: galleryTile.isCurrent
                                sparkColor: Theme.sparkAmber

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: (galleryTile.isCurrent || galleryTile.activeFocus) ? 2 : 1
                                    sourceSize.width: 240
                                    sourceSize.height: 150
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectCrop
                                    source: String(galleryTile.modelData.sourceUrl || "")
                                    visible: status === Image.Ready
                                }

                                InlayBadge {
                                    visible: galleryTile.isNixDefault
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.leftMargin: 4
                                    anchors.topMargin: 4
                                    maxWidth: Math.max(36, galleryTile.width - 14)
                                    text: "NIX"
                                    active: false
                                    showCornerNotch: false
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(9)
                                    horizontalPadding: 4
                                    verticalPadding: 1
                                    inactiveFillColor: Qt.rgba(0.05, 0.06, 0.07, 0.85)
                                    inactiveTextColor: Theme.sparkAmber
                                    borderColor: Theme.sparkDim
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: (galleryTile.isCurrent || galleryTile.activeFocus) ? 2 : 1
                                    height: 22
                                    color: "#c70c0e10"

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 5
                                        anchors.rightMargin: 5
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                        text: galleryTile.tileName
                                        color: galleryTile.isCurrent ? Theme.sparkAmber : Theme.chalkText
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.px(9)
                                    }
                                }
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._applyWallpaperPath(galleryTile.tilePath)
                            }
                        }
                    }
                }
            }
        }

        SettingRow {
            id: wallpaperModeRow
            configKey: "wallpaper.mode"
            label: "壁紙レンダリング方式"
            description: "内蔵モードは pale-flint が背景・ロック画面に壁紙を描画します。外部デーモン (linux-wallpaperengine / neowall) 併用時は「外部」を選択してください。"
            stacked: true
            highlighted: root.highlightItemId === "wallpaper.mode"
            valueFormatter: function(val) {
                return String(val) === "builtin" ? "内蔵 (pale-flint)" : "外部デーモン";
            }

            SegmentedChoiceRow {
                objectName: "wallpaperModeChoice"
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: root.wallpaperMode
                options: [
                    { value: "builtin", label: "内蔵 (pale-flint)" },
                    { value: "external", label: "外部デーモン" }
                ]
                onSelected: function(v) {
                    root._setWallpaperMode(String(v));
                }
            }
        }
    }

    SettingSection {
        width: parent.width
        title: "PALETTE & TYPOGRAPHY"

        SettingRow {
            configKey: "theme.preset"
            label: "パレットプリセット"
            description: "ダーク専用の配色プリセットを選択します"
            stacked: true
            highlighted: root.highlightItemId === "theme.preset"

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Theme.preset
                options: [
                    { value: "architectural-mineral", label: "Mineral" },
                    { value: "monochrome", label: "Monochrome" },
                    { value: "everforest", label: "Everforest" }
                ]
                onSelected: function(v) {
                    if (Config.theme && Config.theme.customPalettePath) {
                        Config.setStateValue("theme.customPalettePath", "");
                    }
                    Config.setStateValue("theme.preset", v);
                }
            }
        }

        SettingRow {
            configKey: "theme.fontScale"
            label: "文字サイズ (Font Scale)"
            description: "シェル全体のフォント倍率 (" + Math.round(Theme.fontScale * 100) + "%)"
            stacked: true
            highlighted: root.highlightItemId === "theme.fontScale"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n * 100) + "%") : "100%";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Math.round(Theme.fontScale * 100) / 100
                options: [
                    { value: 0.9, label: "90%" },
                    { value: 1.0, label: "100%" },
                    { value: 1.15, label: "115%" },
                    { value: 1.3, label: "130%" },
                    { value: 1.5, label: "150%" },
                    { value: 1.75, label: "175%" }
                ]
                onSelected: function(v) {
                    Theme.setFontScale(Number(v));
                }
            }
        }

        SettingRow {
            configKey: "theme.reducedMotion"
            label: "モーション低減"
            description: "アニメーション時間を短縮して負荷と視差を抑えます"
            highlighted: root.highlightItemId === "theme.reducedMotion"

            SettingToggle {
                checked: Theme.reducedMotion
                onToggled: function(nextOn) {
                    Theme.setReducedMotion(nextOn);
                }
            }
        }

        SettingRow {
            configKey: "theme.badgeStyle"
            label: "通知バッジの色"
            description: "アプリアイコン未読バッジの配色スタイル"
            stacked: true
            highlighted: root.highlightItemId === "theme.badgeStyle"
            valueFormatter: function(val) {
                return String(val) === "accent" ? "Mineral Accent" : "Alert Oxide";
            }

            SegmentedChoiceRow {
                width: parent.width
                monospace: false
                fontSize: Theme.px(11)
                currentValue: Theme.badgeStyle
                options: [
                    { value: "alert", label: "Alert Oxide" },
                    { value: "accent", label: "Mineral Accent" }
                ]
                onSelected: function(v) {
                    Config.setStateValue("theme.badgeStyle", String(v));
                }
            }
        }
    }

    // Legacy-only controls hidden in Architectural Mineral mode
    SettingSection {
        visible: !Theme.isMineral
        width: parent.width
        title: "LEGACY PRESET OPTIONS"

        SettingRow {
            configKey: "theme.radiusStyle"
            label: "コーナースタイル (レガシー)"
            description: "非 Mineral プリセット用の角丸スタイル"
            stacked: true
            highlighted: root.highlightItemId === "theme.radiusStyle"

            SegmentedChoiceRow {
                width: parent.width
                monospace: true
                fontSize: Theme.px(11)
                currentValue: Theme.radiusStyle
                options: [
                    { value: "sharp", label: "Sharp" },
                    { value: "rounded", label: "Rounded" },
                    { value: "pill", label: "Pill" }
                ]
                onSelected: function(v) {
                    Theme.setRadiusStyle(String(v));
                }
            }
        }

        SettingRow {
            configKey: "theme.surfaceOpacity"
            label: "サーフェス不透明度 (レガシー)"
            description: "非 Mineral プリセット用の背景不透明度 (" + Math.round(Theme.surfaceOpacity * 100) + "%)"
            stacked: true
            highlighted: root.highlightItemId === "theme.surfaceOpacity"
            valueFormatter: function(val) {
                const n = Number(val);
                return isFinite(n) ? (Math.round(n * 100) + "%") : "100%";
            }

            ChannelSlider {
                width: parent.width
                height: Profile.isTablet ? 48 : 38
                from: ThemeTokens.MIN_SURFACE_OPACITY
                to: ThemeTokens.MAX_SURFACE_OPACITY
                iconText: "󰗘"
                label: Math.round(Theme.surfaceOpacity * 100) + "%"
                value: Theme.surfaceOpacity
                onMoved: function(v) {
                    Theme.setSurfaceOpacity(v);
                }
            }
        }
    }
}
