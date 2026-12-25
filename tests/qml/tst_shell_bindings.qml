import QtQuick
import QtTest

TestCase {
    id: testCase
    name: "ShellBindingsTests"

    function _readRelativeFile(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function _extractVariantsBlocks(src) {
        const blocks = [];
        const re = /\bVariants\s*\{/g;
        let m;
        while ((m = re.exec(src)) !== null) {
            const start = m.index;
            const openIdx = src.indexOf("{", start);
            if (openIdx < 0) continue;
            let depth = 0;
            let endIdx = -1;
            for (let i = openIdx; i < src.length; i++) {
                const ch = src.charAt(i);
                if (ch === "{") depth++;
                else if (ch === "}") {
                    depth--;
                    if (depth === 0) {
                        endIdx = i + 1;
                        break;
                    }
                }
            }
            if (endIdx > openIdx) {
                blocks.push(src.slice(start, endIdx));
            }
        }
        return blocks;
    }

    function _findSelfBindings(src) {
        const hits = [];
        const lines = String(src || "").split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const trimmed = lines[i].trim();
            if (trimmed.indexOf("//") === 0) continue;
            const m = trimmed.match(/^([a-zA-Z_][a-zA-Z0-9_]*)\s*:\s*([a-zA-Z_][a-zA-Z0-9_]*)\s*[,;]?$/);
            if (m && m[1] === m[2]) {
                hits.push(m[1] + ": " + m[2]);
            }
        }
        return hits;
    }

    function test_noSelfShadowingBindingsInShellAndVariants() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");

        const allShellHits = _findSelfBindings(shellSrc);
        compare(allShellHits.length, 0, "Unexpected self-bindings in shell.qml: " + allShellHits.join(", "));

        const files = [
            "../../shell/shell.qml",
            "../../shell/greeter.qml",
            "../../shell/surfaces/WallpaperLayer.qml"
        ];
        for (let f = 0; f < files.length; f++) {
            const src = _readRelativeFile(files[f]);
            verify(src.length > 0, "Failed to read " + files[f]);
            const blocks = _extractVariantsBlocks(src);
            verify(blocks.length > 0, "Expected at least one Variants block in " + files[f]);
            for (let b = 0; b < blocks.length; b++) {
                const hits = _findSelfBindings(blocks[b]);
                compare(hits.length, 0, "Self-binding in Variants block of " + files[f] + ": " + hits.join(", "));
            }
        }
    }

    function test_statusBarAndDockBindSvcIdsInVariants() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0);
        const blocks = _extractVariantsBlocks(shellSrc);

        let statusBarBlock = "";
        let dockBlock = "";
        for (let i = 0; i < blocks.length; i++) {
            if (blocks[i].indexOf("id: statusBarVariants") >= 0) statusBarBlock = blocks[i];
            if (blocks[i].indexOf("id: dockVariants") >= 0) dockBlock = blocks[i];
        }
        verify(statusBarBlock.length > 0, "Missing statusBarVariants block");
        verify(dockBlock.length > 0, "Missing dockVariants block");

        const statusBarExpected = [
            "audioService: audioSvc",
            "brightnessService: brightnessSvc",
            "mprisService: mprisSvc",
            "powerService: powerSvc",
            "networkService: networkSvc",
            "bluetoothService: bluetoothSvc",
            "notificationService: notificationSvc",
            "customBarModuleService: customBarModuleSvc",
            "sysmonService: sysmonSvc"
        ];
        for (let s = 0; s < statusBarExpected.length; s++) {
            verify(statusBarBlock.indexOf(statusBarExpected[s]) >= 0, "Missing in statusBarVariants: " + statusBarExpected[s]);
        }

        const dockExpected = [
            "appRegistry: appRegistrySvc",
            "notificationService: notificationSvc",
            "tabletWindowService: tabletWindowSvc",
            "slideOverService: slideOverSvc"
        ];
        for (let d = 0; d < dockExpected.length; d++) {
            verify(dockBlock.indexOf(dockExpected[d]) >= 0, "Missing in dockVariants: " + dockExpected[d]);
        }
    }

    function test_hyprlandAdapterRefreshesToplevelsAndIsQVariantListSafe() {
        const src = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(src.length > 0, "Failed to read HyprlandAdapter.qml");
        verify(src.indexOf("Array.isArray(toplevels)") < 0, "HyprlandAdapter.qml must not use Array.isArray(toplevels)");
        verify(src.indexOf("Hyprland.refreshToplevels()") >= 0, "HyprlandAdapter.qml must call Hyprland.refreshToplevels()");
        verify(src.indexOf("onRawEvent") >= 0, "HyprlandAdapter.qml must listen to Hyprland.rawEvent");
    }

    function test_gameModeSingleGuardAndBackgroundAudioWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("function performPanelToggle(") >= 0, "Missing performPanelToggle helper");
        verify(shellSrc.indexOf("function performHomeShow()") >= 0, "Missing performHomeShow helper");
        verify(shellSrc.indexOf("function performSlideOverAction(") >= 0, "Missing performSlideOverAction helper");
        verify(shellSrc.indexOf("onHomeRequested: root.performHomeShow()") >= 0, "Home requests must bypass second guard via performHomeShow()");
        verify(shellSrc.indexOf("onRecentsRequested: root.performPanelToggle(\"recents\", true)") >= 0, "NavBar recents must bypass second guard");
        verify(shellSrc.indexOf("root.dispatchBinding(bindingStr, true);") >= 0, "NavBar corner bindings must bypass second guard");
        verify(shellSrc.indexOf("BackgroundAudioService {") >= 0, "BackgroundAudioService must be instantiated in shell.qml");
        verify(shellSrc.indexOf("dpmsOff: root.dpmsOff") >= 0, "BackgroundAudioService must bind dpmsOff");

        const slideSrc = _readRelativeFile("../../shell/surfaces/SlideOverBar.qml");
        verify(slideSrc.length > 0, "Failed to read SlideOverBar.qml");
        verify(slideSrc.indexOf("_swipedInward") >= 0, "SlideOverBar must guard onClicked after inward swipe onReleased");
        verify(slideSrc.indexOf("visible: !root.isVisible && root.stackCount > 0 && !(root.gameModeService && root.gameModeService.suppressTouchGestures)") >= 0,
               "SlideOverBar pullTabWindow must hide when gameModeService.suppressTouchGestures is true");

        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.indexOf("readonly property bool gameModeSuppressTouch: !!(gameModeService && gameModeService.suppressTouchGestures)") >= 0,
               "NavBar must expose gameModeSuppressTouch");
        verify(navSrc.indexOf("visible: root.isGestureMode && !root.gameModeSuppressTouch") >= 0,
               "NavBar gesturePillWindow must hide when gameModeSuppressTouch is true");
        verify(navSrc.indexOf("onGameModeSuppressTouchChanged:") >= 0,
               "NavBar must reset dockRevealProgress when gameModeSuppressTouch becomes true");

        const triggerSrc = _readRelativeFile("../../shell/surfaces/StatusBarPeekTrigger.qml");
        verify(triggerSrc.indexOf("property bool gameModeSuppressTouch: false") >= 0,
               "StatusBarPeekTrigger must expose gameModeSuppressTouch");
        verify(triggerSrc.indexOf("gameModeSuppressTouch: root.gameModeSuppressTouch") >= 0,
               "StatusBarPeekTrigger must pass gameModeSuppressTouch to BarLayoutModel.computeStatusBarState");

        const stashSrc = _readRelativeFile("../../shell/surfaces/FreeformStashTab.qml");
        verify(stashSrc.indexOf("property bool gameModeSuppressTouch: false") >= 0,
               "FreeformStashTab must expose gameModeSuppressTouch");
        verify(stashSrc.indexOf("visible: stashedCount > 0 && !root.gameModeSuppressTouch") >= 0,
               "FreeformStashTab must hide when gameModeSuppressTouch is true");

        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.indexOf("property bool gameModeSuppressTouch: false") >= 0,
               "Dock must expose gameModeSuppressTouch");
        verify(dockSrc.indexOf("onGameModeSuppressTouchChanged:") >= 0,
               "Dock must react to gameModeSuppressTouch changes by hiding active peek");
        verify(dockSrc.indexOf("gameModeSuppressTouch: root.gameModeSuppressTouch") >= 0,
               "Dock must pass gameModeSuppressTouch into DockController");
        const wsIdx = dockSrc.indexOf("readonly property int activeWorkspaceId:");
        verify(wsIdx >= 0, "Dock must define activeWorkspaceId");
        const wsBlock = dockSrc.slice(wsIdx, wsIdx + 550);
        verify(wsBlock.indexOf("const activeWs = CompositorAdapter.activeWorkspace;") >= 0,
               "Dock activeWorkspaceId must reactively read CompositorAdapter.activeWorkspace");
        verify(wsBlock.indexOf("const focusedMon = CompositorAdapter.focusedMonitor;") >= 0,
               "Dock activeWorkspaceId must read CompositorAdapter.focusedMonitor");

        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        const refreshIdx = hyprSrc.indexOf("function _refreshToplevels()");
        verify(refreshIdx >= 0, "HyprlandAdapter must define _refreshToplevels()");
        const refreshBlock = hyprSrc.slice(refreshIdx, refreshIdx + 700);
        verify(refreshBlock.indexOf("Hyprland.refreshMonitors") >= 0,
               "HyprlandAdapter._refreshToplevels must refresh monitors when available");
        verify(refreshBlock.indexOf("Hyprland.refreshWorkspaces") >= 0,
               "HyprlandAdapter._refreshToplevels must refresh workspaces when available");

        verify(shellSrc.indexOf("gameModeSuppressTouch: gameModeSvc.suppressTouchGestures") >= 0,
               "shell.qml must wire gameModeSuppressTouch: gameModeSvc.suppressTouchGestures");
        const dockInstIdx = shellSrc.indexOf("Dock {");
        verify(dockInstIdx >= 0, "shell.qml must instantiate Dock");
        const dockInstBlock = shellSrc.slice(dockInstIdx, dockInstIdx + 450);
        verify(dockInstBlock.indexOf("gameModeSuppressTouch: gameModeSvc.suppressTouchGestures") >= 0,
               "shell.qml must pass gameModeSuppressTouch: gameModeSvc.suppressTouchGestures to Dock");

        const recentsIdx = shellSrc.indexOf("\"recents\": {");
        verify(recentsIdx >= 0, "shell.qml _overlayRegistry must define recents");
        const recentsBlock = shellSrc.slice(recentsIdx, recentsIdx + 240);
        verify(recentsBlock.indexOf("guardKey: \"recents:toggle\"") >= 0,
               "shell.qml recents panel entry must set guardKey: \"recents:toggle\"");
    }

    function test_startupLockRestoreCheckWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("DisplayModeModel.js") >= 0, "shell.qml must import DisplayModeModel.js");
        verify(shellSrc.indexOf("CompositorAdapter.queryMonitorsJson") >= 0, "shell.qml must call CompositorAdapter.queryMonitorsJson");
        verify(shellSrc.indexOf("HYPRLAND_INSTANCE_SIGNATURE") >= 0, "shell.qml must check HYPRLAND_INSTANCE_SIGNATURE");
        verify(shellSrc.indexOf("DisplayModeModel.isHyprlandSessionLocked") >= 0, "shell.qml must call DisplayModeModel.isHyprlandSessionLocked");
        verify(shellSrc.indexOf("lockScreen.lock()") >= 0, "shell.qml must call lockScreen.lock()");
    }

    function test_overlayRegistryAndUnifiedDispatchWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("readonly property var _overlayRegistry:") >= 0, "shell.qml must define _overlayRegistry");
        verify(shellSrc.indexOf("\"switcher\": {") >= 0, "_overlayRegistry must include switcher");
        verify(shellSrc.indexOf("onSessionMenuRequested: root.performPanelToggle(\"session\", true)") >= 0, "StatusBar.onSessionMenuRequested must route through performPanelToggle");
        verify(shellSrc.indexOf("ipcRouter.dispatch(act.target, action, rest,") >= 0, "dispatchBinding must delegate to ipcRouter.dispatch");
        verify(shellSrc.indexOf("Theme.toggleMode()") < 0, "shell.qml must not duplicate Theme.toggleMode()");
        verify(shellSrc.indexOf("Profile.setConvergenceOverride(") < 0, "shell.qml must not duplicate Profile.setConvergenceOverride()");
        verify(shellSrc.indexOf("Profile.setTabletDisplayMode(") < 0, "shell.qml must not duplicate Profile.setTabletDisplayMode()");

        const ccSrc = _readRelativeFile("../../shell/surfaces/ControlCenter.qml");
        verify(ccSrc.indexOf("anchors.topMargin: Profile.barHeight + 8") >= 0, "ControlCenter must use Profile.barHeight");
        verify(ccSrc.indexOf("Config.bar.height") < 0, "ControlCenter must not bypass Profile.barHeight");

        const dmSrc = _readRelativeFile("../../shell/services/DisplayModeService.qml");
        verify(dmSrc.indexOf("_loggedUnavailable") < 0, "DisplayModeService must remove dead _loggedUnavailable");
        verify(dmSrc.indexOf("preferredHz") < 0, "DisplayModeService must remove unused preferredHz state write");

        const overlayBase = _readRelativeFile("../../shell/components/OverlayPanelWindow.qml");
        verify(overlayBase.indexOf("root.active || root._fadeActive || root.keepVisible") >= 0, "OverlayPanelWindow must retain visibility during fade-out");
        verify(overlayBase.indexOf("id: fadeOutTimer") >= 0, "OverlayPanelWindow must use a fadeOutTimer");

        const migratedPanels = [
            "AttosJobsPanel", "ClipboardPanel", "ControlCenter", "Launcher",
            "NotificationShade", "PolkitDialog", "QuickNotePanel", "QuickSettingsShade",
            "RecentsOverview", "SessionMenu", "TailscalePopup",
            "WindowSwitcher"
        ];
        for (let i = 0; i < migratedPanels.length; i++) {
            const pSrc = _readRelativeFile("../../shell/surfaces/" + migratedPanels[i] + ".qml");
            verify(pSrc.indexOf("OverlayPanelWindow {") >= 0, migratedPanels[i] + " must use OverlayPanelWindow");
        }
    }

    function test_sleepWatchAndPowerMenuWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("lockScreen.togglePowerMenu()") >= 0, "shell.qml must route session menu to lockScreen.togglePowerMenu() when locked");

        const idleSrc = _readRelativeFile("../../shell/services/IdleService.qml");
        verify(idleSrc.indexOf("pale-flint-sleep-watch") >= 0, "IdleService must run pale-flint-sleep-watch");
        verify(idleSrc.indexOf("resumeStampProc") < 0, "IdleService must remove resumeStampProc");

        const greeterSrc = _readRelativeFile("../../shell/greeter.qml");
        verify(greeterSrc.indexOf("pale-flint-sleep-watch") >= 0, "greeter.qml must run pale-flint-sleep-watch");
        verify(greeterSrc.indexOf("function _rearmMonitors()") >= 0, "greeter.qml must define _rearmMonitors()");
        verify(greeterSrc.indexOf("resumeStampProc") < 0, "greeter.qml must remove resumeStampProc");

        const sessionSrc = _readRelativeFile("../../shell/surfaces/SessionMenu.qml");
        verify(sessionSrc.indexOf("root.close();") >= 0, "SessionMenu must call root.close() in _runSystemctl");
        verify(sessionSrc.indexOf("active = false;") < 0, "SessionMenu must not assign active = false directly");
    }

    function test_elasticOverscrollAndNavBarDockRevealWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        const blocks = _extractVariantsBlocks(shellSrc);
        let dockBlock = "";
        let statusBarBlock = "";
        let triggerBlock = "";
        for (let i = 0; i < blocks.length; i++) {
            if (blocks[i].indexOf("id: dockVariants") >= 0) dockBlock = blocks[i];
            if (blocks[i].indexOf("id: statusBarVariants") >= 0) statusBarBlock = blocks[i];
            if (blocks[i].indexOf("id: statusBarTriggerVariants") >= 0) triggerBlock = blocks[i];
        }
        verify(dockBlock.indexOf("dragRevealProgress: navBar.dockRevealProgress") >= 0, "dockVariants must wire dragRevealProgress: navBar.dockRevealProgress");
        verify(statusBarBlock.indexOf("gameModeActive: gameModeSvc.active") >= 0, "statusBarVariants must wire gameModeActive");
        verify(triggerBlock.indexOf("gameModeActive: gameModeSvc.active") >= 0, "statusBarTriggerVariants must wire gameModeActive");
        verify(triggerBlock.indexOf("gameModeService: gameModeSvc") >= 0, "statusBarTriggerVariants must wire gameModeService");

        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.indexOf("property real dragRevealProgress: 0") >= 0, "Dock.qml must expose dragRevealProgress");
        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.indexOf("property real dockRevealProgress: 0") >= 0, "NavBar.qml must expose dockRevealProgress");
        verify(navSrc.indexOf("BottomGesture.classifyCornerSwipe(\"bl\"") >= 0, "NavBar.qml must call classifyCornerSwipe for bl");
        verify(navSrc.indexOf("BottomGesture.classifyCornerSwipe(\"br\"") >= 0, "NavBar.qml must call classifyCornerSwipe for br");

        const scrollableFiles = [
            "../../shell/components/BluetoothDrawer.qml",
            "../../shell/components/ConnectivitySubView.qml",
            "../../shell/components/IpadosControlCenterGrid.qml",
            "../../shell/components/TailscaleDrawer.qml",
            "../../shell/components/WifiDrawer.qml",
            "../../shell/surfaces/AttosJobsPanel.qml",
            "../../shell/surfaces/ClipboardPanel.qml",
            "../../shell/surfaces/ControlCenter.qml",
            "../../shell/surfaces/HomeScreenContent.qml",
            "../../shell/surfaces/Launcher.qml",
            "../../shell/surfaces/NotificationShade.qml",
            "../../shell/surfaces/QuickNotePanel.qml",
            "../../shell/surfaces/QuickSettingsShade.qml",
            "../../shell/surfaces/RecentsOverviewContent.qml",
            "../../shell/surfaces/settings/SettingsView.qml",
            "../../shell/surfaces/TailscalePopup.qml",
            "../../shell/surfaces/WindowSwitcher.qml"
        ];
        for (let i = 0; i < scrollableFiles.length; i++) {
            const src = _readRelativeFile(scrollableFiles[i]);
            verify(src.length > 0, "Failed to read " + scrollableFiles[i]);
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(src), scrollableFiles[i] + " must not unconditionally use Flickable.StopAtBounds");
            verify(src.indexOf("Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds") >= 0, scrollableFiles[i] + " must gate StopAtBounds on Theme.reducedMotion");
            verify(src.indexOf("Flickable.DragAndOvershootBounds") >= 0, scrollableFiles[i] + " must use Flickable.DragAndOvershootBounds");
            verify(src.indexOf("Flickable.FollowBoundsBehavior") >= 0, scrollableFiles[i] + " must use Flickable.FollowBoundsBehavior");
            verify(src.indexOf("Theme.flickDeceleration") >= 0, scrollableFiles[i] + " must use Theme.flickDeceleration");
            verify(src.indexOf("Theme.flickMaxVelocity") >= 0, scrollableFiles[i] + " must use Theme.flickMaxVelocity");
            verify(src.indexOf("Theme.elasticReboundMs") >= 0, scrollableFiles[i] + " must use Theme.elasticReboundMs");
        }
    }

    function test_waveP2HomeSpotlightAndTabletLauncherWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("onSpotlightRequested: ipcRouter.launcherOpen(\"apps\")") >= 0,
               "HomeScreen must wire onSpotlightRequested to ipcRouter.launcherOpen(\"apps\")");

        const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreen.qml");
        verify(homeSrc.indexOf("signal spotlightRequested()") >= 0, "HomeScreen.qml must declare spotlightRequested");
        verify(homeSrc.indexOf("onSpotlightRequested: root.spotlightRequested()") >= 0, "HomeScreen.qml must forward spotlightRequested");

        const homeContentSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
        verify(homeContentSrc.indexOf("Array.isArray(") < 0, "HomeScreenContent.qml must not use Array.isArray");
        verify(homeContentSrc.indexOf("Flickable.DragAndOvershootBounds") >= 0, "HomeScreenContent.qml must use elastic ListView");
        verify(homeContentSrc.indexOf("dragThreshold: 12") >= 0, "HomeScreenContent spotlightDrag must use dragThreshold: 12");
        verify(homeContentSrc.indexOf("grabPermissions: PointerHandler.CanTakeOverFromAnything") >= 0,
               "HomeScreenContent spotlightDrag must use CanTakeOverFromAnything");

        const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
        verify(launcherSrc.indexOf("OverlayPanelWindow {") >= 0, "Launcher.qml must keep OverlayPanelWindow root");
        const panelStart = launcherSrc.indexOf("id: panel");
        verify(panelStart >= 0, "Launcher.qml must define panel item");
        const panelEnd = launcherSrc.indexOf("Column {", panelStart);
        verify(panelEnd > panelStart, "Launcher.qml panel must contain Column");
        const panelBlock = launcherSrc.slice(panelStart, panelEnd);
        verify(panelBlock.indexOf("y: Profile.isTablet") >= 0,
               "Launcher.qml panel must position vertically via y: Profile.isTablet");
        verify(panelBlock.indexOf("anchors.top:") < 0 && panelBlock.indexOf("anchors.verticalCenter:") < 0,
               "Launcher.qml panel must NOT bind conflicting anchors.top + anchors.verticalCenter");
        verify(panelBlock.indexOf("height: implicitHeight") >= 0,
               "Launcher.qml panel must bind height: implicitHeight");
        verify(launcherSrc.indexOf("parent.height * 0.50") >= 0,
               "Launcher.qml must cap tablet height to 50% viewport");

        const overlayWinSrc = _readRelativeFile("../../shell/components/OverlayPanelWindow.qml");
        verify(overlayWinSrc.indexOf("exclusiveZone: -1") >= 0,
               "OverlayPanelWindow.qml must use exclusiveZone: -1");

        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.indexOf("readonly property bool overlayPeeking: ctrl.isOverlayPeek") >= 0,
               "Dock.qml must expose overlayPeeking");
        const scrimIdx = dockSrc.indexOf("id: scrimWindow");
        verify(scrimIdx >= 0, "Dock.qml must define scrimWindow");
        const scrimBlock = dockSrc.slice(scrimIdx, dockSrc.indexOf("id: pointerRevealTrigger", scrimIdx));
        verify(scrimBlock.indexOf("exclusiveZone: -1") >= 0,
               "Dock.qml scrimWindow must use exclusiveZone: -1");
        const ghostIdx = dockSrc.indexOf("id: dragGhostWindow");
        verify(ghostIdx >= 0, "Dock.qml must define dragGhostWindow");
        const ghostBlock = dockSrc.slice(ghostIdx);
        verify(ghostBlock.indexOf("exclusiveZone: -1") >= 0,
               "Dock.qml dragGhostWindow must use exclusiveZone: -1");
        verify(ghostBlock.indexOf("topReservePx") < 0,
               "Dock.qml dragGhostWindow must not subtract topReservePx");

        const fullOverlayFiles = [
            "../../shell/surfaces/ExtraDimOverlay.qml",
            "../../shell/surfaces/AppLaunchOverlay.qml",
            "../../shell/surfaces/HomeScreen.qml",
            "../../shell/surfaces/NotificationToasts.qml"
        ];
        for (let i = 0; i < fullOverlayFiles.length; i++) {
            const ovSrc = _readRelativeFile(fullOverlayFiles[i]);
            verify(ovSrc.length > 0, "Failed to read " + fullOverlayFiles[i]);
            verify(ovSrc.indexOf("exclusiveZone: -1") >= 0,
                   fullOverlayFiles[i] + " must use exclusiveZone: -1");
        }

        const openOvStart = shellSrc.indexOf("function openOverlay(");
        verify(openOvStart >= 0, "shell.qml must define openOverlay");
        const openOvBlock = shellSrc.slice(openOvStart, shellSrc.indexOf("function closeOverlay(", openOvStart));
        verify(openOvBlock.indexOf("root.dispatchDockAction(\"hide\")") >= 0,
               "shell.qml openOverlay must dismiss Dock via dispatchDockAction(\"hide\")");

        const toggleStart = shellSrc.indexOf("function performPanelToggle(");
        verify(toggleStart >= 0, "shell.qml must define performPanelToggle");
        const toggleBlock = shellSrc.slice(toggleStart, shellSrc.indexOf("function performHomeShow(", toggleStart));
        verify(toggleBlock.indexOf("root.dispatchDockAction(\"hide\")") >= 0,
               "shell.qml performPanelToggle must dismiss Dock when opening");

        verify(shellSrc.indexOf("activeWindowTrueFullscreen") >= 0,
               "shell.qml must define activeWindowTrueFullscreen");
        verify(shellSrc.indexOf("fullscreenSuppress: root.activeWindowTrueFullscreen || gameModeSvc.suppressToasts") >= 0,
               "shell.qml must suppress toasts only on true fullscreen or game mode");
        verify(shellSrc.indexOf("readonly property bool anyOverlayActive:") >= 0,
               "shell.qml must define anyOverlayActive");
        verify(shellSrc.indexOf("property bool anyDockPeeking: false") >= 0,
               "shell.qml must define anyDockPeeking");
        verify(shellSrc.indexOf("onLauncherRequested: ipcRouter.launcherOpen(\"apps\")") >= 0,
               "shell.qml must wire onLauncherRequested to ipcRouter.launcherOpen(\"apps\")");
    }

    function test_waveP3MultitaskDividerAndDockDragWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("MultitaskMenu {") >= 0, "shell.qml must instantiate MultitaskMenu");
        verify(shellSrc.indexOf("SplitDivider {") >= 0, "shell.qml must instantiate SplitDivider");
        verify(shellSrc.indexOf("\"multitask\": {") >= 0, "_overlayRegistry must include multitask");
        verify(shellSrc.indexOf("onPreviewZoneRequested:") >= 0, "SplitDivider must wire previewZoneRequested");
        verify(shellSrc.indexOf("onPreviewHideRequested: snapPreviewOverlay.hide()") >= 0, "SplitDivider must wire previewHideRequested");
        verify(shellSrc.indexOf("snapPreviewOverlay.showZone(zone, ratio, true)") >= 0, "SplitDivider must use persistent snap preview");

        const blocks = _extractVariantsBlocks(shellSrc);
        let dockBlock = "";
        let statusBarBlock = "";
        for (let i = 0; i < blocks.length; i++) {
            if (blocks[i].indexOf("id: dockVariants") >= 0) dockBlock = blocks[i];
            if (blocks[i].indexOf("id: statusBarVariants") >= 0) statusBarBlock = blocks[i];
        }
        verify(dockBlock.length > 0, "Missing dockVariants block");
        verify(dockBlock.indexOf("onDockDragZoneChanged:") >= 0, "dockVariants must wire onDockDragZoneChanged");
        verify(dockBlock.indexOf("onDockDragEnded: snapPreviewOverlay.hide()") >= 0, "dockVariants must wire onDockDragEnded");

        verify(shellSrc.indexOf("readonly property bool anyOverlayExceptMultitask:") >= 0,
               "shell.qml must define anyOverlayExceptMultitask");
        verify(shellSrc.indexOf("anyOverlayOpen: root.anyOverlayExceptMultitask") >= 0,
               "MultitaskMenu must bind anyOverlayOpen to root.anyOverlayExceptMultitask");
        verify(statusBarBlock.length > 0, "Missing statusBarVariants block");
        verify(statusBarBlock.indexOf("hasActiveToplevel:") >= 0,
               "statusBarVariants must bind hasActiveToplevel");
        verify(statusBarBlock.indexOf("multitaskActive: multitaskMenu.active") >= 0,
               "statusBarVariants must bind multitaskActive: multitaskMenu.active");
        verify(statusBarBlock.indexOf("onMultitaskRequested: root.performPanelToggle(\"multitask\", true)") >= 0,
               "statusBarVariants must wire onMultitaskRequested to performPanelToggle(\"multitask\", true)");
    }

    function test_waveP4MotionLayoutAndToastBannerWiring() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("mprisService: mprisSvc") >= 0, "shell.qml must wire mprisService to QuickSettingsShade");

        const qsIdx = shellSrc.indexOf("QuickSettingsShade {");
        verify(qsIdx >= 0, "Missing QuickSettingsShade instantiation in shell.qml");
        const qsSnippet = shellSrc.slice(qsIdx, qsIdx + 900);
        verify(qsSnippet.indexOf("mprisService: mprisSvc") >= 0, "QuickSettingsShade block must bind mprisService: mprisSvc");

        const qsSrc = _readRelativeFile("../../shell/surfaces/QuickSettingsShade.qml");
        verify(qsSrc.indexOf("OverlayPanelWindow {") >= 0, "QuickSettingsShade.qml must keep OverlayPanelWindow root");
        verify(qsSrc.indexOf("Item.TopRight") >= 0, "QuickSettingsShade must use Item.TopRight transformOrigin");
        verify(qsSrc.indexOf("Easing.OutQuint") >= 0, "QuickSettingsShade must use Easing.OutQuint");
        verify(qsSrc.indexOf("fadeOutDuration: Theme.motionEmphasized") >= 0, "QuickSettingsShade must bind fadeOutDuration to Theme.motionEmphasized");
        verify(qsSrc.indexOf("IpadosControlCenterGrid {") >= 0, "QuickSettingsShade must embed IpadosControlCenterGrid");

        const nsSrc = _readRelativeFile("../../shell/surfaces/NotificationShade.qml");
        verify(nsSrc.indexOf("OverlayPanelWindow {") >= 0, "NotificationShade.qml must keep OverlayPanelWindow root");
        verify(nsSrc.indexOf("Easing.OutQuint") >= 0, "NotificationShade must use Easing.OutQuint");
        verify(nsSrc.indexOf("fadeOutDuration: Theme.motionEmphasized") >= 0, "NotificationShade must bind fadeOutDuration to Theme.motionEmphasized");

        const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
        verify(launcherSrc.indexOf("OverlayPanelWindow {") >= 0, "Launcher.qml must keep OverlayPanelWindow root");
        verify(launcherSrc.indexOf("Item.Top") >= 0, "Launcher must use Item.Top transformOrigin");
        verify(launcherSrc.indexOf("Easing.OutQuint") >= 0, "Launcher must use Easing.OutQuint");
        verify(launcherSrc.indexOf("fadeOutDuration: Theme.motionEmphasized") >= 0, "Launcher must bind fadeOutDuration to Theme.motionEmphasized");

        const toastSrc = _readRelativeFile("../../shell/surfaces/NotificationToasts.qml");
        verify(toastSrc.indexOf("right: !Profile.isTablet") >= 0, "NotificationToasts must center on tablet and right-anchor on desktop");
        verify(toastSrc.indexOf("Profile.barHeight + 8") >= 0, "NotificationToasts must offset below Profile.barHeight on tablet");
        verify(toastSrc.indexOf("dy <= -40") >= 0, "NotificationToasts must dismiss on upward swipe dy <= -40");
        verify(toastSrc.indexOf("Easing.OutQuint") >= 0, "NotificationToasts must use Easing.OutQuint entry animation");

        const lockModelSrc = _readRelativeFile("../../shell/core/LockScreenModel.js");
        verify(lockModelSrc.indexOf("Array.isArray(") < 0, "LockScreenModel.js must not use Array.isArray");

        const ipadosCcSrc = _readRelativeFile("../../shell/components/IpadosControlCenterGrid.qml");
        verify(ipadosCcSrc.indexOf("Array.isArray(") < 0, "IpadosControlCenterGrid.qml must not use Array.isArray");
    }

    function test_waveM1MineralRegistryAndInvariants() {
        const coreQmldir = _readRelativeFile("../../shell/core/qmldir");
        verify(coreQmldir.indexOf("ChamferGeometry 1.0 ChamferGeometry.js") >= 0,
               "shell/core/qmldir must register ChamferGeometry.js");

        const compQmldir = _readRelativeFile("../../shell/components/qmldir");
        const mineralComponents = [
            "ChamferSurface",
            "RecessedWell",
            "InlayBadge",
            "SparklineReadout",
            "SegmentedMeter",
            "ChannelSlider",
            "MediaMiniCluster"
        ];
        for (let i = 0; i < mineralComponents.length; i++) {
            const name = mineralComponents[i];
            verify(compQmldir.indexOf(name + " 1.0 " + name + ".qml") >= 0,
                   "shell/components/qmldir must register " + name);
        }

        const chamferJs = _readRelativeFile("../../shell/core/ChamferGeometry.js");
        verify(chamferJs.length > 0 && chamferJs.indexOf("Array.isArray(") < 0,
               "ChamferGeometry.js must not use Array.isArray");
        verify(chamferJs.indexOf("import Quickshell") < 0,
               "ChamferGeometry.js must stay pure JS with zero Quickshell imports");

        const checkedQmls = [
            "ChamferSurface", "RecessedWell", "InlayBadge", "SparklineReadout",
            "SegmentedMeter", "ChannelSlider", "MediaMiniCluster",
            "Surface", "ToggleTile", "IconButton", "PopupScrim",
            "SegmentedChoiceRow", "ShadeFooterBar", "PeripheralBatteryStrip",
            "AppIcon", "PillSlider", "VerticalPillSlider"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        for (let j = 0; j < checkedQmls.length; j++) {
            const src = _readRelativeFile("../../shell/components/" + checkedQmls[j] + ".qml");
            verify(src.length > 0, "Failed to read component " + checkedQmls[j]);
            verify(src.indexOf("Array.isArray(") < 0, checkedQmls[j] + ".qml must not use Array.isArray");
            verify(!fracPixelRe.test(src), checkedQmls[j] + ".qml must not use fractional font.pixelSize");
        }

        const appIconSrc = _readRelativeFile("../../shell/components/AppIcon.qml");
        verify(appIconSrc.indexOf("ColorOverlay") < 0 && appIconSrc.indexOf("Desaturate") < 0 && appIconSrc.indexOf("layer.effect") < 0,
               "AppIcon.qml must preserve original colored icons with zero monochrome filters");
    }

    function test_waveM2StatusBarDockWorkspaceChromeInvariants() {
        const coreQmldir = _readRelativeFile("../../shell/core/qmldir");
        verify(coreQmldir.indexOf("DockReorderModel 1.0 DockReorderModel.js") >= 0,
               "shell/core/qmldir must register DockReorderModel.js");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        const blocks = _extractVariantsBlocks(shellSrc);
        let statusBarBlock = "";
        for (let i = 0; i < blocks.length; i++) {
            if (blocks[i].indexOf("id: statusBarVariants") >= 0) statusBarBlock = blocks[i];
        }
        verify(statusBarBlock.indexOf("controlCenterOpen: controlCenter.active") >= 0,
               "statusBarVariants must bind controlCenterOpen: controlCenter.active");
        verify(statusBarBlock.indexOf("isSplitActive: tabletWindowSvc.isSplitActive") >= 0,
               "statusBarVariants must bind isSplitActive: tabletWindowSvc.isSplitActive");
        verify(statusBarBlock.indexOf("isSlideOverActive: slideOverSvc.visible") >= 0,
               "statusBarVariants must bind isSlideOverActive: slideOverSvc.visible");

        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.indexOf("height: 2") >= 0 && navSrc.indexOf("Theme.chalkSurface") >= 0,
               "NavBar.qml must render 2px solid chalkSurface gesture bar");
        verify(navSrc.indexOf("dockRevealProgress") >= 0 && navSrc.indexOf("BottomGesture.classifyCornerSwipe") >= 0,
               "NavBar.qml must preserve bottom gesture and corner diagonal swipe wiring");

        const reorderJs = _readRelativeFile("../../shell/core/DockReorderModel.js");
        verify(reorderJs.length > 0 && reorderJs.indexOf("Array.isArray(") < 0,
               "DockReorderModel.js must not use Array.isArray");
        verify(reorderJs.indexOf("import Quickshell") < 0,
               "DockReorderModel.js must stay pure JS with zero Quickshell imports");

        const m2QmlFiles = [
            "../../shell/surfaces/StatusBar.qml",
            "../../shell/surfaces/StatusBarPeekTrigger.qml",
            "../../shell/surfaces/bar/BarModuleSlot.qml",
            "../../shell/surfaces/bar/BarPrivacyPopover.qml",
            "../../shell/surfaces/Dock.qml",
            "../../shell/surfaces/NavBar.qml",
            "../../shell/surfaces/MultitaskMenu.qml",
            "../../shell/surfaces/FreeformHeader.qml",
            "../../shell/surfaces/FreeformStashTab.qml",
            "../../shell/surfaces/SplitDivider.qml",
            "../../shell/surfaces/SlideOverBar.qml",
            "../../shell/surfaces/SnapPreviewOverlay.qml",
            "../../shell/services/DockController.qml",
            "../../shell/services/SysmonService.qml"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        for (let j = 0; j < m2QmlFiles.length; j++) {
            const src = _readRelativeFile(m2QmlFiles[j]);
            verify(src.length > 0, "Failed to read " + m2QmlFiles[j]);
            verify(src.indexOf("Array.isArray(") < 0, m2QmlFiles[j] + " must not use Array.isArray");
            verify(!fracPixelRe.test(src), m2QmlFiles[j] + " must not use fractional font.pixelSize");
        }
    }

    function test_waveM3HomeDrawerDroidloomAndShellBindings() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("id: homeDockCtrl") >= 0,
               "shell.qml must instantiate homeDockCtrl for HomeScreen pin toggles");
        verify(shellSrc.indexOf("dockController: homeDockCtrl") >= 0,
               "shell.qml must wire dockController into HomeScreen");
        verify(shellSrc.indexOf("droidloomService: droidloomSvc") >= 0,
               "shell.qml must wire droidloomService into HomeScreen");

        const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreen.qml");
        verify(homeSrc.indexOf("property var dockController: null") >= 0);
        verify(homeSrc.indexOf("property var droidloomService: null") >= 0);
        verify(homeSrc.indexOf("dockController: root.dockController") >= 0);
        verify(homeSrc.indexOf("droidloomService: root.droidloomService") >= 0);

        const homeContentSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
        verify(homeContentSrc.indexOf("homeQuickActionHighlightTile") >= 0);
        verify(homeContentSrc.indexOf("homeDrawerTabStrip") >= 0);
        verify(homeContentSrc.indexOf("homeDrawerGrid") >= 0);
        verify(homeContentSrc.indexOf("homeDrawerSwipeDrag") >= 0);
        verify(homeContentSrc.indexOf("Theme.drawerFill") >= 0);
        verify(homeContentSrc.indexOf("Theme.tabIdleFill") >= 0);

        const drawerJs = _readRelativeFile("../../shell/core/HomeDrawerModel.js");
        verify(drawerJs.length > 0 && drawerJs.indexOf("Array.isArray(") < 0,
               "HomeDrawerModel.js must not use Array.isArray");
        verify(drawerJs.indexOf("import Quickshell") < 0,
               "HomeDrawerModel.js must stay pure JS with zero Quickshell imports");

        const m3QmlFiles = [
            "../../shell/surfaces/HomeScreen.qml",
            "../../shell/surfaces/HomeScreenContent.qml",
            "../../shell/services/AppRegistry.qml",
            "../../shell/services/DroidloomService.qml"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        for (let k = 0; k < m3QmlFiles.length; k++) {
            const src = _readRelativeFile(m3QmlFiles[k]);
            verify(src.length > 0, "Failed to read " + m3QmlFiles[k]);
            verify(src.indexOf("Array.isArray(") < 0, m3QmlFiles[k] + " must not use Array.isArray");
            verify(!fracPixelRe.test(src), m3QmlFiles[k] + " must not use fractional font.pixelSize");
        }
    }

    function test_waveM4SecondarySurfacesDarkOnlyAndMineral() {
        const m4Files = [
            "../../shell/components/IpadosControlCenterGrid.qml",
            "../../shell/surfaces/QuickSettingsShade.qml",
            "../../shell/components/QuickSettingsTileGrid.qml",
            "../../shell/components/QuickSlidersAndMixer.qml",
            "../../shell/surfaces/ControlCenter.qml",
            "../../shell/components/WifiDrawer.qml",
            "../../shell/components/BluetoothDrawer.qml",
            "../../shell/components/ConnectivityDrawers.qml",
            "../../shell/components/ConnectivitySubView.qml",
            "../../shell/components/TailscaleDrawer.qml",
            "../../shell/surfaces/NotificationShade.qml",
            "../../shell/surfaces/NotificationToasts.qml",
            "../../shell/surfaces/CalendarPopover.qml",
            "../../shell/surfaces/TailscalePopup.qml",
            "../../shell/surfaces/AttosJobsPanel.qml",
            "../../shell/surfaces/Launcher.qml",
            "../../shell/surfaces/RecentsOverview.qml",
            "../../shell/surfaces/RecentsOverviewContent.qml",
            "../../shell/surfaces/WindowSwitcher.qml",
            "../../shell/surfaces/ClipboardPanel.qml",
            "../../shell/surfaces/QuickNotePanel.qml",
            "../../shell/surfaces/SettingsWindow.qml",
            "../../shell/surfaces/SessionMenu.qml",
            "../../shell/surfaces/PolkitDialog.qml",
            "../../shell/surfaces/OsdOverlay.qml",
            "../../shell/surfaces/ScreenshotPreviewToast.qml",
            "../../shell/surfaces/AppLaunchOverlay.qml",
            "../../shell/surfaces/AppLaunchOverlayContent.qml",
            "../../shell/surfaces/WallpaperLayer.qml",
            "../../shell/surfaces/ExtraDimOverlay.qml"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        const pillRadiusRe = /radius:\s*Math\.round\((height|width)\s*\/\s*2\)|Theme\.radiusPill/;
        const lightToggleRe = /Theme\.toggleMode\(|Theme\.setMode\(|Theme\.isLight/;
        for (let i = 0; i < m4Files.length; i++) {
            const path = m4Files[i];
            const src = _readRelativeFile(path);
            verify(src.length > 0, "Failed to read " + path);
            verify(src.indexOf("Array.isArray(") < 0, path + " must not use Array.isArray");
            verify(!fracPixelRe.test(src), path + " must not use fractional font.pixelSize");
            verify(!pillRadiusRe.test(src), path + " must not use pill radii");
            verify(!lightToggleRe.test(src), path + " must not expose Light/Dark theme toggles");
            verify(src.indexOf("MultiEffect") < 0, path + " must not apply blur effects");
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(src), path + " must not unconditionally use StopAtBounds");
        }

        const appSrc = _readRelativeFile("../../shell/surfaces/settings/AppearancePage.qml");
        verify(appSrc.indexOf("ARCHITECTURAL MINERAL // DARK") >= 0,
               "AppearancePage must show dark-only mineral indicator");
        verify(appSrc.indexOf("label: \"Light\"") < 0,
               "AppearancePage must remove Light mode toggle option");
    }

    function test_waveM5AuthGreeterDarkOnlyAndMineral() {
        const m5Files = [
            "../../shell/components/AuthScreenScaffold.qml",
            "../../shell/components/ClockHero.qml",
            "../../shell/components/PinKeypad.qml",
            "../../shell/components/PowerActions.qml",
            "../../shell/components/UserAvatar.qml",
            "../../shell/components/TouchKeyboard.qml",
            "../../shell/surfaces/LockScreen.qml",
            "../../shell/surfaces/GreeterView.qml",
            "../../shell/greeter.qml"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        const pillRadiusRe = /radius:\s*(Math\.round\()?[^;\n]*(height|width)\s*\/\s*2|radius:\s*(22|19|16|15|9|2\.5)\b|Theme\.radiusPill/;
        const lightToggleRe = /Theme\.toggleMode\(|Theme\.setMode\(|Theme\.isLight/;
        for (let i = 0; i < m5Files.length; i++) {
            const path = m5Files[i];
            const src = _readRelativeFile(path);
            verify(src.length > 0, "Failed to read " + path);
            verify(src.indexOf("Array.isArray(") < 0, path + " must not use Array.isArray");
            verify(!fracPixelRe.test(src), path + " must not use fractional font.pixelSize");
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(src), path + " must not unconditionally use StopAtBounds");
            verify(!pillRadiusRe.test(src), path + " must not use full-pill radii");
            verify(!lightToggleRe.test(src), path + " must not expose Light/Dark theme toggles");
        }

        const lockSrc = _readRelativeFile("../../shell/surfaces/LockScreen.qml");
        verify(lockSrc.indexOf("MultiEffect") < 0, "LockScreen.qml must not use MultiEffect blur");
        verify(lockSrc.indexOf("Gradient") < 0, "LockScreen.qml must use solid Theme.scrim without gradients");
        verify(lockSrc.indexOf("WlSessionLock") >= 0, "LockScreen.qml must preserve WlSessionLock");
        verify(lockSrc.indexOf("PamAuthService") >= 0, "LockScreen.qml must preserve PamAuthService");
        verify(lockSrc.indexOf("systemctl") >= 0, "LockScreen.qml must preserve systemctl power actions");

        const powerSrc = _readRelativeFile("../../shell/components/PowerActions.qml");
        verify(powerSrc.indexOf("ChamferSurface") >= 0, "PowerActions.qml must use ChamferSurface");
        verify(powerSrc.indexOf("systemctl") >= 0, "PowerActions.qml must invoke systemctl");
        verify(powerSrc.indexOf("loginctl") < 0, "PowerActions.qml must not use loginctl");

        const greeterSrc = _readRelativeFile("../../shell/greeter.qml");
        verify(greeterSrc.indexOf("PALE_FLINT_GREETER_CONFIG") >= 0, "greeter.qml must preserve PALE_FLINT_GREETER_CONFIG");
        verify(greeterSrc.indexOf("PALE_FLINT_GREETER_STATE") >= 0, "greeter.qml must preserve PALE_FLINT_GREETER_STATE");

        const greeterViewSrc = _readRelativeFile("../../shell/surfaces/GreeterView.qml");
        verify(greeterViewSrc.indexOf("InlayBadge") >= 0, "GreeterView.qml must use InlayBadge session chips");

        const greeterNixSrc = _readRelativeFile("../../nix/greeter-module.nix");
        verify(greeterNixSrc.indexOf("default = \"architectural-mineral\";") >= 0,
               "nix/greeter-module.nix must default palette to architectural-mineral");
        verify(greeterNixSrc.indexOf("if palette == \"monochrome-indigo\" then \"monochrome\" else palette") >= 0,
               "nix/greeter-module.nix must preserve monochrome-indigo normalization");

        const mockV6 = _readRelativeFile("../../docs/mock/pale-flint-v6.html");
        const mockV2 = _readRelativeFile("../../docs/mock/pale-flint-v2.html");
        verify(mockV6.length > 0, "docs/mock/pale-flint-v6.html must exist");
        verify(mockV2.length > 0, "docs/mock/pale-flint-v2.html must be retained");
    }

    function test_waveP1DarkResumeAndNotificationWakeWiring() {
        const modelJs = _readRelativeFile("../../shell/core/NotificationWakeModel.js");
        verify(modelJs.length > 0, "NotificationWakeModel.js must exist");
        verify(modelJs.indexOf("Array.isArray(") < 0, "NotificationWakeModel.js must not use Array.isArray");
        verify(modelJs.indexOf("import Quickshell") < 0, "NotificationWakeModel.js must stay pure JS");

        const notifSrc = _readRelativeFile("../../shell/services/NotificationService.qml");
        verify(notifSrc.indexOf("signal notificationArrived(var record)") >= 0,
               "NotificationService must declare notificationArrived");
        verify(notifSrc.indexOf("root.notificationArrived(rec)") >= 0,
               "NotificationService must emit notificationArrived");

        const idleSrc = _readRelativeFile("../../shell/services/IdleService.qml");
        verify(idleSrc.indexOf("NotificationWakeModel.parseSleepWatchEvent") >= 0,
               "IdleService must parse sleep-watch events with NotificationWakeModel");
        verify(idleSrc.indexOf("suspendOnAc") >= 0, "IdleService must support suspendOnAc");
        verify(idleSrc.indexOf("property bool isCharging: false") >= 0, "IdleService must expose isCharging");
        verify(idleSrc.indexOf("property bool acOnline: false") >= 0, "IdleService must expose acOnline");
        verify(idleSrc.indexOf("pale-flint-power-toggle") >= 0 && idleSrc.indexOf("\"--idle-suspend\"") >= 0 && idleSrc.indexOf("\"--no-suspend-on-ac\"") >= 0,
               "IdleService suspendProc must route through pale-flint-power-toggle --idle-suspend");
        verify(idleSrc.indexOf("[\"systemctl\", \"suspend\"]") < 0,
               "IdleService must not invoke systemctl suspend directly");
        verify(idleSrc.indexOf("property bool notificationPeekActive: false") >= 0,
               "IdleService must expose notificationPeekActive");
        verify(idleSrc.indexOf("signal darkResumed(string reason)") >= 0, "IdleService must emit darkResumed");
        verify(idleSrc.indexOf("onResumeDarkProc") >= 0, "IdleService must define onResumeDarkProc");
        verify(idleSrc.indexOf("userWakeProc") >= 0, "IdleService must define userWakeProc");
        verify(idleSrc.indexOf("notifyPeekTimer") >= 0, "IdleService must define notifyPeekTimer");
        verify(idleSrc.indexOf("function startNotificationPeek(") >= 0,
               "IdleService must define startNotificationPeek");
        verify(idleSrc.indexOf("function cancelNotificationPeek(") >= 0,
               "IdleService must define cancelNotificationPeek");

        const lockSrc = _readRelativeFile("../../shell/surfaces/LockScreen.qml");
        verify(lockSrc.indexOf("signal userInteracted()") >= 0, "LockScreen must declare userInteracted");
        verify(lockSrc.indexOf("function prepareForNotificationPeek()") >= 0,
               "LockScreen must define prepareForNotificationPeek");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("NotificationWakeModel.js") >= 0, "shell.qml must import NotificationWakeModel.js");
        verify(shellSrc.indexOf("acOnline: powerSvc.acOnline") >= 0,
               "shell.qml must bind acOnline on IdleService");
        verify(shellSrc.indexOf("isCharging: powerSvc.isCharging || powerSvc.isFullyCharged") >= 0,
               "shell.qml must bind isCharging on IdleService");
        verify(shellSrc.indexOf("onNotificationArrived:") >= 0,
               "shell.qml must handle notificationSvc.onNotificationArrived");
        verify(shellSrc.indexOf("pale-flint-notify-chime") >= 0,
               "shell.qml must invoke pale-flint-notify-chime");
        verify(shellSrc.indexOf("onUserInteracted:") >= 0,
               "shell.qml must handle lockScreen.onUserInteracted");
        verify(shellSrc.indexOf("onLockPeekRequested:") >= 0,
               "shell.qml must wire IpcRouter lockPeekRequested");
        verify(shellSrc.indexOf("onUserWakeRequested:") >= 0,
               "shell.qml must wire IpcRouter userWakeRequested");

        const audioJs = _readRelativeFile("../../shell/core/BackgroundAudioModel.js");
        verify(audioJs.indexOf("\"pale-flint-notify\"") >= 0,
               "BackgroundAudioModel must exempt pale-flint-notify");
        verify(audioJs.indexOf("\"pw-play\"") >= 0,
               "BackgroundAudioModel must exempt pw-play");
        verify(audioJs.indexOf("media.role") >= 0,
               "BackgroundAudioModel must check media.role");

        const cfgSrc = _readRelativeFile("../../shell/core/Config.qml");
        verify(cfgSrc.indexOf("readonly property var notifications:") >= 0,
               "Config.qml must expose notifications");
        verify(cfgSrc.indexOf("wakeScreenOnLock:") >= 0, "Config.qml must define wakeScreenOnLock");
        verify(cfgSrc.indexOf("peekDurationSec:") >= 0, "Config.qml must define peekDurationSec");
        verify(cfgSrc.indexOf("chimeEnabled:") >= 0, "Config.qml must define chimeEnabled");
        verify(cfgSrc.indexOf("chimeSoundPath:") >= 0, "Config.qml must define chimeSoundPath");
        verify(cfgSrc.indexOf("suspendOnAc:") >= 0, "Config.qml must define idle.suspendOnAc");
        verify(cfgSrc.indexOf("lidStatePath:") >= 0, "Config.qml must define idle.lidStatePath");
    }

    function test_waveP2GreeterSuspendOnAcAndDarkResumeWiring() {
        const greeterSrc = _readRelativeFile("../../shell/greeter.qml");
        verify(greeterSrc.length > 0, "Failed to read shell/greeter.qml");
        verify(greeterSrc.indexOf("NotificationWakeModel.js") >= 0,
               "greeter.qml must import NotificationWakeModel.js");
        verify(greeterSrc.indexOf("readonly property bool suspendOnAc:") >= 0,
               "greeter.qml must define readonly property bool suspendOnAc");
        verify(greeterSrc.indexOf("\"--idle-suspend\"") >= 0,
               "greeter.qml suspendProc must invoke --idle-suspend");
        verify(greeterSrc.indexOf("\"--no-suspend-on-ac\"") >= 0,
               "greeter.qml suspendProc must pass --no-suspend-on-ac when suspendOnAc is false");
        verify(greeterSrc.indexOf("onResumeDarkProc") >= 0,
               "greeter.qml must define onResumeDarkProc");
        verify(greeterSrc.indexOf("\"--on-resume\", \"--dark\"") >= 0,
               "greeter.qml onResumeDarkProc must invoke --on-resume --dark");
        verify(greeterSrc.indexOf("NotificationWakeModel.parseSleepWatchEvent") >= 0,
               "greeter.qml must parse sleep-watch events with NotificationWakeModel");

        const darkMatch = greeterSrc.match(/else if \(ev\.dark\)\s*\{([^}]*)\}/);
        verify(darkMatch !== null, "greeter.qml must handle ev.dark branch");
        verify(darkMatch[1].indexOf("onResumeDarkProc.running = true") >= 0,
               "greeter.qml ev.dark branch must run onResumeDarkProc");
        verify(darkMatch[1].indexOf("_rearmMonitors") < 0,
               "greeter.qml ev.dark branch must not call _rearmMonitors()");

        const cfgSrc = _readRelativeFile("../../shell/core/Config.qml");
        verify(cfgSrc.indexOf("suspendAfterSec: null,\n                suspendOnAc: true") >= 0,
               "Config.qml greeter defaults must define suspendOnAc: true");
    }

    function test_waveW4CanonicalGuardsGesturesKbdAndSnapInsets() {
        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.indexOf("\"nav-recents\"") < 0, "NavBar must not use legacy nav-recents guard key");
        verify(navSrc.indexOf("\"nav-dock\"") < 0, "NavBar must not use legacy nav-dock guard key");
        verify(navSrc.indexOf("\"nav-home\"") < 0, "NavBar must not use legacy nav-home guard key");
        verify(navSrc.indexOf("\"nav-\" + action") < 0, "NavBar must not build legacy nav-* guard keys");
        verify(navSrc.indexOf("checkEdgeGesture(\"recents:toggle\")") >= 0);
        verify(navSrc.indexOf("checkEdgeGesture(\"home:show\")") >= 0);
        verify(navSrc.indexOf("checkEdgeGesture(\"dock:peek\")") >= 0);
        verify(navSrc.indexOf("\"mru:switch\"") >= 0);

        const slideSrc = _readRelativeFile("../../shell/surfaces/SlideOverBar.qml");
        verify(slideSrc.indexOf("\"slideover-\" + root.edge") < 0, "SlideOverBar must not use slideover-<edge> guard key");
        verify(slideSrc.indexOf("\"slideover-right\"") < 0 && slideSrc.indexOf("\"slideover-left\"") < 0);
        verify(slideSrc.indexOf("checkEdgeGesture(\"slideover:show\")") >= 0);

        const statusSrc = _readRelativeFile("../../shell/surfaces/StatusBar.qml");
        verify(statusSrc.indexOf("property var gameModeService: null") >= 0);
        verify(statusSrc.indexOf("root.gameModeService.checkEdgeGesture(\"panel:\" + action)") >= 0);

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("if (!ws || ws.id !== homeWs) return false;") >= 0,
               "shell.qml isHomeVisible must restrict HomeScreen to homeWorkspaceId");
        verify(shellSrc.indexOf("onGestureActionRequested:") >= 0);
        verify(shellSrc.indexOf("gameModeSvc.checkFullscreenGesture(\"gesture:swipe-h\")") >= 0);
        verify(shellSrc.indexOf("gameModeSvc.checkFullscreenGesture(\"gesture:home-3f\")") >= 0);
        verify(shellSrc.indexOf("gameModeService: gameModeSvc") >= 0);
        verify(shellSrc.indexOf("oskAutoService: oskAutoSvc") >= 0);
        verify(shellSrc.indexOf("topBarInset: root.effectiveTopBarInset") >= 0);
        verify(shellSrc.indexOf("navBarInset: Profile.navBarHeight") >= 0);

        const blocks = _extractVariantsBlocks(shellSrc);
        let statusBarBlock = "";
        let snapBlock = "";
        for (let i = 0; i < blocks.length; i++) {
            if (blocks[i].indexOf("id: statusBarVariants") >= 0) statusBarBlock = blocks[i];
            if (blocks[i].indexOf("id: snapPreviewVariants") >= 0) snapBlock = blocks[i];
        }
        verify(statusBarBlock.indexOf("gameModeService: gameModeSvc") >= 0);
        verify(snapBlock.indexOf("topBarInset: root.effectiveTopBarInset") >= 0);
        verify(snapBlock.indexOf("navBarInset: Profile.navBarHeight") >= 0);

        const swStart = shellSrc.indexOf("onSwitcherActionRequested:");
        const swEnd = shellSrc.indexOf("onOskActionRequested:", swStart);
        verify(swStart >= 0 && swEnd > swStart);
        const swBlock = shellSrc.slice(swStart, swEnd);
        verify(swBlock.indexOf("recentsOverview") < 0, "SUPER+TAB switcher must not toggle recentsOverview on tablet");
        verify(swBlock.indexOf("windowSwitcher.handleAction(action)") >= 0);

        const hyprAdapterSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprAdapterSrc.indexOf("evName === \"configreloaded\"") >= 0);
        verify(hyprAdapterSrc.indexOf("root.configReloaded()") >= 0);

        const snapSrc = _readRelativeFile("../../shell/surfaces/SnapPreviewOverlay.qml");
        verify(snapSrc.indexOf("root.topBarInset,") >= 0);
        verify(snapSrc.indexOf("root.navBarInset,") >= 0);

        const hyprNixSrc = _readRelativeFile("../../nix/hm/hyprland.nix");
        verify(hyprNixSrc.indexOf("chord = \"SUPER + F\";") >= 0);
        verify(hyprNixSrc.indexOf("args = \"window maximize\";") >= 0);
        verify(hyprNixSrc.indexOf("chord = \"SUPER + R\";") >= 0);
        verify(hyprNixSrc.indexOf("args = \"window float\";") >= 0);
        verify(hyprNixSrc.indexOf("chord = \"SUPER + S\";") >= 0);
        verify(hyprNixSrc.indexOf("args = \"window split\";") >= 0);
        verify(hyprNixSrc.indexOf("chord = \"SUPER + Backslash\";") >= 0);
        verify(hyprNixSrc.indexOf("args = \"slideover toggle\";") >= 0);
        verify(hyprNixSrc.indexOf("chord = \"SUPER + ALT + R\";") >= 0);
        verify(hyprNixSrc.indexOf("args = \"recorder toggle\";") >= 0);
        verify(hyprNixSrc.indexOf("\"SUPER + SHIFT + R\"") < 0);
        verify(hyprNixSrc.indexOf("lua = luaText;") >= 0);
        verify(hyprNixSrc.indexOf("conf = confText;") >= 0);
    }

    function _extractNamedBlocks(src, typeName) {
        const blocks = [];
        const re = new RegExp("\\b" + typeName + "\\s*\\{", "g");
        let m;
        while ((m = re.exec(src)) !== null) {
            const start = m.index;
            const openIdx = src.indexOf("{", start);
            if (openIdx < 0) continue;
            let depth = 0;
            let endIdx = -1;
            for (let i = openIdx; i < src.length; i++) {
                const ch = src.charAt(i);
                if (ch === "{") depth++;
                else if (ch === "}") {
                    depth--;
                    if (depth === 0) {
                        endIdx = i + 1;
                        break;
                    }
                }
            }
            if (endIdx > openIdx) {
                blocks.push(src.slice(start, endIdx));
            }
        }
        return blocks;
    }

    function test_screencopyViewsAreSnapshotOnlyAndGuarded() {
        const files = [
            "../../shell/surfaces/RecentsOverviewContent.qml",
            "../../shell/surfaces/WindowSwitcher.qml"
        ];
        for (let f = 0; f < files.length; f++) {
            const src = _readRelativeFile(files[f]);
            verify(src.length > 0, "Failed to read " + files[f]);
            const blocks = _extractNamedBlocks(src, "ScreencopyView");
            verify(blocks.length > 0, "Expected ScreencopyView block in " + files[f]);
            for (let b = 0; b < blocks.length; b++) {
                const lines = blocks[b].split(/\r?\n/);
                const cleanLines = [];
                for (let l = 0; l < lines.length; l++) {
                    if (lines[l].trim().indexOf("//") !== 0) {
                        cleanLines.push(lines[l]);
                    }
                }
                const cleanBlock = cleanLines.join("\n");
                const liveMatches = cleanBlock.match(/\blive\s*:[^;\n}]+/g) || [];
                compare(liveMatches.length, 1, files[f] + " ScreencopyView must explicitly set live: false");
                compare(liveMatches[0].trim(), "live: false", files[f] + " ScreencopyView must keep live: false");
            }
        }

        const recentsContentSrc = _readRelativeFile("../../shell/surfaces/RecentsOverviewContent.qml");
        verify(recentsContentSrc.indexOf("objectName: \"recentsScreencopy_\" + cardWrap.index") >= 0);
        verify(recentsContentSrc.indexOf("captureSource: (root.keepVisible && !cardWrap.isClosing) ? cardWrap.waylandSource : null") >= 0);
        verify(recentsContentSrc.indexOf("visible: hasContent && !cardWrap.isClosing") >= 0);
        verify(recentsContentSrc.indexOf("closeDispatchDelayMs") >= 0);
        verify(recentsContentSrc.indexOf("_flushQueuedCloseDispatches(true)") >= 0);

        const recentsSrc = _readRelativeFile("../../shell/surfaces/RecentsOverview.qml");
        const switcherSrc = _readRelativeFile("../../shell/surfaces/WindowSwitcher.qml");
        verify(recentsSrc.indexOf("if (src && src.wayland !== undefined) return src.wayland || null;") >= 0);
        verify(switcherSrc.indexOf("if (src && src.wayland !== undefined) return src.wayland || null;") >= 0);
    }

    function test_waveS2QuickSettingsUxInvariants() {
        const qsModelSrc = _readRelativeFile("../../shell/core/QuickSettingsLayoutModel.js");
        verify(qsModelSrc.indexOf("themeMode") < 0, "QuickSettingsLayoutModel.js must remove themeMode");
        verify(qsModelSrc.indexOf("\"dnd\"") >= 0);
        verify(qsModelSrc.indexOf("\"caffeine\"") >= 0);
        verify(qsModelSrc.indexOf("\"powerProfile\"") >= 0);

        const ipadosSrc = _readRelativeFile("../../shell/components/IpadosControlCenterGrid.qml");
        verify(ipadosSrc.indexOf("ipadosThemeModeTile") < 0, "Static ipadosThemeModeTile must be removed");
        verify(ipadosSrc.indexOf("DARK") < 0 && ipadosSrc.indexOf("MINERAL") < 0, "Static DARK // MINERAL banner must be removed");
        verify(ipadosSrc.indexOf("QuickSettingsLayoutModel") >= 0);
        verify(ipadosSrc.indexOf("customTileService") >= 0);
        verify(ipadosSrc.indexOf("Flickable.HorizontalFlick") >= 0);
        verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(ipadosSrc));

        const ccSrc = _readRelativeFile("../../shell/surfaces/ControlCenter.qml");
        verify(ccSrc.indexOf("ConnectivitySubView {") >= 0);
        verify(ccSrc.indexOf("ConnectivityDrawers {") < 0);
        verify(ccSrc.indexOf("property var sysmonService: null") >= 0);
        verify(ccSrc.indexOf("property var attosJobsService: null") >= 0);
        verify(ccSrc.indexOf("property var idleService: null") >= 0);
        verify(ccSrc.indexOf("property var mprisService: null") >= 0);
        verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(ccSrc));

        const qsSrc = _readRelativeFile("../../shell/surfaces/QuickSettingsShade.qml");
        verify(qsSrc.indexOf("ConnectivitySubView {") >= 0);
        verify(qsSrc.indexOf("ConnectivityDrawers {") < 0);
        verify(qsSrc.indexOf("z: -1") < 0, "QuickSettingsShade must replace z: -1 MouseArea swipe hack");
        verify(qsSrc.indexOf("DragHandler {") >= 0 && qsSrc.indexOf("yAxis.enabled: false") >= 0 && qsSrc.indexOf("dragThreshold: 28") >= 0);
        verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(qsSrc));

        const nsSrc = _readRelativeFile("../../shell/surfaces/NotificationShade.qml");
        verify(nsSrc.indexOf("z: -1") < 0, "NotificationShade must replace z: -1 MouseArea swipe hack");
        verify(nsSrc.indexOf("DragHandler {") >= 0 && nsSrc.indexOf("yAxis.enabled: false") >= 0 && nsSrc.indexOf("dragThreshold: 28") >= 0);
        verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(nsSrc));

        const tileSrc = _readRelativeFile("../../shell/components/ToggleTile.qml");
        verify(tileSrc.indexOf("signal longPressed()") >= 0);

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("sysmonService: sysmonSvc") >= 0);
        verify(shellSrc.indexOf("attosJobsService: attosJobsSvc") >= 0);
        verify(shellSrc.indexOf("controlCenter.active && controlCenter.activeTab === \"system\"") >= 0);
        verify(shellSrc.indexOf("onOpenSettingsPageRequested:") >= 0);
    }

    function test_waveS3SettingsAppHostAndPagesInvariants() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0);
        const firstLine = shellSrc.split(/\r?\n/)[0].trim();
        compare(firstLine, "//@ pragma AppId cc.attodao.PaleFlint.Shell",
                "shell.qml line 1 must declare cc.attodao.PaleFlint.Shell AppId pragma");
        const appsMainSrc = _readRelativeFile("../../apps/src/main.cpp");
        verify(appsMainSrc.indexOf("cc.attodao.PaleFlint.Settings") >= 0,
               "apps/src/main.cpp must declare cc.attodao.PaleFlint.Settings desktop id");
        verify(appsMainSrc.indexOf("cc.attodao.PaleFlint.Files") >= 0,
               "apps/src/main.cpp must declare cc.attodao.PaleFlint.Files desktop id");
        verify(appsMainSrc.indexOf("cc.attodao.PaleFlint.SystemMonitor") >= 0,
               "apps/src/main.cpp must declare cc.attodao.PaleFlint.SystemMonitor desktop id");
        verify(shellSrc.indexOf("SettingsWindow {") >= 0, "shell.qml must instantiate SettingsWindow");
        verify(shellSrc.indexOf("SettingsPanel {") < 0, "shell.qml must replace SettingsPanel with SettingsWindow");
        verify(shellSrc.indexOf("settingsPanel.active") < 0, "shell.qml must not reference settingsPanel.active");
        verify(shellSrc.indexOf("onSettingsActionRequested:") >= 0, "shell.qml must wire onSettingsActionRequested");
        verify(shellSrc.indexOf("onSettingsLaunchRequested") >= 0, "shell.qml must wire onSettingsLaunchRequested");
        verify(shellSrc.indexOf("root._dispatchSettingsAction(\"open\", pageId || \"\")") >= 0, "shell.qml must forward pageId through _dispatchSettingsAction");
        verify(shellSrc.indexOf("settingsWindow.open(pageId || \"\")") < 0, "ControlCenter and QuickSettingsShade must not bypass _dispatchSettingsAction with settingsWindow.open");

        const regMatch = shellSrc.match(/readonly property var _overlayRegistry:\s*\(\{([\s\S]*?)\n    \}\)/);
        verify(regMatch !== null, "Expected _overlayRegistry in shell.qml");
        verify(regMatch[1].indexOf("\"settings\":") < 0, "Settings must be decoupled from _overlayRegistry / closeAllOverlays");

        const winSrc = _readRelativeFile("../../shell/surfaces/SettingsWindow.qml");
        verify(winSrc.indexOf("LazyLoader {") >= 0, "SettingsWindow must use LazyLoader");
        verify(winSrc.indexOf("FloatingWindow {") >= 0, "SettingsWindow must use FloatingWindow");
        verify(winSrc.indexOf("implicitWidth: 860") >= 0);
        verify(winSrc.indexOf("implicitHeight: 600") >= 0);
        verify(winSrc.indexOf("minimumSize: Qt.size(340, 460)") >= 0);
        verify(winSrc.indexOf("onClosed:") >= 0);
        verify(winSrc.indexOf("onVisibleChanged:") >= 0);
        verify(winSrc.indexOf("AppLaunchModel.findMatchingToplevel") >= 0);

        const appRegSrc = _readRelativeFile("../../shell/services/AppRegistry.qml");
        verify(appRegSrc.indexOf("signal settingsLaunchRequested(") >= 0);
        verify(appRegSrc.indexOf("cc.attodao.paleflint.settings") >= 0);

        const pkgSrc = _readRelativeFile("../../nix/package.nix");
        verify(pkgSrc.indexOf("cc.attodao.PaleFlint.Settings.desktop") >= 0);
        verify(pkgSrc.indexOf("StartupWMClass=cc.attodao.PaleFlint.Settings") >= 0);
        verify(pkgSrc.indexOf("Exec=pale-flint-ctl settings open") >= 0);

        const ctlSrc = _readRelativeFile("../../bin/pale-flint-ctl");
        verify(ctlSrc.indexOf("settings:open)") >= 0);
        verify(ctlSrc.indexOf("settings:toggle)") >= 0);

        const s3Files = [
            "../../shell/surfaces/SettingsWindow.qml",
            "../../shell/surfaces/settings/SettingSection.qml",
            "../../shell/surfaces/settings/SettingRow.qml",
            "../../shell/surfaces/settings/SettingToggle.qml",
            "../../shell/surfaces/settings/SettingsView.qml",
            "../../shell/surfaces/settings/DisplayPage.qml",
            "../../shell/surfaces/settings/AudioNotificationsPage.qml",
            "../../shell/surfaces/settings/NetworkPage.qml",
            "../../shell/surfaces/settings/AppearancePage.qml",
            "../../shell/surfaces/settings/CaptureSection.qml",
            "../../shell/surfaces/settings/ShellLayoutPage.qml",
            "../../shell/surfaces/settings/TabletWindowingPage.qml",
            "../../shell/surfaces/settings/SystemPowerPage.qml"
        ];
        const fracPixelRe = /font\.pixelSize:\s*[0-9]+\.[0-9]+/;
        const pillRadiusRe = /radius:\s*Math\.round\((height|width)\s*\/\s*2\)|Theme\.radiusPill/;
        const lightToggleRe = /Theme\.toggleMode\(|Theme\.setMode\(|Theme\.isLight/;
        for (let i = 0; i < s3Files.length; i++) {
            const path = s3Files[i];
            const src = _readRelativeFile(path);
            verify(src.length > 0, "Failed to read " + path);
            verify(src.indexOf("Array.isArray(") < 0, path + " must not use Array.isArray");
            verify(!fracPixelRe.test(src), path + " must not use fractional font.pixelSize");
            verify(!pillRadiusRe.test(src), path + " must not use pill radii");
            verify(!lightToggleRe.test(src), path + " must not expose Light/Dark theme toggles");
            verify(src.indexOf("MultiEffect") < 0, path + " must not apply blur effects");
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(src), path + " must not unconditionally use StopAtBounds");
            verify(src.indexOf("WAVE S4") < 0 && src.indexOf("Wave S4") < 0, path + " must not contain Wave S4 stub placeholders");
        }

        // Legacy SettingsPanel.qml must be cleanly removed with zero dangling references
        verify(_readRelativeFile("../../shell/surfaces/SettingsPanel.qml").length === 0,
               "Legacy shell/surfaces/SettingsPanel.qml must be deleted");
        const surfacesQmldir = _readRelativeFile("../../shell/surfaces/qmldir");
        verify(surfacesQmldir.indexOf("SettingsPanel") < 0,
               "shell/surfaces/qmldir must remove SettingsPanel entry");
        verify(surfacesQmldir.indexOf("SettingsWindow") >= 0,
               "shell/surfaces/qmldir must register SettingsWindow");

        const settingsQmldir = _readRelativeFile("../../shell/surfaces/settings/qmldir");
        verify(settingsQmldir.indexOf("CaptureSection") >= 0);
        verify(settingsQmldir.indexOf("ShellLayoutPage") >= 0);
        verify(settingsQmldir.indexOf("TabletWindowingPage") >= 0);
        verify(settingsQmldir.indexOf("SystemPowerPage") >= 0);

        // Pages 5-7 & QS deep-link invariants
        const shellPageSrc = _readRelativeFile("../../shell/surfaces/settings/ShellLayoutPage.qml");
        verify(shellPageSrc.indexOf("bar.position") >= 0);
        verify(shellPageSrc.indexOf("bar.tabletAlwaysVisible") >= 0);
        verify(shellPageSrc.indexOf("bar.clockFormat") >= 0);
        verify(shellPageSrc.indexOf("bar.privacyIndicator") >= 0);
        verify(shellPageSrc.indexOf("bar.sysmon.showCpu") >= 0);
        verify(shellPageSrc.indexOf("bar.sysmon.showMemory") >= 0);
        verify(shellPageSrc.indexOf("bar.sysmon.showTemp") >= 0);
        verify(shellPageSrc.indexOf("Config.clearStateValue(\"dock.pinned\")") >= 0);
        verify(shellPageSrc.indexOf("QuickSettingsLayoutModel.moveTile(") >= 0);
        verify(shellPageSrc.indexOf("QuickSettingsLayoutModel.toggleTileVisibility(") >= 0);
        verify(shellPageSrc.indexOf("themeMode") < 0, "ShellLayoutPage must not reference dead themeMode");

        const tabletPageSrc = _readRelativeFile("../../shell/surfaces/settings/TabletWindowingPage.qml");
        verify(tabletPageSrc.indexOf("tablet.muteHiddenApps") >= 0);
        verify(tabletPageSrc.indexOf("tablet.defaultWindowMode") >= 0);
        verify(tabletPageSrc.indexOf("tablet.slideOver.edge") >= 0);
        verify(tabletPageSrc.indexOf("tablet.freeform.stashEdge") >= 0);
        verify(tabletPageSrc.indexOf("convergence.autoSwitch") >= 0);
        verify(tabletPageSrc.indexOf("convergence.tabletTargetMode") >= 0);
        verify(tabletPageSrc.indexOf("convergence.keepTabletGestures") >= 0);
        verify(tabletPageSrc.indexOf("tablet.osk.autoShow") >= 0);
        verify(tabletPageSrc.indexOf("tablet.osk.hideOnPhysicalKeyboard") >= 0);
        verify(tabletPageSrc.indexOf("tablet.gameMode.requireDoubleSwipe") >= 0);
        verify(tabletPageSrc.indexOf("tablet.gameMode.blockFullscreenGestures") >= 0);
        verify(tabletPageSrc.indexOf("tablet.gameMode.suppressToasts") >= 0);
        verify(tabletPageSrc.indexOf("tablet.gameMode.autoOnFullscreen") >= 0);
        verify(tabletPageSrc.indexOf("CaptureSection {") >= 0);

        const sysPageSrc = _readRelativeFile("../../shell/surfaces/settings/SystemPowerPage.qml");
        verify(sysPageSrc.indexOf("Config.listSettingOverrides()") >= 0);
        verify(sysPageSrc.indexOf("Config.clearAllSettingOverrides()") >= 0);
        verify(sysPageSrc.indexOf("idle.lockAfterSec") >= 0);
        verify(sysPageSrc.indexOf("idle.screenOffAfterSec") >= 0);
        verify(sysPageSrc.indexOf("idle.suspendAfterSec") >= 0);
        verify(sysPageSrc.indexOf("idle.suspendOnAc") >= 0);
        verify(sysPageSrc.indexOf("CaptureSection {") >= 0);
        verify(sysPageSrc.indexOf("MANAGED BY NIX") >= 0);

        const capSrc = _readRelativeFile("../../shell/surfaces/settings/CaptureSection.qml");
        verify(capSrc.indexOf("integrations.recorder.source") >= 0);
        verify(capSrc.indexOf("integrations.screenshot.previewToast") >= 0);

        const ipadosSrc = _readRelativeFile("../../shell/components/IpadosControlCenterGrid.qml");
        verify((ipadosSrc.match(/onLongPressed:\s*root\.openSettingsPageRequested\("network"\)/g) || []).length >= 3,
               "IpadosControlCenterGrid Wi-Fi, BT, and Tailscale cells must deep-link to network");

        const qsGridSrc = _readRelativeFile("../../shell/components/QuickSettingsTileGrid.qml");
        verify(qsGridSrc.indexOf("if (page) {") >= 0 && qsGridSrc.indexOf("grid.openSettingsPageRequested(page)") >= 0,
               "QuickSettingsTileGrid must guard empty settingsPageForTile on long-press");

        const dockCtrlSrc = _readRelativeFile("../../shell/services/DockController.qml");
        verify(dockCtrlSrc.indexOf("Config.dock.maxRecentApps >= 0") >= 0,
               "DockController must honor maxRecentApps === 0");

        const viewSrc = _readRelativeFile("../../shell/surfaces/settings/SettingsView.qml");
        verify(viewSrc.indexOf("Flickable.DragAndOvershootBounds") >= 0);
        verify(viewSrc.indexOf("Flickable.FollowBoundsBehavior") >= 0);
        verify(viewSrc.indexOf("Theme.flickDeceleration") >= 0);
        verify(viewSrc.indexOf("Theme.flickMaxVelocity") >= 0);
        verify(viewSrc.indexOf("Theme.elasticReboundMs") >= 0);
        verify((viewSrc.match(/highlightItemId:\s*root\.highlightItemId/g) || []).length === 7,
               "SettingsView must pass highlightItemId to all 7 category pages");

        const appPageSrc = _readRelativeFile("../../shell/surfaces/settings/AppearancePage.qml");
        verify(appPageSrc.indexOf("visible: !Theme.isMineral") >= 0,
               "AppearancePage must gate legacy Corner Style/Surface Opacity on !Theme.isMineral");
        verify(appPageSrc.indexOf("Corner Style") >= 0);
        verify(appPageSrc.indexOf("Surface Opacity") >= 0);
        verify(appPageSrc.indexOf("setDensity") < 0 && appPageSrc.indexOf("theme.density") < 0 && appPageSrc.indexOf("Density") < 0,
               "AppearancePage must remove unwired Density control completely");
        verify(appPageSrc.indexOf("ARCHITECTURAL MINERAL // DARK") >= 0);
        verify(appPageSrc.indexOf("label: \"Light\"") < 0);
    }

    function test_waveF2HomeReturnAndZombieToplevelInvariants() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        verify(shellSrc.indexOf("if (!ws || ws.id !== homeWs) return false;") >= 0,
               "shell.qml must preserve W4 home workspace guard verbatim");
        verify(shellSrc.indexOf("HomeWorkspaceModel.hasVisibleWindowOnWorkspace(wins, ws.id)") >= 0,
               "shell.qml isHomeVisible must use HomeWorkspaceModel.hasVisibleWindowOnWorkspace");
        verify(shellSrc.indexOf("HomeWorkspaceModel.shouldAutoReturnHome(") >= 0,
               "shell.qml must call HomeWorkspaceModel.shouldAutoReturnHome");
        verify(shellSrc.indexOf("on_NeedsEmptyWorkspaceHomeReturnChanged:") >= 0,
               "shell.qml must react to _needsEmptyWorkspaceHomeReturn changes");

        const timerBlocks = _extractNamedBlocks(shellSrc, "Timer");
        let emptyWsTimerBlock = "";
        for (let i = 0; i < timerBlocks.length; i++) {
            if (timerBlocks[i].indexOf("id: emptyWorkspaceHomeTimer") >= 0) {
                emptyWsTimerBlock = timerBlocks[i];
                break;
            }
        }
        verify(emptyWsTimerBlock.length > 0, "shell.qml must define emptyWorkspaceHomeTimer");
        verify(emptyWsTimerBlock.indexOf("interval: 60") >= 0);
        verify(emptyWsTimerBlock.indexOf("repeat: false") >= 0);
        verify(emptyWsTimerBlock.indexOf("root.performHomeShow()") >= 0,
               "emptyWorkspaceHomeTimer must invoke root.performHomeShow()");

        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.length > 0, "Failed to read shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.indexOf("property var _closedAddresses: ({})") >= 0,
               "HyprlandAdapter must maintain _closedAddresses tombstones");
        verify(hyprSrc.indexOf("function _pruneClosedAddresses(") >= 0,
               "HyprlandAdapter must define _pruneClosedAddresses");
        verify(hyprSrc.indexOf("id: _refreshRequestTimer") >= 0,
               "HyprlandAdapter must debounce refresh requests with _refreshRequestTimer");
        verify(hyprSrc.indexOf("evName === \"closewindow\"") >= 0,
               "HyprlandAdapter must handle closewindow events");
        verify(hyprSrc.indexOf("evName === \"openwindow\"") >= 0,
               "HyprlandAdapter must handle openwindow events");
        verify(hyprSrc.indexOf("ToplevelModel.filterLiveHyprlandToplevels(") >= 0,
               "HyprlandAdapter toplevels binding must filter live toplevels");
        verify(hyprSrc.indexOf("ToplevelModel.isLiveHyprlandToplevel(") >= 0,
               "HyprlandAdapter activeToplevel binding must filter live toplevels");
        verify(hyprSrc.indexOf("ToplevelModel.extractEventAddress(") >= 0,
               "HyprlandAdapter must parse socket2 event addresses via ToplevelModel.extractEventAddress");
    }

    function test_recentsHoldResetAndDockDragRevealMaskInvariants() {
        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.length > 0, "Failed to read shell/surfaces/NavBar.qml");
        verify(navSrc.indexOf("function _resetGestureState()") >= 0,
               "NavBar.qml gestureZone must define _resetGestureState()");
        verify(navSrc.indexOf("gestureZone._holdTriggered = false;") >= 0,
               "NavBar.qml _resetGestureState() must clear _holdTriggered");
        verify(navSrc.indexOf("gestureZone._dragActiveSincePress = false;") >= 0,
               "NavBar.qml _resetGestureState() must clear _dragActiveSincePress");
        verify(navSrc.indexOf("onIsGestureModeChanged: {\n        gestureZone._resetGestureState();") >= 0,
               "NavBar.qml must call gestureZone._resetGestureState() on isGestureModeChanged");
        verify(navSrc.indexOf("onGameModeSuppressTouchChanged: {\n        gestureZone._resetGestureState();") >= 0,
               "NavBar.qml must call gestureZone._resetGestureState() on gameModeSuppressTouchChanged");
        verify(navSrc.indexOf("id: gesturePillWindow") >= 0
               && navSrc.indexOf("onVisibleChanged: {\n            gestureZone._resetGestureState();") >= 0,
               "NavBar.qml must call gestureZone._resetGestureState() on gesturePillWindow.onVisibleChanged");
        verify(navSrc.indexOf("const wasActive = bottomDrag.active;\n                        gestureZone._resetGestureState();\n                        if (wasActive) {\n                            gestureZone._dragCanceled = true;\n                        }") >= 0,
               "NavBar.qml bottomDrag.onCanceled must reset gesture state and only flag _dragCanceled when active");

        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        verify(dockSrc.length > 0, "Failed to read shell/surfaces/Dock.qml");
        verify(dockSrc.indexOf("id: emptyDragRevealMask") >= 0,
               "Dock.qml must define emptyDragRevealMask Region");
        verify(dockSrc.indexOf("mask: dockWindow.dragRevealing ? emptyDragRevealMask : null") >= 0,
               "Dock.qml dockWindow must apply emptyDragRevealMask while dragRevealing");
    }

    function test_emptyWorkspaceActiveToplevelAndHomeGameModeInvariants() {
        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.length > 0, "Failed to read shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.indexOf("property bool _hasFocusedWindow: true") >= 0,
               "HyprlandAdapter.qml must define _hasFocusedWindow");
        verify(hyprSrc.indexOf("evName === \"activewindowv2\"") >= 0
               && hyprSrc.indexOf("root._hasFocusedWindow = String(event.data !== undefined && event.data !== null ? event.data : \"\").trim().length > 0;") >= 0,
               "HyprlandAdapter.qml must update _hasFocusedWindow on activewindowv2");
        verify(hyprSrc.indexOf("evName === \"activewindow\"") >= 0
               && hyprSrc.indexOf("root._hasFocusedWindow = (String(event.data || \"\").trim() !== \",\" && String(event.data || \"\").trim().length > 0);") >= 0,
               "HyprlandAdapter.qml must update _hasFocusedWindow on both empty and non-empty activewindow");
        verify(hyprSrc.indexOf("if (!root._hasFocusedWindow) return null;") >= 0,
               "HyprlandAdapter.qml activeToplevel must return null when !_hasFocusedWindow");
        verify(hyprSrc.indexOf("norm.workspaceId !== root.activeWorkspace.id") >= 0
               && hyprSrc.indexOf("!norm.pinned") >= 0,
               "HyprlandAdapter.qml activeToplevel must reject non-pinned off-workspace toplevels");

        const gameModeSrc = _readRelativeFile("../../shell/services/GameModeService.qml");
        verify(gameModeSrc.length > 0, "Failed to read shell/services/GameModeService.qml");
        verify(gameModeSrc.indexOf("property bool isHomeVisible: false") >= 0,
               "GameModeService.qml must define isHomeVisible property");
        verify(gameModeSrc.indexOf("enabled && autoEligible && !isHomeVisible && Policy.shouldAutoActivate(") >= 0,
               "GameModeService.qml must gate autoActive on !isHomeVisible");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");
        const gmBlocks = _extractNamedBlocks(shellSrc, "GameModeService");
        let gmBlock = "";
        for (let i = 0; i < gmBlocks.length; i++) {
            if (gmBlocks[i].indexOf("id: gameModeSvc") >= 0) {
                gmBlock = gmBlocks[i];
                break;
            }
        }
        verify(gmBlock.length > 0, "shell.qml must define GameModeService { id: gameModeSvc }");
        verify(gmBlock.indexOf("isHomeVisible: root.isHomeVisible") >= 0,
               "shell.qml must wire isHomeVisible: root.isHomeVisible onto gameModeSvc");
    }

    function test_hyprlandRevisionBindingsAndOverlayDragResets() {
        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.length > 0, "Failed to read shell/compositor/HyprlandAdapter.qml");

        const revisionProps = [
            { name: "monitors", rev: "_monitorRev" },
            { name: "focusedMonitor", rev: "_monitorRev" },
            { name: "workspaces", rev: "_workspaceRev" },
            { name: "activeWorkspace", rev: "_workspaceRev" },
            { name: "toplevels", rev: "_toplevelRev" },
            { name: "activeToplevel", rev: "_toplevelRev" }
        ];
        for (let i = 0; i < revisionProps.length; i++) {
            const propName = revisionProps[i].name;
            const revName = revisionProps[i].rev;
            const propIdx = hyprSrc.indexOf("readonly property var " + propName + ":");
            verify(propIdx >= 0, "HyprlandAdapter.qml must define " + propName);
            const propBlock = hyprSrc.slice(propIdx, propIdx + 160);
            verify(propBlock.indexOf("void root." + revName + ";") >= 0,
                   "HyprlandAdapter.qml " + propName + " binding must depend on void root." + revName + ";");
        }

        verify(hyprSrc.indexOf("root._hasFocusedWindow = (String(event.data || \"\").trim() !== \",\" && String(event.data || \"\").trim().length > 0);") >= 0,
               "HyprlandAdapter.qml activewindow must handle both empty and non-empty event data");
        const openWinIdx = hyprSrc.indexOf("evName === \"openwindow\"");
        const moveWinIdx = hyprSrc.indexOf("evName === \"movewindow\"", openWinIdx);
        verify(openWinIdx >= 0 && moveWinIdx > openWinIdx, "HyprlandAdapter.qml must handle openwindow");
        const openWinBlock = hyprSrc.slice(openWinIdx, moveWinIdx);
        verify(openWinBlock.indexOf("root._hasFocusedWindow = true;") >= 0,
               "HyprlandAdapter.qml openwindow must assert root._hasFocusedWindow = true");
        const wsEvIdx = hyprSrc.indexOf("if (evName === \"workspace\"");
        verify(wsEvIdx >= 0, "HyprlandAdapter.qml must immediately bump _workspaceRev on workspace/workspacev2");
        const wsEvBlock = hyprSrc.slice(wsEvIdx, wsEvIdx + 650);
        verify(wsEvBlock.indexOf("root._workspaceRev++;") >= 0,
               "HyprlandAdapter.qml workspace/workspacev2 branch must increment root._workspaceRev++");

        const triggerSrc = _readRelativeFile("../../shell/surfaces/StatusBarPeekTrigger.qml");
        verify(triggerSrc.length > 0, "Failed to read shell/surfaces/StatusBarPeekTrigger.qml");
        verify(triggerSrc.indexOf("onVisibleChanged: triggerArea._resetState()") >= 0,
               "StatusBarPeekTrigger.qml must reset triggerArea state on visible change");

        const statusBarSrc = _readRelativeFile("../../shell/surfaces/StatusBar.qml");
        verify(statusBarSrc.length > 0, "Failed to read shell/surfaces/StatusBar.qml");
        verify(statusBarSrc.indexOf("onVisibleChanged: pullDownZone._resetState()") >= 0,
               "StatusBar.qml must reset pullDownZone state on root visible change");
        const pullIdx = statusBarSrc.indexOf("id: pullDownZone");
        const hotCornersIdx = statusBarSrc.indexOf("BarHotCorners {", pullIdx);
        verify(pullIdx >= 0 && hotCornersIdx > pullIdx, "StatusBar.qml must define pullDownZone");
        const pullBlock = statusBarSrc.slice(pullIdx, hotCornersIdx);
        verify(pullBlock.indexOf("function _resetState()") >= 0
               && pullBlock.indexOf("onCanceled:") >= 0
               && pullBlock.indexOf("pullDownZone._resetState();") >= 0,
               "StatusBar.qml pullDownZone must reset state on canceled");

        const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
        verify(navSrc.length > 0, "Failed to read shell/surfaces/NavBar.qml");
        const resetIdx = navSrc.indexOf("function _resetGestureState()");
        const updateDragIdx = navSrc.indexOf("function _updateDrag(", resetIdx);
        verify(resetIdx >= 0 && updateDragIdx > resetIdx, "NavBar.qml must define _resetGestureState()");
        const resetBlock = navSrc.slice(resetIdx, updateDragIdx);
        verify(resetBlock.indexOf("bottomLeftCornerZone._triggered = false;") >= 0,
               "NavBar.qml _resetGestureState() must reset bottomLeftCornerZone._triggered");
        verify(resetBlock.indexOf("bottomRightCornerZone._triggered = false;") >= 0,
               "NavBar.qml _resetGestureState() must reset bottomRightCornerZone._triggered");

        const stashSrc = _readRelativeFile("../../shell/surfaces/FreeformStashTab.qml");
        verify(stashSrc.length > 0, "Failed to read shell/surfaces/FreeformStashTab.qml");
        verify(stashSrc.indexOf("onVisibleChanged: unstashSwipeDrag._triggered = false") >= 0,
               "FreeformStashTab.qml must reset unstashSwipeDrag._triggered on root visible change");
        const dragIdx = stashSrc.indexOf("id: unstashSwipeDrag");
        verify(dragIdx >= 0, "FreeformStashTab.qml must define unstashSwipeDrag");
        const dragBlock = stashSrc.slice(dragIdx);
        verify(dragBlock.indexOf("onCanceled:") >= 0
               && dragBlock.indexOf("_triggered = false;") >= 0,
               "FreeformStashTab.qml unstashSwipeDrag must reset _triggered on canceled");
    }

    function test_waveM2SysmonStandaloneAndPackagingInvariants() {
        const sysmonEntry = _readRelativeFile("../../shell/sysmon.qml");
        verify(sysmonEntry.length > 0, "Failed to read shell/sysmon.qml");
        const firstLine = sysmonEntry.split(/\r?\n/)[0].trim();
        compare(firstLine, "//@ pragma AppId cc.attodao.PaleFlint.SystemMonitor",
                "shell/sysmon.qml line 1 must declare standalone AppId");
        verify(sysmonEntry.indexOf("FloatingWindow") >= 0, "shell/sysmon.qml must host FloatingWindow");
        verify(sysmonEntry.indexOf("Qt.quit()") >= 0, "shell/sysmon.qml must call Qt.quit() on close");
        verify(sysmonEntry.indexOf("target: \"sysmon\"") >= 0, "shell/sysmon.qml must expose IpcHandler target \"sysmon\"");
        verify(sysmonEntry.indexOf("Config.homeDir") >= 0, "shell/sysmon.qml must initialize Config.homeDir");
        verify(sysmonEntry.indexOf("Config.systemLocale") >= 0, "shell/sysmon.qml must initialize Config.systemLocale");
        verify(sysmonEntry.indexOf("Config.configurePaths(") >= 0, "shell/sysmon.qml must call Config.configurePaths(...)");
        verify(sysmonEntry.indexOf("FileView") >= 0 && sysmonEntry.indexOf("Config.reload()") >= 0,
               "shell/sysmon.qml must watch config/state files with FileView and call Config.reload()");

        const sysmonSurfaceFiles = [
            "../../shell/surfaces/sysmon/SysmonChart.qml",
            "../../shell/surfaces/sysmon/SysmonAppView.qml",
            "../../shell/surfaces/sysmon/OverviewPage.qml",
            "../../shell/surfaces/sysmon/ResourcesPage.qml",
            "../../shell/surfaces/sysmon/ProcessesPage.qml",
            "../../shell/surfaces/sysmon/StoragePage.qml",
            "../../shell/surfaces/sysmon/CleanupPage.qml"
        ];
        for (let si = 0; si < sysmonSurfaceFiles.length; si++) {
            const sPath = sysmonSurfaceFiles[si];
            const sSrc = _readRelativeFile(sPath);
            verify(sSrc.indexOf("SysmonAppModel.uiMetrics(") >= 0,
                   sPath + " must wire SysmonAppModel.uiMetrics(...) for tablet/desktop scaling");
        }

        const sysmonFiles = [
            "../../shell/sysmon.qml",
            "../../shell/services/SysmonAppService.qml",
            "../../shell/surfaces/sysmon/SysmonChart.qml",
            "../../shell/surfaces/sysmon/SysmonAppView.qml",
            "../../shell/surfaces/sysmon/OverviewPage.qml",
            "../../shell/surfaces/sysmon/ResourcesPage.qml",
            "../../shell/surfaces/sysmon/ProcessesPage.qml",
            "../../shell/surfaces/sysmon/StoragePage.qml",
            "../../shell/surfaces/sysmon/CleanupPage.qml"
        ];
        for (let i = 0; i < sysmonFiles.length; i++) {
            const path = sysmonFiles[i];
            const src = _readRelativeFile(path);
            verify(src.length > 0, "Failed to read " + path);
            verify(src.indexOf("Array.isArray(") < 0, path + " must not use Array.isArray (use ListUtil)");
            verify(!/font\.pixelSize:\s*[0-9]+\.[0-9]+/.test(src), path + " must use integer font.pixelSize only");
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds/.test(src),
                   path + " must not use unconditional Flickable.StopAtBounds");
        }

        const viewSrc = _readRelativeFile("../../shell/surfaces/sysmon/SysmonAppView.qml");
        const procSrc = _readRelativeFile("../../shell/surfaces/sysmon/ProcessesPage.qml");
        verify(viewSrc.indexOf("sysmonProcessSearchInput") < 0 && viewSrc.indexOf("TextInput") < 0,
               "SysmonAppView.qml must NEVER contain a global search input");
        verify(procSrc.indexOf("objectName: \"sysmonProcessSearchInput\"") >= 0,
               "ProcessesPage.qml must host sysmonProcessSearchInput");

        const regSrc = _readRelativeFile("../../shell/services/AppRegistry.qml");
        verify(regSrc.indexOf("cc.attodao.PaleFlint.SystemMonitor.svg") >= 0,
               "AppRegistry.qml must include SystemMonitor SVG icon fallback");
        verify(regSrc.indexOf("cc.attodao.paleflint.systemmonitor") >= 0,
               "AppRegistry.qml must include single-instance focus check for SystemMonitor");

        const ccSrc = _readRelativeFile("../../shell/surfaces/ControlCenter.qml");
        verify(ccSrc.indexOf("objectName: \"ccOpenSysmonBtn\"") >= 0 && ccSrc.indexOf("signal sysmonRequested()") >= 0,
               "ControlCenter.qml must expose System Monitor launch button in system tab");
    }

    function test_hyprlandStartupJStatusRaceAndUnlockRefresh() {
        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.length > 0, "Failed to read shell/compositor/HyprlandAdapter.qml");

        const onCompMatch = hyprSrc.match(/Component\.onCompleted:\s*\{([^}]*)\}/);
        verify(onCompMatch !== null, "HyprlandAdapter.qml must define Component.onCompleted");
        verify(onCompMatch[1].indexOf("_refreshToplevels") < 0,
               "HyprlandAdapter.qml must NOT call _refreshToplevels() synchronously in Component.onCompleted (races Quickshell 0.3.2 j/status)");
        verify(onCompMatch[1].indexOf("_probeCompositorCapabilities()") >= 0,
               "HyprlandAdapter.qml Component.onCompleted must preserve _probeCompositorCapabilities()");
        verify(onCompMatch[1].indexOf("_diffToplevels()") >= 0,
               "HyprlandAdapter.qml Component.onCompleted must preserve _diffToplevels()");

        verify(hyprSrc.indexOf("property bool _hyprlandReady: false") >= 0,
               "HyprlandAdapter.qml must track _hyprlandReady");
        verify(hyprSrc.indexOf("property bool _pendingRefresh: false") >= 0,
               "HyprlandAdapter.qml must track _pendingRefresh");
        verify(hyprSrc.indexOf("id: _startupReadyTimer") >= 0,
               "HyprlandAdapter.qml must define _startupReadyTimer fallback");
        verify(hyprSrc.indexOf("function _markHyprlandReady()") >= 0,
               "HyprlandAdapter.qml must define _markHyprlandReady()");
        verify(hyprSrc.indexOf("function onFocusedWorkspaceChanged()") >= 0,
               "HyprlandAdapter.qml must react to onFocusedWorkspaceChanged");
        verify(hyprSrc.indexOf("function onFocusedMonitorChanged()") >= 0,
               "HyprlandAdapter.qml must react to onFocusedMonitorChanged");
        verify(hyprSrc.indexOf("function refreshState()") >= 0,
               "HyprlandAdapter.qml must expose public refreshState()");

        const refStart = hyprSrc.indexOf("function _refreshToplevels()");
        const refEnd = hyprSrc.indexOf("function refreshState()", refStart);
        verify(refStart >= 0 && refEnd > refStart, "HyprlandAdapter.qml must define _refreshToplevels()");
        const refBlock = hyprSrc.slice(refStart, refEnd);
        verify(refBlock.indexOf("if (!root._hyprlandReady)") >= 0
               && refBlock.indexOf("root._pendingRefresh = true;") >= 0,
               "HyprlandAdapter.qml _refreshToplevels() must defer refresh when !_hyprlandReady");
        verify(refBlock.indexOf("if (!root._hyprlandReady)") < refBlock.indexOf("Hyprland.refreshToplevels()"),
               "HyprlandAdapter.qml must guard Hyprland.refresh*() with _hyprlandReady");

        const compSrc = _readRelativeFile("../../shell/compositor/CompositorAdapter.qml");
        verify(compSrc.indexOf("function refreshState()") >= 0 && compSrc.indexOf("impl.refreshState()") >= 0,
               "CompositorAdapter.qml must forward refreshState()");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        const lockRelMatch = shellSrc.match(/onLockReleased:\s*\{([^}]*)\}/);
        verify(lockRelMatch !== null, "shell.qml must define LockScreen.onLockReleased");
        verify(lockRelMatch[1].indexOf("CompositorAdapter.refreshState()") >= 0,
               "shell.qml LockScreen.onLockReleased must call CompositorAdapter.refreshState()");
    }

    function test_sessionMenuLogoutAndIpcWiring() {
        const sessionSrc = _readRelativeFile("../../shell/surfaces/SessionMenu.qml");
        verify(sessionSrc.length > 0, "Failed to read shell/surfaces/SessionMenu.qml");
        verify(sessionSrc.indexOf("signal sessionLogoutRequested()") >= 0,
               "SessionMenu.qml must declare sessionLogoutRequested()");
        verify(sessionSrc.indexOf("objectName: \"sessionLogoutBtn\"") >= 0,
               "SessionMenu.qml must define sessionLogoutBtn");
        verify(sessionSrc.indexOf("confirmAction === \"logout\" ? \"dangerConfirm\" : \"danger\"") >= 0,
               "SessionMenu.qml logoutBtn must use 2-step dangerConfirm variant");
        verify(sessionSrc.indexOf("function _requestConfirmedLogout()") >= 0
               && sessionSrc.indexOf("root.sessionLogoutRequested()") >= 0,
               "SessionMenu.qml must confirm logout before emitting sessionLogoutRequested()");
        verify(sessionSrc.indexOf("KeyNavigation.right: logoutBtn") >= 0
               && sessionSrc.indexOf("KeyNavigation.left: suspendBtn") >= 0
               && sessionSrc.indexOf("KeyNavigation.right: rebootBtn") >= 0
               && sessionSrc.indexOf("KeyNavigation.left: logoutBtn") >= 0,
               "SessionMenu.qml must wire circular KeyNavigation across all 5 buttons");

        const ipcSrc = _readRelativeFile("../../shell/core/IpcRouter.qml");
        verify(ipcSrc.indexOf("act === \"logout\"") >= 0
               && ipcSrc.indexOf("root.sessionActionRequested(\"logout\")") >= 0,
               "IpcRouter.qml must dispatch session logout");
        verify(ipcSrc.indexOf("function sessionLogout()") >= 0,
               "IpcRouter.qml must expose sessionLogout()");
        verify(ipcSrc.indexOf("function logout(): void") >= 0,
               "IpcRouter.qml session IpcHandler must expose logout()");

        const ctlSrc = _readRelativeFile("../../bin/pale-flint-ctl");
        verify(ctlSrc.indexOf("pale-flint-ctl session <lock|logout|menu>") >= 0,
               "bin/pale-flint-ctl usage must document session logout");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.indexOf("id: sessionLogoutProc") >= 0,
               "shell.qml must define sessionLogoutProc");
        verify(shellSrc.indexOf("onSessionLogoutRequested: ipcRouter.sessionLogout()") >= 0,
               "shell.qml must wire SessionMenu.onSessionLogoutRequested to ipcRouter.sessionLogout()");
        verify(shellSrc.indexOf("action === \"logout\"") >= 0
               && shellSrc.indexOf("exec uwsm stop") >= 0
               && shellSrc.indexOf("hl.dsp.exit()") >= 0
               && shellSrc.indexOf("loginctl terminate-session") >= 0,
               "shell.qml must execute uwsm stop with hyprctl and loginctl fallbacks on session logout");
    }

    function test_filesStandaloneEntrypointAndInvariants() {
        const filesQml = _readRelativeFile("../../shell/files.qml");
        verify(filesQml.length > 0, "Failed to read shell/files.qml");
        verify(filesQml.indexOf("//@ pragma AppId cc.attodao.PaleFlint.Files") === 0,
               "shell/files.qml line 1 must declare //@ pragma AppId cc.attodao.PaleFlint.Files");
        verify(filesQml.indexOf("Config.configurePaths(cfgPath, stPath);") >= 0,
               "shell/files.qml must call Config.configurePaths(cfgPath, stPath) on startup");
        verify(filesQml.indexOf("path: Config.configPath") >= 0 && filesQml.indexOf("path: Config.statePath") >= 0,
               "shell/files.qml must attach FileView watchers for Config.configPath and Config.statePath");
        verify(filesQml.indexOf("FloatingWindow {") >= 0,
               "shell/files.qml must host a FloatingWindow");
        verify(filesQml.indexOf("onClosed: Qt.quit()") >= 0,
               "shell/files.qml must exit cleanly via Qt.quit() on close");

        const qmlFiles = [
            "../../shell/files.qml",
            "../../shell/services/FilesAppService.qml",
            "../../shell/surfaces/files/FilesAppView.qml",
            "../../shell/surfaces/files/FilesSidebar.qml",
            "../../shell/surfaces/files/FilesPane.qml",
            "../../shell/surfaces/files/FilesInspector.qml",
            "../../shell/surfaces/files/FilesArchiveModals.qml",
            "../../shell/surfaces/files/FilesConnectModal.qml",
            "../../shell/surfaces/files/FilesShareModal.qml",
            "../../shell/surfaces/files/FilesJobsPopover.qml"
        ];
        for (let i = 0; i < qmlFiles.length; i++) {
            const src = _readRelativeFile(qmlFiles[i]);
            verify(src.length > 0, "Failed to read " + qmlFiles[i]);
            verify(src.indexOf("Array.isArray") < 0,
                   qmlFiles[i] + " must never use Array.isArray (use ListUtil)");
            verify(!/boundsBehavior:\s*Flickable\.StopAtBounds\b/.test(src),
                   qmlFiles[i] + " must not use unconditional Flickable.StopAtBounds");
            verify(!/font\.pixelSize:\s*[0-9]+\.[0-9]+/.test(src),
                   qmlFiles[i] + " must not use fractional font.pixelSize");
        }

        // Wave F5 regression invariants: syncMode schema alignment & keyring credential-store wiring
        const connectModalSrc = _readRelativeFile("../../shell/surfaces/files/FilesConnectModal.qml");
        verify(connectModalSrc.indexOf("\"virtual\"") >= 0 && connectModalSrc.indexOf("\"selective\"") >= 0,
               "FilesConnectModal.qml must use \"virtual\" and \"selective\" syncMode values");
        verify(connectModalSrc.indexOf("\"ondemand\"") < 0 && connectModalSrc.indexOf("\"selected\"") < 0,
               "FilesConnectModal.qml must never use legacy \"ondemand\"/\"selected\" syncMode values");
        verify(connectModalSrc.indexOf("syncMode: root.syncMode") >= 0
               && connectModalSrc.indexOf("password: root.password") >= 0
               && connectModalSrc.indexOf("saveToKeyring: root.saveToKeyring") >= 0,
               "FilesConnectModal.qml must forward syncMode, password, and saveToKeyring to connectRemote");

        const filesSvcSrc = _readRelativeFile("../../shell/services/FilesAppService.qml");
        verify(filesSvcSrc.indexOf("\"credential-store\"") >= 0 && filesSvcSrc.indexOf("\"--secret-env\"") >= 0,
               "FilesAppService.qml must invoke credential-store with --secret-env for remote passwords");
        verify(filesSvcSrc.indexOf("\"--sync-mode\"") >= 0,
               "FilesAppService.qml must pass --sync-mode on OpenCloud login");
        verify(filesSvcSrc.indexOf("\"ondemand\"") < 0,
               "FilesAppService.qml must not use legacy \"ondemand\" syncMode");

        const cfgSrc = _readRelativeFile("../../shell/core/Config.qml");
        verify(cfgSrc.indexOf("syncMode: \"virtual\"") >= 0 && cfgSrc.indexOf("syncMode: \"ondemand\"") < 0,
               "Config.qml must default files.opencloud.syncMode to \"virtual\"");
    }

    function test_waveP1LazyLoaderAsyncIoDpmsRevisionsAndIsolatedLock() {
        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        verify(shellSrc.length > 0, "Failed to read shell/shell.qml");

        // 1. LazyLoader for HomeScreen and all 12 cold overlays
        verify(shellSrc.indexOf("id: homeScreenLoader") >= 0
               && shellSrc.indexOf("active: Profile.homeScreenEnabled") >= 0,
               "shell.qml must lazily gate HomeScreen on Profile.homeScreenEnabled");
        const lazyLoaders = [
            "splitPartnerPickerLoader",
            "polkitDialogLoader",
            "controlCenterLoader",
            "clipboardPanelLoader",
            "quickNotePanelLoader",
            "notificationShadeLoader",
            "quickSettingsShadeLoader",
            "recentsOverviewLoader",
            "windowSwitcherLoader",
            "attosJobsPanelLoader",
            "tailscalePopupLoader",
            "cheatSheetOverlayLoader"
        ];
        for (let i = 0; i < lazyLoaders.length; i++) {
            verify(shellSrc.indexOf("id: " + lazyLoaders[i]) >= 0,
                   "shell.qml must wrap cold overlay with LazyLoader id: " + lazyLoaders[i]);
        }

        // 2. QuickSettingsShade single active layout Loader
        const qsSrc = _readRelativeFile("../../shell/surfaces/QuickSettingsShade.qml");
        verify(qsSrc.indexOf("id: ipadosGridLoader") >= 0
               && qsSrc.indexOf("active: root.resolvedLayout === \"ipados\"") >= 0,
               "QuickSettingsShade must lazily load IpadosControlCenterGrid");
        verify(qsSrc.indexOf("id: materialGridLoader") >= 0
               && qsSrc.indexOf("active: root.resolvedLayout === \"material\"") >= 0,
               "QuickSettingsShade must lazily load QuickSettingsTileGrid");

        // 3. Async emojis.json in Launcher & FileView + dpmsOff in AttosJobsService / PeriodicCommandPool / SysmonService
        const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
        verify(launcherSrc.indexOf("FileIO.readJson") < 0 && launcherSrc.indexOf("FileIO.js") < 0,
               "Launcher.qml must not use synchronous FileIO for emojis.json");
        verify(launcherSrc.indexOf("function _ensureEmojisLoaded()") >= 0
               && launcherSrc.indexOf("xhr.open(\"GET\", Qt.resolvedUrl(\"../data/emojis.json\"), true)") >= 0,
               "Launcher.qml must load emojis.json lazily and asynchronously");

        const jobsSrc = _readRelativeFile("../../shell/services/AttosJobsService.qml");
        verify(jobsSrc.indexOf("FileIO.readText") < 0 && jobsSrc.indexOf("FileIO.js") < 0,
               "AttosJobsService.qml must not use synchronous FileIO polling");
        verify(jobsSrc.indexOf("FileView {") >= 0 && jobsSrc.indexOf("watchChanges: root.enabled && !root.dpmsOff") >= 0,
               "AttosJobsService.qml must watch statusFile via FileView gated on !dpmsOff");
        verify(jobsSrc.indexOf("property bool dpmsOff: false") >= 0,
               "AttosJobsService.qml must expose dpmsOff");

        const poolSrc = _readRelativeFile("../../shell/services/PeriodicCommandPool.qml");
        verify(poolSrc.indexOf("property bool dpmsOff: false") >= 0
               && poolSrc.indexOf("running: root.itemNames.length > 0 && !root.dpmsOff") >= 0,
               "PeriodicCommandPool.qml must gate _tickTimer on !dpmsOff");

        const sysmonSrc = _readRelativeFile("../../shell/services/SysmonService.qml");
        verify(sysmonSrc.indexOf("property bool dpmsOff: false") >= 0
               && sysmonSrc.indexOf("running: root.active && !root.dpmsOff") >= 0,
               "SysmonService.qml must gate pollTimer on !dpmsOff");

        // 4. Domain-split HyprlandAdapter revisions
        const hyprSrc = _readRelativeFile("../../shell/compositor/HyprlandAdapter.qml");
        verify(hyprSrc.indexOf("property int _toplevelRev: 0") >= 0
               && hyprSrc.indexOf("property int _workspaceRev: 0") >= 0
               && hyprSrc.indexOf("property int _monitorRev: 0") >= 0,
               "HyprlandAdapter.qml must split _revision into _toplevelRev, _workspaceRev, _monitorRev");
        verify(hyprSrc.indexOf("void root._toplevelRev;") >= 0
               && hyprSrc.indexOf("void root._workspaceRev;") >= 0
               && hyprSrc.indexOf("void root._monitorRev;") >= 0,
               "HyprlandAdapter.qml must bind properties to their domain revision counters");

        // 5. FrameAnimation vsync throttling in FreeformDragHandle
        const dragSrc = _readRelativeFile("../../shell/surfaces/FreeformDragHandle.qml");
        verify(dragSrc.indexOf("FrameAnimation {") >= 0
               && dragSrc.indexOf("function _flushPendingMove()") >= 0,
               "FreeformDragHandle.qml must coalesce moves via FrameAnimation and flush on release");

        // 6. Isolated shell/lock.qml entrypoint, pale-flint-ctl exclusion, and shell.qml fallback wiring
        const lockQml = _readRelativeFile("../../shell/lock.qml");
        verify(lockQml.length > 0, "Failed to read shell/lock.qml");
        verify(lockQml.split(/\r?\n/)[0].trim() === "//@ pragma AppId cc.attodao.PaleFlint.Lock",
               "shell/lock.qml must declare //@ pragma AppId cc.attodao.PaleFlint.Lock");
        verify(lockQml.indexOf("Config.configurePaths(cfgPath, stPath);") >= 0,
               "shell/lock.qml must bootstrap Config.configurePaths");
        verify(lockQml.indexOf("target: \"lock\"") >= 0
               && lockQml.indexOf("function peek(") >= 0
               && lockQml.indexOf("function unlockNotify(") >= 0,
               "shell/lock.qml must expose IpcHandler target lock with peek and unlockNotify");
        verify(lockQml.indexOf("Qt.quit") >= 0,
               "shell/lock.qml must exit cleanly via Qt.quit on lockReleased");

        const ctlSrc = _readRelativeFile("../../bin/pale-flint-ctl");
        verify(ctlSrc.indexOf("endswith(\"/lock.qml\")") >= 0,
               "bin/pale-flint-ctl must exclude /lock.qml from shell discovery");

        verify(shellSrc.indexOf("pale-flint-lock") >= 0
               && shellSrc.indexOf("pale-flint-lock.service") >= 0
               && shellSrc.indexOf("unlockNotify") >= 0
               && shellSrc.indexOf("DisplayModeModel.isHyprlandSessionLocked") >= 0
               && shellSrc.indexOf("lockSpawnGuardTimer") >= 0
               && shellSrc.indexOf("_fallbackInProcess") >= 0,
               "shell.qml must launch pale-flint-lock.service, notify unlockNotify, check Hyprland lock state on exit, and fall back to in-process LockScreen");
    }

    function test_nonInteractiveOverlayPassThroughAndUnlockUserWake() {
        const osdSrc = _readRelativeFile("../../shell/surfaces/OsdOverlay.qml");
        verify(osdSrc.length > 0, "Failed to read shell/surfaces/OsdOverlay.qml");
        verify(osdSrc.indexOf("mask: Region {}") >= 0,
               "OsdOverlay.qml must set empty input mask: Region {} so touches pass through to fullscreen games");
        verify(osdSrc.indexOf("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None") >= 0,
               "OsdOverlay.qml must set WlrKeyboardFocus.None");

        const extraDimSrc = _readRelativeFile("../../shell/surfaces/ExtraDimOverlay.qml");
        verify(extraDimSrc.indexOf("mask: Region {}") >= 0
               && extraDimSrc.indexOf("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None") >= 0,
               "ExtraDimOverlay.qml must stay click-through with empty input mask and WlrKeyboardFocus.None");

        const snapSrc = _readRelativeFile("../../shell/surfaces/SnapPreviewOverlay.qml");
        verify(snapSrc.indexOf("mask: Region {}") >= 0
               && snapSrc.indexOf("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None") >= 0,
               "SnapPreviewOverlay.qml must stay click-through with empty input mask and WlrKeyboardFocus.None");

        const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
        const tooltipIdx = dockSrc.indexOf("id: tooltipWindow");
        verify(tooltipIdx >= 0, "Dock.qml must define tooltipWindow");
        const tooltipBlock = dockSrc.slice(tooltipIdx, dockSrc.indexOf("id: contextMenuWindow", tooltipIdx));
        verify(tooltipBlock.indexOf("mask: Region {}") >= 0
               && tooltipBlock.indexOf("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None") >= 0,
               "Dock.qml tooltipWindow must set empty input mask and WlrKeyboardFocus.None");

        const ghostIdx = dockSrc.indexOf("id: dragGhostWindow");
        verify(ghostIdx >= 0, "Dock.qml must define dragGhostWindow");
        const ghostBlock = dockSrc.slice(ghostIdx);
        verify(ghostBlock.indexOf("mask: Region {}") >= 0
               && ghostBlock.indexOf("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None") >= 0,
               "Dock.qml dragGhostWindow must set empty input mask and WlrKeyboardFocus.None");

        // Interactive toast overlays must keep input enabled.
        const notifToastSrc = _readRelativeFile("../../shell/surfaces/NotificationToasts.qml");
        verify(notifToastSrc.indexOf("mask: Region {}") < 0,
               "NotificationToasts.qml must keep input enabled for clickable actions and swipe dismiss");
        const shotToastSrc = _readRelativeFile("../../shell/surfaces/ScreenshotPreviewToast.qml");
        verify(shotToastSrc.indexOf("mask: Region {}") < 0,
               "ScreenshotPreviewToast.qml must keep input enabled for action buttons and swipe dismiss");

        const shellSrc = _readRelativeFile("../../shell/shell.qml");
        const gmIdx = shellSrc.indexOf("id: gameModeSvc");
        verify(gmIdx >= 0, "shell.qml must define gameModeSvc");
        const gmBlock = shellSrc.slice(gmIdx, shellSrc.indexOf("OskAutoService {", gmIdx));
        verify(gmBlock.indexOf("onDoubleSwipeArmed:") >= 0
               && gmBlock.indexOf("osdOverlay.show(") >= 0,
               "shell.qml must route GameModeService.onDoubleSwipeArmed through pass-through osdOverlay");

        // Unlock refreshes pale-flint-user-wake-ts in both isolated pale-flint-lock and shell.qml.
        const lockQml = _readRelativeFile("../../shell/lock.qml");
        verify(lockQml.indexOf("id: unlockUserWakeProc") >= 0
               && lockQml.indexOf("[\"pale-flint-power-toggle\", \"--user-wake\"]") >= 0
               && lockQml.indexOf("id: unlockQuitTimer") >= 0
               && lockQml.indexOf("unlockUserWakeProc.running = true;") >= 0
               && lockQml.indexOf("!unlockUserWakeProc.running && !root._quittingAfterUnlock") >= 0,
               "shell/lock.qml must run pale-flint-power-toggle --user-wake on lockReleased with a bounded quit timer");
        const timerMatch = lockQml.match(/id:\s*unlockQuitTimer[\s\S]*?interval:\s*([0-9]+)/);
        const stopMatch = shellSrc.match(/id:\s*isolatedLockStopTimer[\s\S]*?interval:\s*([0-9]+)/);
        verify(timerMatch !== null && stopMatch !== null
               && Number(timerMatch[1]) > 0 && Number(timerMatch[1]) < Number(stopMatch[1]),
               "shell/lock.qml unlockQuitTimer must be positive and strictly shorter than shell.qml isolatedLockStopTimer");

        const lockRelMatch = shellSrc.match(/onLockReleased:\s*\{([^}]*)\}/);
        verify(lockRelMatch !== null, "shell.qml must define lockScreen.onLockReleased");
        verify(lockRelMatch[1].indexOf("idleSvc.cancelNotificationPeek(true)") >= 0
               && lockRelMatch[1].indexOf("idleSvc.markUserWake()") >= 0,
               "shell.qml lockScreen.onLockReleased must refresh user-wake via idleSvc.markUserWake() (or cancelNotificationPeek(true))");
    }
}
