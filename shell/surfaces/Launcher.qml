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

    property bool active: false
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

    readonly property var resultItems: {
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
            const appMatches = appRegistry ? appRegistry.search(effectiveTerm).slice(0, 32) : [];
            if (effectiveTerm.length > 0 && configuredSnippets.length > 0) {
                const snipMatches = LauncherCustom.searchSnippets(configuredSnippets, effectiveTerm, 3);
                if (snipMatches.length > 0) {
                    return appMatches.concat(snipMatches);
                }
            }
            return appMatches;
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

    function activateSelected() {
        if (selectedIndex < 0 || selectedIndex >= resultItems.length) return;
        activateItem(resultItems[selectedIndex]);
    }

    function activateItem(item) {
        if (!item) return;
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

                    width: listView.width
                    height: 48
                    radius: 12
                    color: isSelected ? Theme.accent : (rowMouse.containsMouse ? Theme.surfaceTonal : "transparent")

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Left visual: AppIcon / Emoji / Service status dot / Calc '='
                        AppIcon {
                            visible: root.effectiveMode === "apps"
                            anchors.verticalCenter: parent.verticalCenter
                            appId: root.effectiveMode === "apps" ? String(rowItem.modelData.id || "") : ""
                            label: root.effectiveMode === "apps" ? String(rowItem.modelData.name || "") : ""
                            iconSource: root.effectiveMode === "apps" ? (rowItem.modelData.iconSource || "") : ""
                            isAndroid: root.effectiveMode === "apps" && !!rowItem.modelData.isAndroid
                            iconSize: 32
                        }

                        Rectangle {
                            visible: root.effectiveMode !== "apps"
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            radius: 9
                            color: rowItem.isSelected ? Theme.accentHover : Theme.surfaceTonal

                            Text {
                                anchors.centerIn: parent
                                text: root.effectiveMode === "emoji"
                                    ? String(rowItem.modelData.char || "")
                                    : (root.effectiveMode === "calc"
                                        ? (rowItem.modelData.ok ? "=" : "!")
                                        : (rowItem.modelData.activeState === "active" ? "●" : "○"))
                                color: root.effectiveMode === "svc"
                                    ? (rowItem.modelData.activeState === "active" ? Theme.ok : Theme.inkMuted)
                                    : (rowItem.isSelected ? Theme.accentFg : Theme.inkHi)
                                font.family: Theme.fontSans
                                font.pixelSize: root.effectiveMode === "emoji" ? 18 : 14
                            }
                        }

                        // Primary label
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(80, parent.width - (root.effectiveMode === "svc" ? 210 : 120))
                            spacing: 1

                            Text {
                                width: parent.width
                                text: root.effectiveMode === "calc"
                                    ? (rowItem.modelData.ok ? String(rowItem.modelData.formatted) : String(rowItem.modelData.error))
                                    : String(rowItem.modelData.name || "")
                                color: rowItem.isSelected ? Theme.accentFg : Theme.inkHi
                                font.family: root.effectiveMode === "calc" ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: root.effectiveMode === "calc" ? 16 : 14
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: text.length > 0
                                width: parent.width
                                text: root.effectiveMode === "apps"
                                    ? String(rowItem.modelData.genericName || rowItem.modelData.comment || "")
                                    : (root.effectiveMode === "svc"
                                        ? String(rowItem.modelData.description || "")
                                        : (root.effectiveMode === "calc"
                                            ? String(rowItem.modelData.expression || "")
                                            : String(rowItem.modelData.category || "")))
                                color: rowItem.isSelected ? Theme.accentFg : Theme.inkMuted
                                opacity: rowItem.isSelected ? 0.78 : 1.0
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        // Right tag or systemd action icons
                        Text {
                            visible: root.effectiveMode !== "svc"
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.effectiveMode === "apps"
                                ? String(rowItem.modelData.id || "")
                                : (root.effectiveMode === "calc" ? (rowItem.modelData.ok ? "copy" : "") : "copy")
                            color: rowItem.isSelected ? Theme.accentFg : Theme.inkMuted
                            opacity: 0.7
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            elide: Text.ElideLeft
                            width: 72
                            horizontalAlignment: Text.AlignRight
                        }

                        Row {
                            visible: root.effectiveMode === "svc"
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
                        anchors.rightMargin: root.effectiveMode === "svc" ? 96 : 0
                        hoverEnabled: !Profile.isTablet
                        onClicked: {
                            root.selectedIndex = rowItem.index;
                            root.activateItem(rowItem.modelData);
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
