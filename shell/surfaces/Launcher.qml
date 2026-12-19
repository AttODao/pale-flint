pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../compositor"
import "../components"
import "../core/AppSearch.js" as AppSearch
import "../core/LauncherCustomModel.js" as LauncherCustom

// Unified Spotlight-style Launcher: Apps, /emo, /svc, /snip, custom /prefixes, and safe Calc.
// Centered 600px (PC) / 720px (tablet) overlay with keyboard & touch navigation.
PanelWindow {
    id: root

    property var appRegistry: null
    property var systemdService: null
    property var clipboardService: null
    property var tabletWindowService: null
    property var oskAutoService: null

    property var _pendingLaunchIntent: null

    property bool active: false
    onActiveChanged: {
        if (!active && root.oskAutoService) {
            root.oskAutoService.setShellInputFocused(false, "launcher");
        }
    }
    property string activeMode: "apps" // "apps" | "emoji" | "svc" | "calc" | "snippets"
    property string queryText: ""
    property int selectedIndex: 0
    property var emojis: []

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-launcher"
    color: "transparent"

    readonly property var customCommands: (Config.launcher && Config.launcher.customCommands && typeof Config.launcher.customCommands === "object")
        ? Config.launcher.customCommands
        : ({})
    readonly property var configuredSnippets: (Config.launcher && Array.isArray(Config.launcher.snippets))
        ? Config.launcher.snippets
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
        if (effectiveMode === "svc" && systemdService) {
            systemdService.refresh();
        }
    }

    Component.onCompleted: _loadEmojis()

    function _loadEmojis() {
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../data/emojis.json"), false);
            xhr.send();
            if (xhr.status === 0 || xhr.status === 200) {
                const parsed = JSON.parse(xhr.responseText);
                if (Array.isArray(parsed)) {
                    emojis = parsed;
                    return;
                }
            }
        } catch (e) {
            // Fallback below
        }
        emojis = [
            { char: "😀", name: "grinning face", keywords: ["smile", "happy"], category: "smileys" },
            { char: "🚀", name: "rocket", keywords: ["launch", "ship"], category: "objects" },
            { char: "✨", name: "sparkles", keywords: ["clean", "shiny"], category: "symbols" }
        ];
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
        const activeBefore = (CompositorAdapter.activeToplevel && CompositorAdapter.activeToplevel.address)
            ? String(CompositorAdapter.activeToplevel.address)
            : "";
        _pendingLaunchIntent = {
            action: action,
            appId: String(item.id || ""),
            activeBefore: activeBefore
        };
        launchIntentTimer.restart();
        if (appRegistry) appRegistry.launchApp(item);
        close();
    }

    Timer {
        id: launchIntentTimer
        interval: 3000
        repeat: false
        onTriggered: root._pendingLaunchIntent = null
    }

    Connections {
        target: CompositorAdapter
        function onToplevelOpened(toplevel) {
            const intent = root._pendingLaunchIntent;
            if (!intent || !toplevel || !toplevel.address) return;
            root._pendingLaunchIntent = null;
            launchIntentTimer.stop();
            const addr = String(toplevel.address);
            if (intent.action === "split") {
                if (root.tabletWindowService) {
                    root.tabletWindowService.enterSplit(addr, intent.activeBefore);
                } else {
                    CompositorAdapter.snapToplevel(addr, "left");
                }
            } else if (intent.action === "freeform") {
                if (root.tabletWindowService) {
                    root.tabletWindowService.toggleFreeform(addr);
                } else {
                    CompositorAdapter.setFloating(addr, true);
                }
            }
        }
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

    PopupScrim {
        anchors.fill: parent
        active: root.active
        onDismissed: root.close()
    }

    Surface {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Profile.isTablet ? -Math.round(Profile.navBarHeight / 2) - 24 : -32
        width: Math.min(parent.width - 32, Profile.isTablet ? 720 : 600)
        implicitHeight: Math.min(parent.height - 96 - Profile.navBarHeight, contentCol.implicitHeight + (Profile.isTablet ? 40 : 32))
        opacity: root.active ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionStandard
                easing.type: Easing.OutCubic
            }
        }
        height: implicitHeight
        radius: Profile.isTablet ? 26 : 22
        elevation: "panel"

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Profile.isTablet ? 20 : 16
            spacing: 12

            // Search input bar
            Rectangle {
                width: parent.width
                height: 48
                radius: 14
                color: Theme.surfaceTonal
                border.width: 1
                border.color: searchInput.activeFocus ? Theme.focusRing : Theme.hairline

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
                        color: Theme.inkMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(18)
                    }

                    TextInput {
                        id: searchInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 64
                        text: root.queryText
                        onActiveFocusChanged: {
                            if (root.oskAutoService) {
                                root.oskAutoService.setShellInputFocused(activeFocus && root.active, "launcher");
                            }
                        }
                        onTextChanged: {
                            root.queryText = text;
                            root.selectedIndex = 0;
                        }
                        color: Theme.inkHi
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentFg
                        font.family: Theme.fontSans
                        font.pixelSize: 16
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
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: root.effectiveMode === "emoji" ? "Search emojis..."
                                : (root.effectiveMode === "svc" ? "Filter systemd units..."
                                : (root.effectiveMode === "snippets" ? "Search snippets to copy..."
                                : (root.effectiveMode === "calc" ? "Calculate expression, e.g. (2 + 3) * 4"
                                : (root.configuredSnippets.length > 0 ? "Search apps, /emo, /svc, /snip, =calc" : "Search apps, /emo, /svc, =calc"))))
                            color: Theme.inkFaint
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(15)
                        }
                    }

                    IconButton {
                        visible: root.queryText.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "✕"
                        variant: "ghost"
                        buttonSize: 28
                        onClicked: {
                            root.queryText = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            // Mode selector pills
            Row {
                spacing: 6

                Repeater {
                    model: root.modePills

                    delegate: Rectangle {
                        id: modePill
                        required property var modelData
                        readonly property bool isOn: root.effectiveMode === modePill.modelData.id

                        height: Profile.isTablet ? 34 : 30
                        width: pillRow.implicitWidth + 24
                        radius: Math.round(height / 2)
                        color: isOn ? Theme.accent : (pillMouse.pressed ? Theme.surfacePress : Theme.surfaceTonal)
                        border.width: 1
                        border.color: Theme.hairline

                        Row {
                            id: pillRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modePill.modelData.icon
                                color: modePill.isOn ? Theme.accentFg : Theme.inkMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.px(13)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modePill.modelData.label
                                color: modePill.isOn ? Theme.accentFg : Theme.inkMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            onClicked: root.setMode(modePill.modelData.id)
                        }
                    }
                }

                // Active custom prefix pill hint
                Rectangle {
                    visible: root.customMatch.matched
                    height: Profile.isTablet ? 34 : 30
                    width: customPillRow.implicitWidth + 24
                    radius: Math.round(height / 2)
                    color: Theme.accent
                    border.width: 1
                    border.color: Theme.hairline

                    Row {
                        id: customPillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String((root.customMatch.commandDef && root.customMatch.commandDef.icon) || "󰘳")
                            color: Theme.accentFg
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(13)
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.customMatch.token + (root.customMatch.commandDef && root.customMatch.commandDef.label ? (" · " + root.customMatch.commandDef.label) : "")
                            color: Theme.accentFg
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            font.weight: Font.Medium
                        }
                    }
                }
            }

            // Results list
            ListView {
                id: listView
                width: parent.width
                height: Math.min(360, Math.max(56, root.resultItems.length * 52))
                clip: true
                spacing: 4
                model: root.resultItems

                delegate: Rectangle {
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
                    readonly property bool showQuickAppActions: isAppRow && (isSelected || (!Profile.isTablet && rowMouse.containsMouse))

                    width: listView.width
                    height: 48
                    radius: 12
                    color: isSelected ? Theme.accent : (rowMouse.containsMouse ? Theme.surfaceTonal : "transparent")

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Left visual: AppIcon / Emoji / Slash / Custom / Snippet / Service status dot / Calc '='
                        AppIcon {
                            visible: rowItem.isAppRow
                            anchors.verticalCenter: parent.verticalCenter
                            appId: rowItem.isAppRow ? String(rowItem.modelData.id || "") : ""
                            label: rowItem.isAppRow ? String(rowItem.modelData.name || "") : ""
                            iconSource: rowItem.isAppRow ? (rowItem.modelData.iconSource || "") : ""
                            isAndroid: rowItem.isAppRow && !!rowItem.modelData.isAndroid
                            iconSize: 32
                        }

                        Rectangle {
                            visible: !rowItem.isAppRow
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            radius: 9
                            color: rowItem.isSelected ? Theme.accentHover : Theme.surfaceTonal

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
                                                    : (rowItem.modelData.activeState === "active" ? "●" : "○")))))
                                color: (root.effectiveMode === "svc" && !rowItem.isSlashHint)
                                    ? (rowItem.modelData.activeState === "active" ? Theme.ok : Theme.inkMuted)
                                    : (rowItem.isSelected ? Theme.accentFg : Theme.inkHi)
                                font.family: (rowItem.isSlashHint || rowItem.isCustomRow || rowItem.isSnippetRow) ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: (root.effectiveMode === "emoji" && !rowItem.isSlashHint) ? 18 : 14
                            }
                        }

                        // Primary label
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - (root.effectiveMode === "svc" && !rowItem.isSlashHint ? 210 : 128))
                            spacing: 1

                            Text {
                                width: parent.width
                                text: rowItem.isSlashHint
                                    ? ("/" + String(rowItem.modelData.prefix || "") + "  " + String(rowItem.modelData.label || ""))
                                    : (rowItem.isCalcRow
                                        ? (rowItem.modelData.ok ? String(rowItem.modelData.formatted) : String(rowItem.modelData.error))
                                        : String(rowItem.modelData.name || ""))
                                color: rowItem.isSelected ? Theme.accentFg : Theme.inkHi
                                font.family: rowItem.isCalcRow ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: rowItem.isCalcRow ? 16 : 14
                                font.weight: Font.Medium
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
                                color: rowItem.isSelected ? Theme.accentFg : Theme.inkMuted
                                opacity: rowItem.isSelected ? 0.78 : 1.0
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        // Right tag (hidden when quick app actions or systemd actions are shown)
                        Text {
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
                            color: rowItem.isSelected ? Theme.accentFg : Theme.inkMuted
                            opacity: 0.7
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            elide: Text.ElideLeft
                            width: 72
                            horizontalAlignment: Text.AlignRight
                        }

                        // Subtle quick-float / quick-split actions on hovered/selected app rows
                        Row {
                            visible: rowItem.showQuickAppActions
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            IconButton {
                                iconText: "󰖯"
                                variant: "ghost"
                                buttonSize: 32
                                accessibleLabel: "Launch floating"
                                onClicked: root._launchWithIntent(rowItem.modelData, "freeform")
                            }

                            IconButton {
                                iconText: "󰤼"
                                variant: "ghost"
                                buttonSize: 32
                                accessibleLabel: "Launch in split"
                                onClicked: root._launchWithIntent(rowItem.modelData, "split")
                            }
                        }

                        Row {
                            visible: root.effectiveMode === "svc" && !rowItem.isSlashHint
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(rowItem.modelData.scope || "")
                                color: rowItem.isSelected ? Theme.accentFg : Theme.inkMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                width: 44
                            }

                            IconButton {
                                iconText: rowItem.modelData.activeState === "active" ? "󰓛" : "󰐊"
                                variant: "ghost"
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
                        anchors.rightMargin: (root.effectiveMode === "svc" && !rowItem.isSlashHint)
                            ? 96
                            : (rowItem.showQuickAppActions ? 80 : 0)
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

            // Empty state
            Text {
                visible: root.resultItems.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.effectiveMode === "calc"
                    ? "Enter an expression (e.g. 2 + 3 * 4, sqrt(81))"
                    : "No matching results"
                color: Theme.inkMuted
                font.family: Theme.fontSans
                font.pixelSize: 13
                topPadding: 8
                bottomPadding: 8
            }
        }
    }
}
