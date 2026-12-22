pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../core/TabletWindowPolicy.js" as Policy
import "../compositor"
import "../components"

// Architectural Mineral interactive Split View 2nd-app picker.
// Opens automatically on the opposite half of the screen (right half in landscape;
// bottom half in portrait) whenever tabletWindowService.isAwaitingSplitPartner is true.
PanelWindow {
    id: root

    property var tabletWindowService: null
    property var appRegistry: null
    property bool isHomeVisible: false

    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)
    readonly property string primaryAddress: (tabletWindowService && tabletWindowService.splitPair && tabletWindowService.splitPair.primary)
        ? String(tabletWindowService.splitPair.primary)
        : ""
    readonly property var primaryWindow: {
        const addr = root.primaryAddress;
        if (!addr) return null;
        const wins = ListUtil.toArray(CompositorAdapter.toplevels);
        for (let i = 0; i < wins.length; i++) {
            if (wins[i] && String(wins[i].address || "") === addr) return wins[i];
        }
        return null;
    }
    readonly property real splitRatio: tabletWindowService ? tabletWindowService.splitRatio : 0.5
    readonly property bool pickerVisible: Profile.isTablet
        && !isHomeVisible
        && !!tabletWindowService
        && tabletWindowService.isAwaitingSplitPartner
        && tabletWindowService.isSplitActiveOnCurrentWorkspace

    readonly property var runningWindows: root.pickerVisible
        ? Policy.filterRunningSplitPartners(CompositorAdapter.toplevels, root.primaryAddress)
        : []
    readonly property var installedApps: root.pickerVisible && root.appRegistry
        ? Policy.filterInstalledSplitPartners(root.appRegistry.apps, root.primaryWindow)
        : []

    readonly property int gapPx: 12
    readonly property int primarySpanPx: {
        const total = root.isPortrait ? Math.max(1, root.height) : Math.max(1, root.width);
        const clamped = Math.max(0.3, Math.min(0.7, Number(root.splitRatio) || 0.5));
        return Math.round(total * clamped);
    }

    function cancelPairing() {
        if (root.tabletWindowService && typeof root.tabletWindowService.cancelSplitPairing === "function") {
            root.tabletWindowService.cancelSplitPairing();
        }
    }

    function selectRunningWindow(address) {
        const addr = String(address || "");
        if (!addr || !root.tabletWindowService) return;
        root.tabletWindowService.pairSplitSecondary(addr);
    }

    function selectInstalledApp(app) {
        if (!app || !root.appRegistry) return;
        const intent = {
            action: "split-secondary",
            activeBefore: root.primaryAddress
        };
        if (typeof root.appRegistry.launchWithIntent === "function") {
            root.appRegistry.launchWithIntent(app, intent);
        } else if (app.id) {
            CompositorAdapter.execApp(String(app.id));
        }
    }

    property int selectedIndex: 0
    readonly property int totalCandidates: root.runningWindows.length + root.installedApps.length

    function ensureCandidateVisible(idx) {
        if (!pickerFlick || !contentCol || idx < 0 || idx >= root.totalCandidates) return;
        let targetItem = null;
        if (idx < root.runningWindows.length) {
            targetItem = winRepeater.itemAt(idx);
        } else {
            targetItem = appRepeater.itemAt(idx - root.runningWindows.length);
        }
        if (!targetItem) return;
        const pos = targetItem.mapToItem(contentCol, 0, 0);
        const top = pos.y;
        const bottom = top + targetItem.height;
        const maxY = Math.max(0, pickerFlick.contentHeight - pickerFlick.height);
        if (top < pickerFlick.contentY) {
            pickerFlick.contentY = Math.max(0, Math.min(maxY, top - 8));
        } else if (bottom > pickerFlick.contentY + pickerFlick.height) {
            pickerFlick.contentY = Math.max(0, Math.min(maxY, bottom - pickerFlick.height + 8));
        }
    }

    onSelectedIndexChanged: Qt.callLater(function() { root.ensureCandidateVisible(root.selectedIndex); })

    onPickerVisibleChanged: {
        if (pickerVisible) {
            selectedIndex = 0;
            Qt.callLater(function() {
                pickerFlick.contentY = 0;
                pickerScope.forceActiveFocus();
            });
        }
    }

    onTotalCandidatesChanged: {
        if (totalCandidates <= 0) {
            selectedIndex = 0;
        } else if (selectedIndex >= totalCandidates) {
            selectedIndex = totalCandidates - 1;
        }
    }

    function activateCandidate(idx) {
        if (idx < 0 || idx >= root.totalCandidates) return;
        if (idx < root.runningWindows.length) {
            const win = root.runningWindows[idx];
            if (win && win.address) root.selectRunningWindow(win.address);
        } else {
            const app = root.installedApps[idx - root.runningWindows.length];
            if (app) root.selectInstalledApp(app);
        }
    }

    visible: root.pickerVisible

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: root.pickerVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-split-partner-picker"
    color: "transparent"

    FocusScope {
        id: pickerScope
        anchors.fill: parent
        focus: root.pickerVisible
        Keys.onEscapePressed: function(event) {
            root.cancelPairing();
            event.accepted = true;
        }
        Keys.onDownPressed: function(event) {
            if (root.totalCandidates > 0) root.selectedIndex = (root.selectedIndex + 1) % root.totalCandidates;
            event.accepted = true;
        }
        Keys.onUpPressed: function(event) {
            if (root.totalCandidates > 0) root.selectedIndex = (root.selectedIndex - 1 + root.totalCandidates) % root.totalCandidates;
            event.accepted = true;
        }
        Keys.onReturnPressed: function(event) {
            if (cancelBtn.activeFocus) {
                root.cancelPairing();
            } else {
                root.activateCandidate(root.selectedIndex);
            }
            event.accepted = true;
        }
        Keys.onEnterPressed: function(event) {
            if (cancelBtn.activeFocus) {
                root.cancelPairing();
            } else {
                root.activateCandidate(root.selectedIndex);
            }
            event.accepted = true;
        }
        Keys.onSpacePressed: function(event) {
            if (cancelBtn.activeFocus) {
                root.cancelPairing();
            } else {
                root.activateCandidate(root.selectedIndex);
            }
            event.accepted = true;
        }

        // Translucent mineral scrim covering the primary half; tap dismisses pairing.
        Rectangle {
            id: primaryScrim
            objectName: "splitPickerScrim"
            x: 0
            y: 0
            width: root.isPortrait ? parent.width : root.primarySpanPx
            height: root.isPortrait ? root.primarySpanPx : parent.height
            color: Qt.rgba(Theme.flintWell.r, Theme.flintWell.g, Theme.flintWell.b, 0.42)

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.cancelPairing()
            }
        }

        // Right half (landscape) / bottom half (portrait) picker plate.
        ChamferSurface {
            id: pickerPlate
            objectName: "splitPickerPlate"
            x: root.isPortrait ? root.gapPx : (root.primarySpanPx + root.gapPx)
            y: root.isPortrait ? (root.primarySpanPx + root.gapPx) : root.gapPx
            width: Math.max(
                240,
                root.isPortrait
                    ? (parent.width - root.gapPx * 2)
                    : (parent.width - root.primarySpanPx - root.gapPx * 2)
            )
            height: Math.max(
                200,
                root.isPortrait
                    ? (parent.height - root.primarySpanPx - root.gapPx * 2)
                    : (parent.height - root.gapPx * 2)
            )
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: true
            sparkColor: Theme.sparkAmber

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // Header bar with title and 48x48 Cancel button.
                Item {
                    width: parent.width
                    height: 48

                    Column {
                        anchors.left: parent.left
                        anchors.right: cancelBtn.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            width: parent.width
                            text: "SPLIT VIEW // 2つ目のアプリを選択"
                            color: Theme.chalkText
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(13)
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.primaryWindow
                                ? (String(root.primaryWindow.title || root.primaryWindow.appId || "現在のアプリ") + " とペアリング")
                                : "ペアリングするアプリまたはウィンドウをタップ"
                            color: root.primaryWindow ? Theme.chalkText : Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(11)
                            font.weight: root.primaryWindow ? Font.Medium : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    IconButton {
                        id: cancelBtn
                        objectName: "splitPickerCancelBtn"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "󰅖"
                        variant: "tonal"
                        buttonSize: 48
                        accessibleLabel: "Split View をキャンセル"
                        onClicked: root.cancelPairing()
                    }
                }

                Rectangle {
                    width: parent.width
                    height: Theme.borderWidth
                    color: Theme.hairlineOuter
                }

                Flickable {
                    id: pickerFlick
                    objectName: "splitPickerFlick"
                    width: parent.width
                    height: Math.max(80, parent.height - 48 - 12 - 1 - 12)
                    contentWidth: width
                    contentHeight: contentCol.implicitHeight
                    clip: true
                    boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                    boundsMovement: Flickable.FollowBoundsBehavior
                    flickDeceleration: Theme.flickDeceleration
                    maximumFlickVelocity: Theme.flickMaxVelocity
                    rebound: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.elasticReboundMs
                            easing.type: Easing.OutQuint
                        }
                    }

                    Column {
                        id: contentCol
                        width: pickerFlick.width
                        spacing: 14

                        // Section 1: Running Windows
                        Column {
                            width: parent.width
                            visible: root.runningWindows.length > 0
                            spacing: 8

                            Text {
                                text: "実行中のウィンドウ"
                                color: Theme.sparkAmber
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.Bold
                            }

                            Repeater {
                                id: winRepeater
                                model: root.runningWindows

                                delegate: ChamferSurface {
                                    id: winRow
                                    required property var modelData
                                    required property int index
                                    readonly property string winAddr: String(modelData.address || "")
                                    readonly property string winAppId: String(modelData.appId || modelData.className || "")
                                    readonly property string winTitle: String(modelData.title || winAppId || "Window")
                                    readonly property var appInfo: (root.appRegistry && winAppId) ? root.appRegistry.byId(winAppId) : null

                                    objectName: "splitPickerWin_" + winRow.index
                                    readonly property bool isKeyboardSelected: winRow.index === root.selectedIndex
                                    width: contentCol.width
                                    height: Math.max(56, Profile.minTouchTarget)
                                    chamferTL: false
                                    chamferTR: true
                                    chamferBL: false
                                    chamferBR: false
                                    chamferSize: Theme.chamferSm
                                    fillColor: winTap.pressed
                                        ? Theme.surfacePress
                                        : ((!Profile.isTablet && winHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                                    borderColor: winRow.isKeyboardSelected
                                        ? Theme.focusRing
                                        : (winTap.pressed ? Theme.sparkAmber : Theme.hairlineOuter)
                                    borderWidth: winRow.isKeyboardSelected ? 2 : Theme.borderWidth
                                    Accessible.role: Accessible.Button
                                    Accessible.name: winRow.winTitle

                                    Row {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 12
                                        anchors.right: parent.right
                                        anchors.rightMargin: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 12

                                        AppIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            appId: winRow.winAppId
                                            label: winRow.winTitle
                                            iconSource: winRow.appInfo ? String(winRow.appInfo.iconSource || "") : ""
                                            iconSize: 32
                                        }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(60, parent.width - 44)
                                            spacing: 2

                                            Text {
                                                width: parent.width
                                                text: winRow.winTitle
                                                color: Theme.chalkText
                                                font.family: Theme.fontSans
                                                font.pixelSize: Theme.px(13)
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                width: parent.width
                                                text: winRow.winAppId
                                                color: Theme.flintTextMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.px(10)
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    HoverHandler {
                                        id: winHover
                                        enabled: !Profile.isTablet
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    TapHandler {
                                        id: winTap
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: {
                                            root.selectedIndex = winRow.index;
                                            root.selectRunningWindow(winRow.winAddr);
                                        }
                                    }
                                }
                            }
                        }

                        // Section 2: Installed / Pinned Apps
                        Column {
                            width: parent.width
                            visible: root.installedApps.length > 0
                            spacing: 8

                            Text {
                                text: "インストール済みアプリ"
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(11)
                                font.weight: Font.Bold
                            }

                            Grid {
                                id: appsGrid
                                width: parent.width
                                readonly property int colCount: Math.max(2, Math.floor((width + 8) / 148))
                                readonly property int tileW: Math.floor((width - (colCount - 1) * 8) / colCount)
                                columns: colCount
                                spacing: 8

                                Repeater {
                                    id: appRepeater
                                    model: root.installedApps

                                    delegate: ChamferSurface {
                                        id: appTile
                                        required property var modelData
                                        required property int index
                                        readonly property string appId: String(modelData.id || "")
                                        readonly property string appName: String(modelData.name || appId)

                                        objectName: "splitPickerApp_" + appTile.index
                                        readonly property int candidateIdx: root.runningWindows.length + appTile.index
                                        readonly property bool isKeyboardSelected: appTile.candidateIdx === root.selectedIndex
                                        width: appsGrid.tileW
                                        height: 60
                                        chamferTL: false
                                        chamferTR: true
                                        chamferBL: false
                                        chamferBR: false
                                        chamferSize: Theme.chamferSm
                                        fillColor: appTap.pressed
                                            ? Theme.surfacePress
                                            : ((!Profile.isTablet && appHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                                        borderColor: appTile.isKeyboardSelected
                                            ? Theme.focusRing
                                            : (modelData.pinned
                                                ? Theme.sparkDim
                                                : (appTap.pressed ? Theme.sparkAmber : Theme.hairlineOuter))
                                        borderWidth: appTile.isKeyboardSelected ? 2 : Theme.borderWidth
                                        Accessible.role: Accessible.Button
                                        Accessible.name: appTile.appName

                                        Row {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            anchors.right: parent.right
                                            anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 10

                                            AppIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                appId: appTile.appId
                                                label: appTile.appName
                                                iconSource: String(appTile.modelData.iconSource || "")
                                                iconSize: 30
                                                isAndroid: !!appTile.modelData.isAndroid
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(40, parent.width - 40)
                                                text: appTile.appName
                                                color: Theme.chalkText
                                                font.family: Theme.fontSans
                                                font.pixelSize: Theme.px(12)
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }
                                        }

                                        HoverHandler {
                                            id: appHover
                                            enabled: !Profile.isTablet
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        TapHandler {
                                            id: appTap
                                            gesturePolicy: TapHandler.ReleaseWithinBounds
                                            onTapped: {
                                                root.selectedIndex = appTile.candidateIdx;
                                                root.selectInstalledApp(appTile.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: root.runningWindows.length === 0 && root.installedApps.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 32
                            text: "他に利用可能なアプリはありません"
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                        }
                    }
                }
            }
        }
    }
}
