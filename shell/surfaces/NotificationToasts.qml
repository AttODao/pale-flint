pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../components"

// Top-right Architectural Mineral chamfered notification toast banners (respects DND & fullscreen).
// 2px sparkAmber top/left bar (dangerOxide for critical urgency), zero blur, zero pill radii.
PanelWindow {
    id: root

    property var notificationService: null

    readonly property var toastList: (notificationService && ListUtil.isListLike(notificationService.toasts))
        ? ListUtil.toArray(notificationService.toasts)
        : []
    readonly property bool dndOrFullscreen: !!(notificationService && (notificationService.dnd || notificationService.fullscreenSuppress))
    readonly property var visibleToastList: {
        if (!dndOrFullscreen) return toastList;
        const crit = [];
        for (let i = 0; i < toastList.length; i++) {
            const u = toastList[i] && toastList[i].urgency;
            if (u === 2 || u === "critical") crit.push(toastList[i]);
        }
        return crit;
    }
    readonly property bool suppressed: dndOrFullscreen && visibleToastList.length === 0

    property var _hoveredIds: ({})

    visible: visibleToastList.length > 0 && !suppressed

    onToastListChanged: _syncHoverPause()
    onVisibleChanged: _syncHoverPause()

    function _setCardHovered(notifId, hovered) {
        const key = String(notifId);
        const next = Object.assign({}, _hoveredIds);
        if (hovered && !Profile.isTablet) {
            next[key] = true;
        } else {
            delete next[key];
        }
        _hoveredIds = next;
        _syncHoverPause();
    }

    function _syncHoverPause() {
        if (!notificationService) return;
        if (Profile.isTablet || toastList.length === 0 || !visible) {
            notificationService.toastExpiryPaused = false;
            return;
        }
        let hovered = false;
        for (let i = 0; i < toastList.length; i++) {
            if (_hoveredIds[String(toastList[i].id)]) {
                hovered = true;
                break;
            }
        }
        notificationService.toastExpiryPaused = hovered;
    }

    function _actionsList(actions) {
        return (actions && typeof actions !== "string" && typeof actions.length === "number")
            ? actions
            : [];
    }

    function _activateToast(notif) {
        if (!notif) return;
        const actions = _actionsList(notif.actions);
        for (let i = 0; i < actions.length; i++) {
            if (actions[i] && actions[i].identifier === "default") {
                if (notificationService) {
                    notificationService.invokeAction(notif.id, "default");
                }
                return;
            }
        }

        const entryKey = String(notif.desktopEntry || "").toLowerCase();
        const appKey = String(notif.appName || "").toLowerCase();
        const toplevels = ListUtil.toArray(CompositorAdapter.toplevels);
        if (toplevels.length > 0) {
            for (let j = 0; j < toplevels.length; j++) {
                const w = toplevels[j];
                if (!w || !w.address) continue;
                const cls = String(w.className || w.appId || "").toLowerCase();
                const title = String(w.title || "").toLowerCase();
                const matchesEntry = entryKey.length > 0 && cls.length > 0
                    && (cls === entryKey || cls.indexOf(entryKey) >= 0 || entryKey.indexOf(cls) >= 0);
                const matchesApp = appKey.length > 0
                    && ((cls.length > 0 && (cls === appKey || cls.indexOf(appKey) >= 0))
                        || title.indexOf(appKey) >= 0);
                if (matchesEntry || matchesApp) {
                    CompositorAdapter.focusToplevel(w.address);
                    break;
                }
            }
        }

        if (notificationService) {
            notificationService.dismissToast(notif.id);
        }
    }

    anchors {
        top: true
        left: false
        right: !Profile.isTablet
    }
    margins.top: Profile.isTablet ? (Profile.barHeight + 8) : 44
    margins.right: Profile.isTablet ? 0 : 12
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "pale-flint-toasts"
    color: "transparent"

    implicitWidth: Profile.isTablet
        ? Math.min(420, (screen ? screen.width : 1068) - 32)
        : 340
    implicitHeight: Math.max(1, toastColumn.implicitHeight)

    Column {
        id: toastColumn
        width: parent.width
        spacing: 8

        Repeater {
            id: toastRepeater
            model: root.visibleToastList
            delegate: ChamferSurface {
                id: toastCard
                required property var modelData

                property real swipeX: 0
                property real swipeY: 0
                property real entryOffsetY: Profile.isTablet ? -24 : 0
                property bool swiping: false
                readonly property bool isCritical: modelData.urgency === 2 || modelData.urgency === "critical"
                readonly property bool cardHovered: !Profile.isTablet && hoverHandler.hovered

                onCardHoveredChanged: root._setCardHovered(toastCard.modelData.id, cardHovered)
                Component.onCompleted: {
                    if (Profile.isTablet && Theme.motionEmphasized > 0) {
                        entrySlideAnim.start();
                    } else {
                        entryOffsetY = 0;
                    }
                }
                Component.onDestruction: root._setCardHovered(toastCard.modelData.id, false)

                NumberAnimation {
                    id: entrySlideAnim
                    target: toastCard
                    property: "entryOffsetY"
                    from: -24
                    to: 0
                    duration: Theme.motionEmphasized
                    easing.type: Easing.OutQuint
                }

                x: swipeX
                transform: Translate {
                    y: toastCard.entryOffsetY + toastCard.swipeY
                }
                width: toastColumn.width
                implicitHeight: cardContent.implicitHeight + 22
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferMd
                fillColor: Theme.flintBase
                borderColor: toastCard.isCritical ? Theme.dangerOxide : Theme.hairlineOuter
                borderWidth: Theme.borderWidth
                topSparkActive: true
                sparkColor: toastCard.isCritical ? Theme.dangerOxide : Theme.sparkAmber
                opacity: Math.max(0.15, 1.0 - Math.max(Math.max(0, swipeX) / 180.0, Math.max(0, -swipeY) / 100.0))

                Behavior on swipeX {
                    enabled: !toastCard.swiping
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on swipeY {
                    enabled: !toastCard.swiping
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                // PC-only hover pause; disabled on tablet/touch.
                HoverHandler {
                    id: hoverHandler
                    enabled: !Profile.isTablet
                }

                // Body tap-to-focus / default action + right-swipe (PC & Tablet) + upward-swipe (Tablet) dismiss.
                MouseArea {
                    id: bodyArea
                    anchors.fill: parent
                    hoverEnabled: false

                    property real startGlobalX: 0
                    property real startGlobalY: 0
                    property bool dragged: false

                    onPressed: function(mouse) {
                        const pt = mapToItem(toastColumn, mouse.x, mouse.y);
                        startGlobalX = pt.x;
                        startGlobalY = pt.y;
                        dragged = false;
                        toastCard.swiping = true;
                    }
                    onPositionChanged: function(mouse) {
                        if (!pressed) return;
                        const pt = mapToItem(toastColumn, mouse.x, mouse.y);
                        const dx = pt.x - startGlobalX;
                        const dy = pt.y - startGlobalY;
                        if (Math.abs(dx) > 6 || (Profile.isTablet && Math.abs(dy) > 6)) dragged = true;
                        if (Profile.isTablet && dy < 0 && Math.abs(dy) >= Math.abs(dx)) {
                            toastCard.swipeY = dy;
                            toastCard.swipeX = 0;
                        } else {
                            toastCard.swipeX = dx > 0 ? dx : 0;
                            toastCard.swipeY = 0;
                        }
                    }
                    onReleased: function(mouse) {
                        const dx = toastCard.swipeX;
                        const dy = toastCard.swipeY;
                        const pt = mapToItem(toastColumn, mouse.x, mouse.y);
                        toastCard.swiping = false;
                        if (Profile.isTablet && dy <= -40) {
                            if (root.notificationService) {
                                root.notificationService.dismissToast(toastCard.modelData.id);
                            }
                        } else if (dx >= 80) {
                            if (root.notificationService) {
                                root.notificationService.dismissToast(toastCard.modelData.id);
                            }
                        } else if (!dragged && Math.abs(pt.x - startGlobalX) < 10 && Math.abs(pt.y - startGlobalY) < 10) {
                            toastCard.swipeX = 0;
                            toastCard.swipeY = 0;
                            root._activateToast(toastCard.modelData);
                        } else {
                            toastCard.swipeX = 0;
                            toastCard.swipeY = 0;
                        }
                    }
                    onCanceled: {
                        toastCard.swiping = false;
                        toastCard.swipeX = 0;
                        toastCard.swipeY = 0;
                    }
                }

                Column {
                    id: cardContent
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 6

                    Row {
                        width: parent.width
                        spacing: 10

                        AppIcon {
                            appId: toastCard.modelData.desktopEntry || toastCard.modelData.appName
                            label: toastCard.modelData.appName
                            iconSize: 32
                            anchors.top: parent.top
                        }

                        Column {
                            width: parent.width - 74
                            spacing: 2

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, Math.max(40, parent.width - (toastCriticalBadge.visible ? toastCriticalBadge.width + 6 : 0)))
                                    text: String(toastCard.modelData.appName || "").toUpperCase()
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(10)
                                    font.letterSpacing: 0.6
                                    elide: Text.ElideRight
                                }

                                InlayBadge {
                                    id: toastCriticalBadge
                                    objectName: "toastCriticalBadge"
                                    visible: toastCard.isCritical
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "緊急"
                                    uppercase: false
                                    active: false
                                    showCornerNotch: false
                                    chamferSize: Theme.chamferSm
                                    fontPixelSize: Theme.px(9)
                                    horizontalPadding: 6
                                    verticalPadding: 1
                                    inactiveFillColor: Theme.dangerFill
                                    inactiveTextColor: Theme.dangerFg
                                    borderColor: Theme.dangerOxide
                                }
                            }

                            Text {
                                width: parent.width
                                text: toastCard.modelData.summary
                                color: Theme.chalkText
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(13)
                                font.weight: Font.DemiBold
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: toastCard.modelData.body && toastCard.modelData.body.length > 0
                                width: parent.width
                                text: toastCard.modelData.body
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                wrapMode: Text.WordWrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }

                        IconButton {
                            iconText: "󰅖"
                            variant: "ghost"
                            radius: Theme.chamferSm
                            buttonSize: Profile.isTablet ? 44 : 28
                            accessibleLabel: "通知を閉じる"
                            onClicked: {
                                if (root.notificationService) {
                                    root.notificationService.dismissToast(toastCard.modelData.id);
                                }
                            }
                        }
                    }

                    // Action buttons (if notification provides actions).
                    Row {
                        visible: root._actionsList(toastCard.modelData.actions).length > 0
                        spacing: 6

                        Repeater {
                            model: root._actionsList(toastCard.modelData.actions)
                            delegate: ChamferSurface {
                                id: actBtn
                                required property var modelData
                                readonly property int parentNotifId: toastCard.modelData.id

                                height: Profile.isTablet ? 44 : 28
                                width: Math.max(Profile.isTablet ? 44 : 0, actText.implicitWidth + 18)
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: actArea.pressed ? Theme.surfacePress : Theme.flintPlate
                                borderColor: toastCard.isCritical ? Theme.dangerOxide : Theme.hairlineOuter
                                borderWidth: Theme.borderWidth

                                Text {
                                    id: actText
                                    anchors.centerIn: parent
                                    text: actBtn.modelData.text || actBtn.modelData.identifier
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: actArea
                                    anchors.fill: parent
                                    hoverEnabled: false
                                    onClicked: {
                                        if (root.notificationService) {
                                            root.notificationService.invokeAction(actBtn.parentNotifId, actBtn.modelData.identifier);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
