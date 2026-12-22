pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/MultitaskMenuModel.js" as MultitaskModel
import "../compositor"
import "../components"

// Architectural Mineral top-center `[•••]` multitasking grip and dismissible mode popover.
// Hosts a 2x2 chamfered layout tile grid (Full, Split, Slide Over, Windowed/Freeform)
// plus contextual secondary actions inside an OverlayPanelWindow.
Scope {
    id: root

    property var tabletWindowService: null
    property var slideOverService: null
    property bool isHomeVisible: false
    property bool gameModeActive: false
    property bool anyShadeOpen: false
    property bool trueFullscreenActive: false
    property bool statusBarPeeking: false
    property bool dockPeeking: false
    property bool anyOverlayOpen: false

    readonly property bool active: popoverWindow.active
    readonly property var activeWin: CompositorAdapter.activeToplevel
    readonly property string winAddress: activeWin ? String(activeWin.address || "") : ""
    readonly property string winTitle: activeWin ? String(activeWin.title || activeWin.appId || "Window") : ""
    readonly property bool isSplitActive: !!(tabletWindowService
        && winAddress.length > 0
        && typeof tabletWindowService.isWindowInSplit === "function"
        && tabletWindowService.isWindowInSplit(winAddress))
    readonly property bool isSlideOverActive: !!(
        slideOverService
        && slideOverService.visible
        && winAddress.length > 0
        && String(slideOverService.activeAddress || "") === winAddress
    )
    readonly property bool slideOverEnabled: !!(slideOverService && slideOverService.enabled)
    readonly property bool isPortrait: Profile.isPortrait || CompositorAdapter.isPortrait(null)

    readonly property bool barAlwaysVisible: !!(Config.bar && Config.bar.tabletAlwaysVisible === true)
    readonly property bool barReserveSpace: !Config.bar || Config.bar.tabletReserveSpace !== false
    readonly property bool embedInSlimBar: Profile.isTabletFullscreen && barAlwaysVisible && barReserveSpace && !trueFullscreenActive && !gameModeActive
    readonly property int pillTopMargin: MultitaskModel.computePillTopMargin(
        Profile.isTabletFullscreen,
        barAlwaysVisible && !trueFullscreenActive,
        Profile.barHeight,
        barReserveSpace
    )
    readonly property int popoverTopMargin: MultitaskModel.computePopoverTopMargin(
        Profile.isTabletFullscreen,
        barAlwaysVisible && !trueFullscreenActive,
        Profile.barHeight,
        barReserveSpace
    )

    readonly property bool menuAvailable: Profile.isTablet
        && !isHomeVisible
        && winAddress.length > 0
        && !gameModeActive
        && !anyShadeOpen
        && !anyOverlayOpen
        && !dockPeeking

    readonly property bool pillVisible: menuAvailable
        && !embedInSlimBar
        && !statusBarPeeking
        && (!trueFullscreenActive || active)

    readonly property string windowMode: MultitaskModel.resolveWindowMode(activeWin, isSplitActive, isSlideOverActive)
    readonly property var actions: MultitaskModel.buildActions(windowMode, slideOverEnabled)
    readonly property var modeActions: {
        const out = [];
        const src = root.actions || [];
        for (let i = 0; i < src.length; i++) {
            const id = src[i].id;
            if (id === "fullscreen" || id === "split" || id === "slideover" || id === "freeform") {
                out.push(src[i]);
            }
        }
        return out;
    }
    readonly property var secondaryActions: {
        const out = [];
        const src = root.actions || [];
        for (let i = 0; i < src.length; i++) {
            const id = src[i].id;
            if (id !== "fullscreen" && id !== "split" && id !== "slideover" && id !== "freeform") {
                out.push(src[i]);
            }
        }
        return out;
    }

    property int selectedIndex: 0
    readonly property int _totalActions: root.modeActions.length + root.secondaryActions.length

    onActiveChanged: {
        if (active) selectedIndex = 0;
    }

    on_TotalActionsChanged: {
        if (_totalActions <= 0) selectedIndex = 0;
        else if (selectedIndex >= _totalActions) selectedIndex = _totalActions - 1;
    }

    function activateSelected() {
        const idx = root.selectedIndex;
        if (idx < 0 || idx >= root._totalActions) return;
        if (idx < root.modeActions.length) {
            root.executeAction(root.modeActions[idx].id);
        } else {
            root.executeAction(root.secondaryActions[idx - root.modeActions.length].id);
        }
    }

    function open() {
        if (!menuAvailable) return;
        popoverWindow.open();
    }

    function close() {
        popoverWindow.close();
    }

    function toggle() {
        if (active) close();
        else open();
    }

    function executeAction(actionId) {
        const id = String(actionId || "");
        const addr = root.winAddress;
        if (!addr) {
            root.close();
            return;
        }

        if (id === "fullscreen") {
            if (root.tabletWindowService) {
                root.tabletWindowService.maximize(addr);
            } else if (root.isSlideOverActive && root.slideOverService) {
                root.slideOverService.detach(addr);
            } else {
                CompositorAdapter.setMaximized(addr, true);
            }
            root.close();
        } else if (id === "split") {
            if (root.tabletWindowService) {
                root.tabletWindowService.enterSplit(addr, "");
            } else {
                if (root.isSlideOverActive && root.slideOverService && typeof root.slideOverService.detachForTransition === "function") {
                    root.slideOverService.detachForTransition(addr);
                }
                CompositorAdapter.snapToplevel(addr, root.isPortrait ? "up" : "left");
            }
            root.close();
        } else if (id === "slideover") {
            if (root.slideOverService) {
                if (root.isSlideOverActive) {
                    root.slideOverService.hide();
                } else {
                    root.slideOverService.attach(addr);
                }
            }
            root.close();
        } else if (id === "freeform") {
            if (root.tabletWindowService) {
                root.tabletWindowService.toggleFreeform(addr);
            } else if (root.isSlideOverActive && root.slideOverService && typeof root.slideOverService.detachForTransition === "function") {
                root.slideOverService.detachForTransition(addr);
                CompositorAdapter.setFloating(addr, true);
            } else {
                CompositorAdapter.toggleFloat(addr);
            }
            root.close();
        } else if (id === "swap") {
            if (root.tabletWindowService) {
                root.tabletWindowService.swapSplit();
            }
            root.close();
        } else if (id === "ratio") {
            if (root.tabletWindowService) {
                root.tabletWindowService.cycleSplitRatio();
            }
        } else if (id === "corner") {
            if (root.tabletWindowService) {
                root.tabletWindowService.snapCorner(addr, "next");
            }
        } else if (id === "stash") {
            if (root.tabletWindowService) {
                root.tabletWindowService.stashWindow(addr);
            }
            root.close();
        } else if (id === "close") {
            CompositorAdapter.closeToplevel(addr);
            root.close();
        }
    }

    onMenuAvailableChanged: {
        if (!menuAvailable && active) {
            close();
        }
    }

    // Subtle top-center 88x44 touch target hosting the chamfered 44x16 `[•••]` grip.
    PanelWindow {
        id: pillWindow

        visible: root.pillVisible

        anchors {
            top: true
        }
        margins {
            top: root.pillTopMargin
        }
        exclusiveZone: Profile.isTabletFullscreen ? 0 : -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "pale-flint-multitask-pill"
        color: "transparent"

        implicitWidth: 88
        implicitHeight: 44

        Item {
            id: pillHitArea
            anchors.fill: parent

            property bool _openedByDrag: false

            ChamferSurface {
                anchors.centerIn: parent
                width: 44
                height: 16
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: true
                chamferSize: Theme.chamferSm
                fillColor: root.active
                    ? Theme.chalkSurface
                    : (pillTap.pressed ? Theme.surfacePress : Theme.flintBase)
                borderColor: root.active ? Theme.chalkSurface : Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                cornerNotch: root.active
                sparkColor: Theme.sparkAmber
                opacity: pillTap.pressed ? 1.0 : 0.92
                scale: pillTap.pressed ? 0.94 : 1.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.snapFastMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.snapFastMs
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            width: 3
                            height: 3
                            radius: 0
                            color: root.active ? Theme.inkOnChalk : Theme.chalkText
                        }
                    }
                }
            }

            DragHandler {
                id: pillDownDrag
                objectName: "multitaskPillDownDrag"
                target: null
                xAxis.enabled: false
                yAxis.enabled: true
                dragThreshold: 8
                acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse | PointerDevice.Stylus

                property bool _triggered: false

                onActiveChanged: {
                    if (active) {
                        _triggered = false;
                        if (activeTranslation.y >= 18) {
                            _triggered = true;
                            pillHitArea._openedByDrag = true;
                            root.open();
                        }
                    } else {
                        _triggered = false;
                    }
                }

                onActiveTranslationChanged: {
                    if (!active || _triggered) return;
                    if (activeTranslation.y >= 18) {
                        _triggered = true;
                        pillHitArea._openedByDrag = true;
                        root.open();
                    }
                }

                onCanceled: {
                    _triggered = false;
                }
            }

            TapHandler {
                id: pillTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onPressedChanged: {
                    if (pressed) {
                        pillHitArea._openedByDrag = false;
                    }
                }
                onTapped: {
                    if (!pillDownDrag.active && !pillHitArea._openedByDrag) {
                        root.toggle();
                    }
                    pillHitArea._openedByDrag = false;
                }
            }
        }
    }

    // Dismissible OverlayPanelWindow chamfered popover with 2x2 layout tiles + secondary actions.
    OverlayPanelWindow {
        id: popoverWindow

        panelNamespace: "pale-flint-multitask-menu"
        showScrim: true
        handleEscape: true
        fadeOutDuration: Theme.panelTransitionMs
        onDismissRequested: root.close()

        Item {
            id: menuKeyScope
            anchors.fill: parent
            focus: popoverWindow.active
            Keys.onRightPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex + 1) % root._totalActions;
                event.accepted = true;
            }
            Keys.onDownPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex + 1) % root._totalActions;
                event.accepted = true;
            }
            Keys.onLeftPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex - 1 + root._totalActions) % root._totalActions;
                event.accepted = true;
            }
            Keys.onUpPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex - 1 + root._totalActions) % root._totalActions;
                event.accepted = true;
            }
            Keys.onTabPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex + 1) % root._totalActions;
                event.accepted = true;
            }
            Keys.onBacktabPressed: function(event) {
                if (root._totalActions > 0) root.selectedIndex = (root.selectedIndex - 1 + root._totalActions) % root._totalActions;
                event.accepted = true;
            }
            Keys.onReturnPressed: function(event) {
                root.activateSelected();
                event.accepted = true;
            }
            Keys.onEnterPressed: function(event) {
                root.activateSelected();
                event.accepted = true;
            }
            Keys.onSpacePressed: function(event) {
                root.activateSelected();
                event.accepted = true;
            }
        }

        ChamferSurface {
            id: menuCard
            anchors.top: parent.top
            anchors.topMargin: root.popoverTopMargin
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(284, Math.max(240, parent.width - 32))
            height: cardCol.implicitHeight + 24
            chamferSize: Theme.chamferMd
            fillColor: Theme.flintBase
            borderColor: Theme.hairlineOuter
            borderWidth: Theme.borderWidth
            insetHairline: true
            topSparkActive: true
            opacity: popoverWindow.active ? 1.0 : 0.0
            scale: popoverWindow.active ? 1.0 : 0.96
            transformOrigin: Item.Top

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.panelTransitionMs
                    easing.type: Easing.OutQuart
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.panelTransitionMs
                    easing.type: Easing.OutQuart
                }
            }

            Column {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                // Active window header strip inside recessed well.
                RecessedWell {
                    width: parent.width
                    height: 28

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.winTitle
                        color: Theme.chalkText
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(11)
                        font.letterSpacing: 0
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                // 4 primary layout tiles: Full, Split, Slide Over, Windowed (Freeform).
                Grid {
                    id: modeGrid
                    width: parent.width
                    columns: 2
                    spacing: 6

                    Repeater {
                        model: root.modeActions

                        delegate: ChamferSurface {
                            id: modeTile
                            required property var modelData
                            required property int index
                            readonly property bool isActive: !!modelData.active
                            readonly property bool isKeyboardSelected: modeTile.index === root.selectedIndex
                            readonly property int tileW: Math.floor((modeGrid.width - modeGrid.spacing) / 2)

                            width: tileW
                            height: Math.max(48, Profile.minTouchTarget)
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: modeTile.isActive
                                ? Theme.chalkSurface
                                : (tileTap.pressed
                                    ? Theme.surfacePress
                                    : ((!Profile.isTablet && tileHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate))
                            borderColor: modeTile.isKeyboardSelected
                                ? Theme.focusRing
                                : (modeTile.isActive ? Theme.chalkSurface : Theme.hairlineOuter)
                            borderWidth: modeTile.isKeyboardSelected ? 2 : Theme.borderWidth
                            cornerNotch: modeTile.isActive
                            sparkColor: Theme.sparkAmber
                            Accessible.role: Accessible.Button
                            Accessible.name: String(modeTile.modelData.label || "")

                            Column {
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: String(modeTile.modelData.icon || "")
                                    color: modeTile.isActive ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: String(modeTile.modelData.label || "").toUpperCase()
                                    color: modeTile.isActive ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.letterSpacing: 0.6
                                    font.weight: modeTile.isActive ? Font.Bold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            HoverHandler {
                                id: tileHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: tileTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.selectedIndex = modeTile.index;
                                    root.executeAction(modeTile.modelData.id);
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: root.secondaryActions.length > 0
                    width: parent.width
                    height: Theme.borderWidth
                    color: Theme.hairlineInner
                }

                // Contextual secondary actions (swap, ratio, corner, stash, close).
                Repeater {
                    model: root.secondaryActions

                    delegate: Item {
                        id: actionSlot
                        required property var modelData
                        required property int index
                        readonly property int actionIdx: root.modeActions.length + actionSlot.index
                        readonly property bool isKeyboardSelected: actionSlot.actionIdx === root.selectedIndex
                        readonly property bool isDanger: modelData.variant === "danger"
                        readonly property bool isActive: !!modelData.active
                        readonly property string ratioSuffix: (modelData.id === "ratio" && root.tabletWindowService)
                            ? String(root.tabletWindowService.splitRatioLabel || "")
                            : ""

                        width: cardCol.width
                        height: actionBtn.height

                        ChamferSurface {
                            id: actionBtn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: Math.max(48, Profile.minTouchTarget)
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: {
                                if (actionSlot.isActive) return Theme.chalkSurface;
                                if (actionSlot.isDanger) {
                                    if (btnTap.pressed) return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.28);
                                    if (!Profile.isTablet && btnHover.hovered) return Qt.rgba(Theme.dangerOxide.r, Theme.dangerOxide.g, Theme.dangerOxide.b, 0.16);
                                    return Theme.flintPlate;
                                }
                                if (btnTap.pressed) return Theme.surfacePress;
                                return (!Profile.isTablet && btnHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate;
                            }
                            borderColor: actionSlot.isKeyboardSelected
                                ? Theme.focusRing
                                : (actionSlot.isActive
                                    ? Theme.chalkSurface
                                    : (actionSlot.isDanger && btnTap.pressed ? Theme.dangerOxide : Theme.hairlineOuter))
                            borderWidth: actionSlot.isKeyboardSelected ? 2 : Theme.borderWidth
                            cornerNotch: actionSlot.isActive
                            sparkColor: Theme.sparkAmber
                            Accessible.role: Accessible.Button
                            Accessible.name: String(actionSlot.modelData.label || "")

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: ratioBadge.visible ? ratioBadge.left : parent.right
                                anchors.rightMargin: ratioBadge.visible ? 8 : 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    text: String(actionSlot.modelData.icon || "")
                                    color: actionSlot.isActive
                                        ? Theme.inkOnChalk
                                        : (actionSlot.isDanger ? Theme.dangerOxide : Theme.chalkText)
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(actionSlot.modelData.label || "").toUpperCase()
                                    color: actionSlot.isActive
                                        ? Theme.inkOnChalk
                                        : (actionSlot.isDanger ? Theme.dangerOxide : Theme.chalkText)
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.letterSpacing: 0.6
                                    font.weight: actionSlot.isActive ? Font.Bold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            InlayBadge {
                                id: ratioBadge
                                visible: actionSlot.ratioSuffix.length > 0
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: actionSlot.ratioSuffix
                                active: false
                                showCornerNotch: false
                                fontPixelSize: Theme.px(10)
                                horizontalPadding: 6
                                verticalPadding: 2
                            }

                            HoverHandler {
                                id: btnHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: btnTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.selectedIndex = actionSlot.actionIdx;
                                    root.executeAction(actionSlot.modelData.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
