pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"
import "../core/ListUtil.js" as ListUtil
import "../compositor"
import "../components"
import "../core/AppSearch.js" as AppSearch
import "../core/LauncherCustomModel.js" as LauncherCustom
import "../core/Strings.js" as Strings

// Unified Spotlight-style Launcher (Architectural Mineral): Apps, /emo, /svc, /snip, custom /prefixes, and safe Calc.
// Centered 600px (PC) / 720px (tablet) chamfered overlay with RecessedWell search & Pale Chalk selection inlay.
OverlayPanelWindow {
    id: root

    property var appRegistry: null
    property var systemdService: null
    property var clipboardService: null
    property var tabletWindowService: null
    property var oskAutoService: null

    onActiveChanged: {
        if (!active && root.oskAutoService) {
            root.oskAutoService.setShellInputFocused(false, "launcher");
        }
    }
    property string activeMode: "apps" // "apps" | "emoji" | "svc" | "calc" | "snippets"
    property string queryText: ""
    property int selectedIndex: 0
    property var emojis: []
    property bool emojiLoadFailed: false
    property bool _emojisLoaded: false
    property bool _emojisLoading: false
    property string svcActionError: ""

    Connections {
        target: (root.systemdService && typeof root.systemdService.objectName === "string" && typeof root.systemdService.runAction === "function")
            ? root.systemdService
            : null
        function onActionFinished(unitName, action, ok) {
            if (ok) {
                root.svcActionError = "";
            } else {
                root.svcActionError = "Failed to " + action + " " + unitName + ".";
            }
        }
    }

    panelNamespace: "pale-flint-launcher"
    fadeOutDuration: Theme.motionEmphasized
    onDismissRequested: root.close()

    readonly property var customCommands: (Config.launcher && Config.launcher.customCommands && typeof Config.launcher.customCommands === "object")
        ? Config.launcher.customCommands
        : ({})
    readonly property var configuredSnippets: (Config.launcher && ListUtil.isListLike(Config.launcher.snippets))
        ? ListUtil.toArray(Config.launcher.snippets)
        : []

    readonly property var customMatch: LauncherCustom.parseCustomPrefix(queryText, customCommands)
    readonly property string _trimmedQuery: String(queryText || "").replace(/^\s+/, "")
    readonly property bool isSnipPrefix: !customMatch.matched
        && (_trimmedQuery === "/snip" || _trimmedQuery.indexOf("/snip ") === 0)

    readonly property var parsedQuery: AppSearch.parseQuery(queryText, activeMode)
    readonly property string effectiveMode: customMatch.matched
        ? "custom"
        : (isSnipPrefix ? "snippets" : parsedQuery.mode)
    readonly property string effectiveTerm: customMatch.matched
        ? customMatch.arg
        : (isSnipPrefix ? _trimmedQuery.slice(5).trim() : parsedQuery.term)

    readonly property bool systemdUnitsEnabled: !Config.integrations || !Config.integrations.systemdUnits || Config.integrations.systemdUnits.enabled !== false

    readonly property var modePills: {
        const pills = [
            { id: "apps", label: "Apps", icon: "󰀻" },
            { id: "emoji", label: "/emo", icon: "󰞅" }
        ];
        if (systemdUnitsEnabled) {
            pills.push({ id: "svc", label: "/svc", icon: "󰒓" });
        }
        pills.push({ id: "calc", label: "Calc", icon: "󰪚" });
        if (configuredSnippets.length > 0) {
            pills.push({ id: "snippets", label: "/snip", icon: "󰆏" });
        }
        return pills;
    }

    readonly property var calcResult: effectiveMode === "calc"
        ? AppSearch.evaluateCalc(effectiveTerm)
        : ({ ok: false, error: "", value: null, formatted: "" })

    readonly property var slashHints: (!customMatch.matched && !isSnipPrefix && parsedQuery.prefix === "")
        ? LauncherCustom.listSlashCommands(queryText, customCommands, {
            systemdUnitsEnabled: systemdUnitsEnabled,
            hasSnippets: configuredSnippets.length > 0
        })
        : []

    readonly property var resultItems: {
        if (slashHints.length > 0) {
            return slashHints;
        }
        if (effectiveMode === "custom" && customMatch.matched && customMatch.commandDef) {
            const def = customMatch.commandDef;
            const built = LauncherCustom.buildCustomExec(def, customMatch.arg);
            return [{
                _isCustom: true,
                name: String(def.label || ("/" + customMatch.prefix)),
                icon: String(def.icon || "󰘳"),
                mode: String(def.mode || "exec"),
                arg: customMatch.arg,
                commandDef: def,
                payloadPreview: built.payload,
                kind: built.kind
            }];
        }
        if (effectiveMode === "snippets") {
            return LauncherCustom.searchSnippets(configuredSnippets, effectiveTerm, 32);
        }
        if (effectiveMode === "apps") {
            let out = appRegistry ? appRegistry.search(effectiveTerm).slice(0, 32) : [];
            if (effectiveTerm.length > 0 && AppSearch.looksLikeImplicitMath(effectiveTerm)) {
                const inlineCalc = AppSearch.evaluateCalc(effectiveTerm);
                if (inlineCalc.ok) {
                    out = [{
                        _isInlineCalc: true,
                        ok: true,
                        formatted: inlineCalc.formatted,
                        expression: effectiveTerm,
                        name: inlineCalc.formatted
                    }].concat(out);
                }
            }
            if (effectiveTerm.length > 0 && configuredSnippets.length > 0) {
                const snipMatches = LauncherCustom.searchSnippets(configuredSnippets, effectiveTerm, 3);
                if (snipMatches.length > 0) {
                    out = out.concat(snipMatches);
                }
            }
            return out;
        }
        if (effectiveMode === "emoji") {
            return AppSearch.searchEmojis(emojis, effectiveTerm, 48);
        }
        if (effectiveMode === "svc") {
            return (systemdUnitsEnabled && systemdService) ? systemdService.search(effectiveTerm, 32) : [];
        }
        if (effectiveMode === "calc") {
            if (effectiveTerm.length === 0) return [];
            return [{
                ok: calcResult.ok,
                formatted: calcResult.formatted,
                error: calcResult.error,
                expression: effectiveTerm
            }];
        }
        return [];
    }

    onResultItemsChanged: {
        if (selectedIndex >= resultItems.length) {
            selectedIndex = Math.max(0, resultItems.length - 1);
        }
    }

    onEffectiveModeChanged: {
        selectedIndex = 0;
        svcActionError = "";
        if (effectiveMode === "svc" && systemdService) {
            systemdService.refresh();
        } else if (effectiveMode === "emoji") {
            _ensureEmojisLoaded();
        }
    }

    function _ensureEmojisLoaded() {
        if (_emojisLoaded || _emojisLoading) return;
        _emojisLoading = true;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../data/emojis.json"), true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root._emojisLoading = false;
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText) {
                try {
                    const parsed = JSON.parse(String(xhr.responseText));
                    if (ListUtil.isListLike(parsed)) {
                        root.emojis = ListUtil.toArray(parsed);
                        root.emojiLoadFailed = false;
                        root._emojisLoaded = true;
                        return;
                    }
                } catch (e) {
                    // fall through to error state
                }
            }
            root.emojis = [];
            root.emojiLoadFailed = true;
        };
        xhr.send();
    }

    function open(mode) {
        const nextMode = (mode === "emoji" || mode === "emo") ? "emoji"
            : (mode === "snippets" || mode === "snip") ? "snippets"
            : (mode === "svc" || mode === "calc") ? mode : "apps";
        activeMode = nextMode;
        queryText = "";
        selectedIndex = 0;
        active = true;
        if (nextMode === "svc" && systemdService) {
            systemdService.refresh();
        } else if (nextMode === "emoji") {
            _ensureEmojisLoaded();
        }
        focusTimer.restart();
    }

    function close() {
        active = false;
        queryText = "";
        selectedIndex = 0;
    }

    function toggle(mode) {
        if (active && (!mode || mode === activeMode)) {
            close();
        } else {
            open(mode || "apps");
        }
    }

    function setMode(mode) {
        activeMode = mode;
        selectedIndex = 0;
        // Strip prefix if user clicked a mode pill explicitly
        if (customMatch.matched || isSnipPrefix
                || queryText.indexOf("/emo") === 0 || queryText.indexOf("/svc") === 0 || queryText.indexOf("=") === 0) {
            queryText = effectiveTerm;
        }
        if (mode === "svc" && systemdService) {
            systemdService.refresh();
        }
        searchInput.forceActiveFocus();
    }

    function cycleMode(delta) {
        if (!modePills || modePills.length === 0) return;
        let idx = 0;
        for (let i = 0; i < modePills.length; i++) {
            if (modePills[i].id === effectiveMode) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + delta + modePills.length) % modePills.length;
        setMode(modePills[nextIdx].id);
    }

    function _launchWithIntent(item, action) {
        if (!item) return;
        if (appRegistry && typeof appRegistry.launchWithIntent === "function") {
            appRegistry.launchWithIntent(item, action);
        } else if (appRegistry) {
            appRegistry.launchApp(item);
        }
        close();
    }

    function activateSelected() {
        if (selectedIndex < 0 || selectedIndex >= resultItems.length) return;
        activateItem(resultItems[selectedIndex]);
    }

    function activateItem(item) {
        if (!item) return;
        if (item._isSlashHint) {
            queryText = "/" + item.prefix + " ";
            selectedIndex = 0;
            searchInput.forceActiveFocus();
            searchInput.cursorPosition = queryText.length;
            return;
        }
        if (item._isInlineCalc) {
            if (item.ok && item.formatted && clipboardService) {
                clipboardService.copyText(item.formatted);
                close();
            }
            return;
        }
        if (effectiveMode === "custom" || item._isCustom) {
            const built = LauncherCustom.buildCustomExec(item.commandDef, item.arg);
            if (built.kind === "url") {
                if (built.payload.length > 0) {
                    CompositorAdapter.execApp("xdg-open " + LauncherCustom.shellQuote(built.payload));
                }
            } else if (built.kind === "copy") {
                if (clipboardService && built.payload.length > 0) {
                    clipboardService.copyText(built.payload);
                }
            } else {
                if (built.payload.length > 0) {
                    CompositorAdapter.execApp(built.payload);
                }
            }
            close();
        } else if (effectiveMode === "snippets" || item._isSnippet) {
            if (clipboardService && item.text) clipboardService.copyText(item.text);
            close();
        } else if (effectiveMode === "apps") {
            if (appRegistry) appRegistry.launchApp(item);
            close();
        } else if (effectiveMode === "emoji") {
            if (clipboardService && item.char) clipboardService.copyText(item.char);
            close();
        } else if (effectiveMode === "svc") {
            if (systemdService && item.name) {
                const action = (item.activeState === "active") ? "restart" : "start";
                systemdService.runAction(item.name, item.scope, action);
            }
        } else if (effectiveMode === "calc") {
            if (item.ok && item.formatted && clipboardService) {
                clipboardService.copyText(item.formatted);
                close();
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 16
        repeat: false
        onTriggered: searchInput.forceActiveFocus()
    }

    Surface {
        id: panel
        readonly property int maxTabletListHeight: Math.min(360, Math.max(56, Math.round(parent.height * 0.50) - 160))
        anchors.horizontalCenter: parent.horizontalCenter
        y: Profile.isTablet
            ? (Profile.barHeight + 36)
            : Math.max(24, Math.round((parent.height - height) / 2) - 32)
        width: Math.max(0, Math.min(parent.width - 32, Profile.isTablet ? 720 : 600))
        implicitHeight: Profile.isTablet
            ? Math.max(0, Math.min(Math.round(parent.height * 0.50), contentCol.implicitHeight + 40))
            : Math.max(0, Math.min(parent.height - 96 - Profile.navBarHeight, contentCol.implicitHeight + 32))
        height: implicitHeight
        transformOrigin: Item.Top
        scale: root.active ? 1.0 : 0.96
        opacity: root.active ? 1.0 : 0.0

        transform: Translate {
            y: root.active ? 0 : -16

            Behavior on y {
                NumberAnimation {
                    duration: Theme.motionEmphasized
                    easing.type: Easing.OutQuint
                }
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionEmphasized
                easing.type: Easing.OutQuint
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionEmphasized
                easing.type: Easing.OutQuint
            }
        }
        radius: Theme.chamferLg
        elevation: "panel"

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Profile.isTablet ? 20 : 16
            spacing: 12

            // Search input bar
            RecessedWell {
                width: parent.width
                height: 48
                fillColor: Theme.flintWell
                topBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellBorder
                bottomBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.effectiveMode === "custom" ? String((root.customMatch.commandDef && root.customMatch.commandDef.icon) || "󰘳")
                            : (root.effectiveMode === "snippets" ? "󰆏"
                            : (root.effectiveMode === "emoji" ? "󰞅"
                            : (root.effectiveMode === "svc" ? "󰒓"
                            : (root.effectiveMode === "calc" ? "󰪚" : "󰍉"))))
                        color: searchInput.activeFocus ? Theme.sparkAmber : Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(18)
                    }

                    TextInput {
                        id: searchInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - (root.queryText.length > 0 ? (clearBtn.width + 38) : 28)
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Launcher search (" + root.effectiveMode + ")"
                        text: root.queryText
                        onActiveFocusChanged: {
                            if (root.oskAutoService) {
                                const focused = !!(activeFocus && root.active);
                                root.oskAutoService.setShellInputFocused(focused, "launcher", focused ? searchInput : null);
                            }
                        }
                        onTextChanged: {
                            root.queryText = text;
                            root.selectedIndex = 0;
                        }
                        color: Theme.chalkText
                        selectionColor: Theme.chalkSurface
                        selectedTextColor: Theme.inkOnChalk
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(16)
                        clip: true

                        Keys.onEscapePressed: root.close()
                        Keys.onUpPressed: {
                            if (root.resultItems.length > 0) {
                                root.selectedIndex = (root.selectedIndex - 1 + root.resultItems.length) % root.resultItems.length;
                                listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }
                        Keys.onDownPressed: {
                            if (root.resultItems.length > 0) {
                                root.selectedIndex = (root.selectedIndex + 1) % root.resultItems.length;
                                listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }
                        Keys.onReturnPressed: root.activateSelected()
                        Keys.onEnterPressed: root.activateSelected()
                        Keys.onTabPressed: function(event) {
                            root.cycleMode(1);
                            event.accepted = true;
                        }
                        Keys.onBacktabPressed: function(event) {
                            root.cycleMode(-1);
                            event.accepted = true;
                        }
                        Keys.onPressed: function(event) {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N) {
                                if (root.resultItems.length > 0) {
                                    root.selectedIndex = (root.selectedIndex + 1) % root.resultItems.length;
                                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                                }
                                event.accepted = true;
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                                if (root.resultItems.length > 0) {
                                    root.selectedIndex = (root.selectedIndex - 1 + root.resultItems.length) % root.resultItems.length;
                                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                                }
                                event.accepted = true;
                            } else if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_S) {
                                if (root.effectiveMode === "svc" && root.systemdService && root.selectedIndex >= 0 && root.selectedIndex < root.resultItems.length) {
                                    const item = root.resultItems[root.selectedIndex];
                                    if (item && item.name && item.activeState === "active") {
                                        root.systemdService.runAction(item.name, item.scope, "stop");
                                    }
                                    event.accepted = true;
                                }
                            } else if ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_F) {
                                if (root.effectiveMode === "apps" && root.selectedIndex >= 0 && root.selectedIndex < root.resultItems.length) {
                                    const app = root.resultItems[root.selectedIndex];
                                    if (app && !app._isSlashHint && !app._isInlineCalc && !app._isSnippet) {
                                        root._launchWithIntent(app, "freeform");
                                    }
                                    event.accepted = true;
                                }
                            } else if ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_S) {
                                if (root.effectiveMode === "apps" && root.selectedIndex >= 0 && root.selectedIndex < root.resultItems.length) {
                                    const app = root.resultItems[root.selectedIndex];
                                    if (app && !app._isSlashHint && !app._isInlineCalc && !app._isSnippet) {
                                        root._launchWithIntent(app, "split");
                                    }
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: root.effectiveMode === "emoji" ? Strings.t("launcherSearchEmoji", Config.locale)
                                : (root.effectiveMode === "svc" ? Strings.t("launcherSearchSvc", Config.locale)
                                : (root.effectiveMode === "snippets" ? Strings.t("launcherSearchSnip", Config.locale)
                                : (root.effectiveMode === "calc" ? Strings.t("launcherSearchCalc", Config.locale)
                                : (root.configuredSnippets.length > 0 ? Strings.t("launcherSearchAppsWithSnip", Config.locale) : Strings.t("launcherSearchApps", Config.locale)))))
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(15)
                        }
                    }

                    IconButton {
                        id: clearBtn
                        visible: root.queryText.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "✕"
                        variant: "ghost"
                        buttonSize: 28
                        accessibleLabel: "Clear search"
                        onClicked: {
                            root.queryText = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            // Mode selector badges
            Row {
                spacing: 6

                Repeater {
                    model: root.modePills

                    delegate: Item {
                        id: modePillWrap
                        required property var modelData
                        readonly property bool isOn: root.effectiveMode === modePillWrap.modelData.id

                        width: pillRow.implicitWidth + 22
                        height: Profile.isTablet ? 44 : 30
                        Accessible.role: Accessible.Button
                        Accessible.name: String(modePillWrap.modelData.label || "")

                        ChamferSurface {
                            id: modePill
                            anchors.centerIn: parent
                            width: parent.width
                            height: Profile.isTablet ? 36 : 30
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: modePillWrap.isOn ? Theme.chalkSurface : (pillMouse.pressed ? Theme.surfacePress : Theme.flintPlate)
                            borderColor: modePillWrap.isOn ? Theme.chalkSurface : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth
                            cornerNotch: modePillWrap.isOn
                            sparkColor: Theme.sparkAmber

                            Row {
                                id: pillRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modePillWrap.modelData.icon
                                    color: modePillWrap.isOn ? Theme.inkOnChalk : Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(13)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(modePillWrap.modelData.label || "").toUpperCase()
                                    color: modePillWrap.isOn ? Theme.inkOnChalk : Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.px(11)
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 0.6
                                }
                            }
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            cursorShape: !Profile.isTablet ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.setMode(modePillWrap.modelData.id)
                        }
                    }
                }

                // Active custom prefix badge hint
                ChamferSurface {
                    visible: root.customMatch.matched
                    height: Profile.isTablet ? 34 : 30
                    width: customPillRow.implicitWidth + 22
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: Theme.chalkSurface
                    borderColor: Theme.chalkSurface
                    borderWidth: Theme.borderWidth
                    cornerNotch: true
                    sparkColor: Theme.sparkAmber

                    Row {
                        id: customPillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String((root.customMatch.commandDef && root.customMatch.commandDef.icon) || "󰘳")
                            color: Theme.inkOnChalk
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(13)
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.customMatch.token + (root.customMatch.commandDef && root.customMatch.commandDef.label ? (" · " + root.customMatch.commandDef.label) : "")
                            color: Theme.inkOnChalk
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(11)
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // Results list
            ListView {
                id: listView
                width: parent.width
                height: Math.min(
                    Profile.isTablet ? panel.maxTabletListHeight : 360,
                    Math.max(56, root.resultItems.length * 52)
                )
                clip: true
                spacing: 4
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
                model: root.resultItems

                delegate: ChamferSurface {
                    id: rowItem
                    required property var modelData
                    required property int index

                    readonly property bool isSelected: rowItem.index === root.selectedIndex
                    readonly property bool isSlashHint: !!rowItem.modelData._isSlashHint
                    readonly property bool isInlineCalc: !!rowItem.modelData._isInlineCalc
                    readonly property bool isSnippetRow: !!rowItem.modelData._isSnippet || root.effectiveMode === "snippets"
                    readonly property bool isCustomRow: !!rowItem.modelData._isCustom || root.effectiveMode === "custom"
                    readonly property bool isCalcRow: isInlineCalc || root.effectiveMode === "calc"
                    readonly property bool isAppRow: root.effectiveMode === "apps" && !isSlashHint && !isInlineCalc && !isSnippetRow && !isCustomRow
                    readonly property bool showQuickAppActions: isAppRow && (Profile.isTablet || isSelected || rowMouse.containsMouse)

                    width: listView.width
                    height: 48
                    chamferTL: false
                    chamferTR: true
                    chamferBL: false
                    chamferBR: false
                    chamferSize: Theme.chamferSm
                    fillColor: isSelected ? Theme.chalkSurface : (rowMouse.containsMouse ? Theme.surfaceHigh : "transparent")
                    borderColor: isSelected ? Theme.chalkSurface : (rowMouse.containsMouse ? Theme.hairlineOuter : "transparent")
                    borderWidth: (isSelected || rowMouse.containsMouse) ? Theme.borderWidth : 0
                    cornerNotch: isSelected
                    sparkColor: Theme.sparkAmber

                    Row {
                        id: rowContent
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: Profile.isTablet ? 8 : 12
                        spacing: 12

                        // Left visual: Colored AppIcon / Emoji / Slash / Custom / Snippet / Service dot / Calc '='
                        AppIcon {
                            id: appIconItem
                            visible: rowItem.isAppRow
                            anchors.verticalCenter: parent.verticalCenter
                            appId: rowItem.isAppRow ? String(rowItem.modelData.id || "") : ""
                            label: rowItem.isAppRow ? String(rowItem.modelData.name || "") : ""
                            iconSource: rowItem.isAppRow ? (rowItem.modelData.iconSource || "") : ""
                            isAndroid: rowItem.isAppRow
                                && (!Config.tablet || !Config.tablet.droidloom || Config.tablet.droidloom.showAndroidBadge !== false)
                                && !!rowItem.modelData.isAndroid
                            iconSize: 32
                        }

                        ChamferSurface {
                            id: altIconItem
                            visible: !rowItem.isAppRow
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: rowItem.isSelected ? Theme.flintBase : Theme.flintWell
                            borderColor: rowItem.isSelected ? Theme.flintBase : Theme.hairlineOuter
                            borderWidth: Theme.borderWidth

                            Text {
                                anchors.centerIn: parent
                                text: rowItem.isSlashHint
                                    ? String(rowItem.modelData.icon || "󰘳")
                                    : (rowItem.isCalcRow
                                        ? (rowItem.modelData.ok ? "=" : "!")
                                        : (rowItem.isCustomRow
                                            ? String(rowItem.modelData.icon || "󰘳")
                                            : (rowItem.isSnippetRow
                                                ? "󰆏"
                                                : (root.effectiveMode === "emoji"
                                                    ? String(rowItem.modelData.char || "")
                                                    : (rowItem.modelData.activeState === "active" ? "◆" : "◇")))))
                                color: (root.effectiveMode === "svc" && !rowItem.isSlashHint)
                                    ? (rowItem.modelData.activeState === "active" ? Theme.sparkAmber : Theme.flintTextMuted)
                                    : Theme.chalkText
                                font.family: (rowItem.isSlashHint || rowItem.isCustomRow || rowItem.isSnippetRow) ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: (root.effectiveMode === "emoji" && !rowItem.isSlashHint) ? 18 : 14
                            }
                        }

                        // Primary label (computed dynamically from actual sibling widths so tablet /svc never overflows)
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property real leadingW: rowItem.isAppRow ? appIconItem.width : altIconItem.width
                            readonly property real trailingW: svcActionsRow.visible
                                ? svcActionsRow.implicitWidth
                                : (quickAppActionsRow.visible
                                    ? quickAppActionsRow.implicitWidth
                                    : (trailingTag.visible ? trailingTag.width : 0))
                            readonly property real overheadW: trailingW > 0
                                ? (rowContent.spacing * 2)
                                : rowContent.spacing
                            width: Math.max(80, rowContent.width - leadingW - trailingW - overheadW)
                            spacing: 1

                            Text {
                                width: parent.width
                                text: rowItem.isSlashHint
                                    ? ("/" + String(rowItem.modelData.prefix || "") + "  " + String(rowItem.modelData.label || ""))
                                    : (rowItem.isCalcRow
                                        ? (rowItem.modelData.ok ? String(rowItem.modelData.formatted) : String(rowItem.modelData.error))
                                        : String(rowItem.modelData.name || ""))
                                color: rowItem.isSelected ? Theme.inkOnChalk : Theme.chalkText
                                font.family: rowItem.isCalcRow ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: Theme.px(rowItem.isCalcRow ? 16 : 14)
                                font.weight: rowItem.isSelected ? Font.DemiBold : Font.Medium
                                font.features: rowItem.isCalcRow ? ({ "tnum": 1 }) : ({})
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: text.length > 0
                                width: parent.width
                                text: rowItem.isSlashHint
                                    ? String(rowItem.modelData.description || "")
                                    : (rowItem.isCalcRow
                                        ? String(rowItem.modelData.expression || "")
                                        : (rowItem.isSnippetRow
                                            ? String(rowItem.modelData.text || "")
                                            : (rowItem.isCustomRow
                                                ? String(rowItem.modelData.payloadPreview || "")
                                                : (rowItem.isAppRow
                                                    ? String(rowItem.modelData.genericName || rowItem.modelData.comment || "")
                                                    : (root.effectiveMode === "svc"
                                                        ? String(rowItem.modelData.description || "")
                                                        : String(rowItem.modelData.category || ""))))))
                                color: rowItem.isSelected ? Theme.inkOnChalk : Theme.flintTextMuted
                                opacity: 1.0
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(11)
                                elide: Text.ElideRight
                            }
                        }

                        // Right tag (hidden when quick app actions or systemd actions are shown)
                        Text {
                            id: trailingTag
                            visible: !(root.effectiveMode === "svc" && !rowItem.isSlashHint) && !rowItem.showQuickAppActions
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowItem.isSlashHint
                                ? "complete"
                                : (rowItem.isCalcRow
                                    ? (rowItem.modelData.ok ? "copy" : "")
                                    : (rowItem.isCustomRow
                                        ? String(rowItem.modelData.mode || "run")
                                        : (rowItem.isSnippetRow
                                            ? "copy"
                                            : (rowItem.isAppRow ? String(rowItem.modelData.id || "") : "copy"))))
                            color: rowItem.isSelected ? Theme.inkOnChalk : Theme.flintTextMuted
                            opacity: 1.0
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            elide: Text.ElideLeft
                            width: Math.min(implicitWidth, Profile.isTablet ? 132 : 168)
                            horizontalAlignment: Text.AlignRight
                        }

                        // Quick-float / quick-split actions (always visible on tablet app rows).
                        Row {
                            id: quickAppActionsRow
                            visible: rowItem.showQuickAppActions
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            IconButton {
                                iconText: "󰖲"
                                variant: "ghost"
                                iconColorOverride: rowItem.isSelected ? Theme.inkOnChalk : "transparent"
                                buttonSize: Profile.isTablet ? 48 : 32
                                accessibleLabel: "フローティングで開く"
                                onClicked: root._launchWithIntent(rowItem.modelData, "freeform")
                            }

                            IconButton {
                                iconText: "󰤼"
                                variant: "ghost"
                                iconColorOverride: rowItem.isSelected ? Theme.inkOnChalk : "transparent"
                                buttonSize: Profile.isTablet ? 48 : 32
                                accessibleLabel: "Split View で開く"
                                onClicked: root._launchWithIntent(rowItem.modelData, "split")
                            }
                        }

                        Row {
                            id: svcActionsRow
                            visible: root.effectiveMode === "svc" && !rowItem.isSlashHint
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(rowItem.modelData.scope || "")
                                color: rowItem.isSelected ? Theme.inkOnChalk : Theme.inkMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(11)
                                width: 44
                            }

                            IconButton {
                                iconText: rowItem.modelData.activeState === "active" ? "󰓛" : "󰐊"
                                variant: "ghost"
                                iconColorOverride: rowItem.isSelected ? Theme.inkOnChalk : "transparent"
                                buttonSize: 32
                                accessibleLabel: rowItem.modelData.activeState === "active" ? "Stop" : "Start"
                                onClicked: {
                                    if (root.systemdService) {
                                        root.systemdService.runAction(
                                            rowItem.modelData.name,
                                            rowItem.modelData.scope,
                                            rowItem.modelData.activeState === "active" ? "stop" : "start"
                                        );
                                    }
                                }
                            }

                            IconButton {
                                iconText: "󰜉"
                                variant: "ghost"
                                iconColorOverride: rowItem.isSelected ? Theme.inkOnChalk : "transparent"
                                buttonSize: 32
                                accessibleLabel: "Restart"
                                onClicked: {
                                    if (root.systemdService) {
                                        root.systemdService.runAction(
                                            rowItem.modelData.name,
                                            rowItem.modelData.scope,
                                            "restart"
                                        );
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        anchors.rightMargin: rowContent.anchors.rightMargin
                            + (svcActionsRow.visible
                                ? (svcActionsRow.implicitWidth + rowContent.spacing)
                                : (quickAppActionsRow.visible
                                    ? (quickAppActionsRow.implicitWidth + rowContent.spacing)
                                    : 0))
                        hoverEnabled: !Profile.isTablet
                        acceptedButtons: (!Profile.isTablet && rowItem.isAppRow)
                            ? (Qt.LeftButton | Qt.RightButton)
                            : Qt.LeftButton
                        onClicked: function(mouse) {
                            root.selectedIndex = rowItem.index;
                            if (!Profile.isTablet && rowItem.isAppRow && mouse.button === Qt.RightButton) {
                                root._launchWithIntent(rowItem.modelData, "freeform");
                            } else {
                                root.activateItem(rowItem.modelData);
                            }
                        }
                    }
                }
            }

            // Systemd action error banner
            Text {
                visible: root.effectiveMode === "svc" && (root.svcActionError.length > 0 || (root.systemdService && root.systemdService.lastError && String(root.systemdService.lastError).length > 0))
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.svcActionError.length > 0 ? root.svcActionError : String(root.systemdService && root.systemdService.lastError ? root.systemdService.lastError : "")
                color: Theme.dangerOxide
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(12)
                wrapMode: Text.Wrap
            }

            // Empty / loading / error state
            Text {
                visible: root.resultItems.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: (root.effectiveMode === "emoji" && root.emojiLoadFailed)
                    ? "Emoji catalog unavailable (failed to read emojis.json)."
                    : (root.effectiveMode === "svc" && root.systemdService && root.systemdService.loading)
                        ? "Loading systemd units..."
                        : (root.effectiveMode === "calc"
                            ? "Enter an expression (e.g. 2 + 3 * 4, sqrt(81))"
                            : ("No matching " + root.effectiveMode + ". Clear the query or switch mode."))
                color: (root.effectiveMode === "emoji" && root.emojiLoadFailed) ? Theme.dangerOxide : Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.px(13)
                topPadding: 8
                bottomPadding: 8
                wrapMode: Text.Wrap
            }
        }
    }
}
