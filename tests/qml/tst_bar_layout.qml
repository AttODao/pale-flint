import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/BarLayoutModel.js" as BarLayoutModel
import "../../shell/core/DateFormat.js" as DateFormat
import "../../shell/surfaces/bar"
import "../../shell/surfaces/bar/modules"

Item {
    id: harness
    width: 400
    height: 40

    property bool dynamicFlag: false

    Component {
        id: dynamicModComp
        Rectangle {
            readonly property bool moduleVisible: harness.dynamicFlag
            implicitWidth: 64
            implicitHeight: 24
        }
    }

    Component {
        id: staticModComp
        Rectangle {
            implicitWidth: 40
            implicitHeight: 24
        }
    }

    BarModuleSlot {
        id: dynamicSlot
        moduleId: "attosJobs"
        moduleComponent: dynamicModComp
    }

    BarModuleSlot {
        id: staticSlot
        moduleId: "clock"
        moduleComponent: staticModComp
    }

    IpcRouter {
        id: ipcRouter
    }

    SignalSpy {
        id: barActionSpy
        target: ipcRouter
        signalName: "barActionRequested"
    }

    QtObject {
        id: fitMockNet
        property bool wifiEnabled: true
        property bool connected: true
        property bool wiredConnected: false
        property string iconText: "󰤨"
    }
    QtObject {
        id: fitMockBt
        property bool enabled: true
        property var connectedDevices: []
    }
    QtObject {
        id: fitMockAudio
        property real volume: 0.6
        property bool muted: false
    }
    QtObject {
        id: fitMockPower
        property bool hasBattery: true
        property int percentage: 100
        property bool isCharging: false
    }
    QtObject {
        id: fitMockNotif
        property int unreadCount: 0
        property bool dnd: false
    }
    QtObject {
        id: fitMockBar
        property int computedViewportWidth: 1600
        readonly property bool isCompactPortraitBar: Profile.isTablet
            && (Profile.isPortrait || (computedViewportWidth > 0 && computedViewportWidth < 680))
        readonly property bool isCompactLandscapeBar: Profile.isTablet
            && !isCompactPortraitBar
            && computedViewportWidth > 0
            && computedViewportWidth < 960
        readonly property int barBaseHeight: Profile.isTablet ? 44 : 34
        property bool isHomeVisible: true
        property bool showTabletHomeClock: true
        property bool usesCustomClockFormat: false
        property string clockTimeText: "19:00"
        property string clockDateText: "WED 23 DEC"
        property string dateClockText: "19:00 WED 23 DEC"
        property bool tailscaleConnected: false
        property var networkService: fitMockNet
        property var bluetoothService: fitMockBt
        property var audioService: fitMockAudio
        property var powerService: fitMockPower
        property var notificationService: fitMockNotif
        function launcherRequested() {}
        function calendarRequested() {}
        function notificationsRequested() {}
        function quickSettingsRequested() {}
        function controlCenterRequested() {}
        function sessionMenuRequested() {}
        function oskToggleRequested() {}
    }

    LauncherModule { id: fitLauncherMod; bar: fitMockBar }
    ClockModule { id: fitClockMod; bar: fitMockBar }
    WindowedBadgeModule { id: fitWinBadgeMod; bar: fitMockBar }
    OskModule { id: fitOskMod; bar: fitMockBar }
    SystemClusterModule { id: fitSysClusterMod; bar: fitMockBar }
    NotificationsModule { id: fitNotifMod; bar: fitMockBar }
    PowerModule { id: fitPowerMod; bar: fitMockBar }

    TestCase {
        name: "BarLayout"
        when: windowShown

        function test_known_modules_and_defaults() {
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("launcher") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("workspaces") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("clock") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("systemCluster") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("sysmon") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("clipboard") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("brightness") !== -1);
            verify(BarLayoutModel.KNOWN_BAR_MODULES.indexOf("power") !== -1);
            compare(BarLayoutModel.KNOWN_MODULES.length, BarLayoutModel.KNOWN_BAR_MODULES.length);

            const fallback = BarLayoutModel.resolveSlotModules([], BarLayoutModel.DEFAULT_LEFT, [], {});
            compare(fallback.length, BarLayoutModel.DEFAULT_LEFT.length);
            compare(fallback[0], "launcher");
            compare(fallback[1], "workspaces");
            compare(fallback[2], "windowTitle");
        }

        function test_custom_order_aliases_and_unknown_filtering() {
            const res = BarLayoutModel.resolveSlotModules(
                ["active-window", "custom:weather", "unknownWidget", "clock", "custom:missing", "clock"],
                BarLayoutModel.DEFAULT_LEFT,
                { weather: { exec: "echo 22C" } },
                {}
            );
            compare(res.length, 3);
            compare(res[0], "windowTitle");
            compare(res[1], "custom:weather");
            compare(res[2], "clock");
        }

        function test_tablet_fullscreen_workspace_guard() {
            const res = BarLayoutModel.resolveSlotModules(
                ["launcher", "workspaces", "windowTitle", "custom:net"],
                BarLayoutModel.DEFAULT_LEFT,
                ["net"],
                { isTabletFullscreen: true }
            );
            compare(res.length, 3);
            compare(res[0], "launcher");
            compare(res[1], "windowTitle");
            compare(res[2], "custom:net");
            compare(res.indexOf("workspaces"), -1);
        }

        function test_format_custom_output() {
            compare(BarLayoutModel.formatCustomOutput("  23C\n\n", "{text}", 40), "23C");
            compare(BarLayoutModel.formatCustomOutput("42%\n", "CPU {text}", 40), "CPU 42%");
            compare(BarLayoutModel.formatCustomOutput("   ", "{text}", 40), "");

            const longOut = BarLayoutModel.formatCustomOutput("abcdefghijklmnopqrstuvwxyz", "{text}", 10);
            verify(longOut.length <= 10);
            verify(longOut.endsWith("…"));
        }

        function test_bar_module_slot_visibility_no_deadlock() {
            // Static module without explicit moduleVisible property defaults to visible.
            compare(staticSlot.visible, true);
            compare(staticSlot.width, 40);

            // Dynamic module starting hidden (false) must recover cleanly to visible (true).
            harness.dynamicFlag = false;
            compare(dynamicSlot.visible, false);
            compare(dynamicSlot.width, 0);

            harness.dynamicFlag = true;
            compare(dynamicSlot.visible, true);
            compare(dynamicSlot.width, 64);

            // Toggle false -> true again to verify zero cyclic visible deadlock.
            harness.dynamicFlag = false;
            compare(dynamicSlot.visible, false);
            harness.dynamicFlag = true;
            compare(dynamicSlot.visible, true);
        }

        function test_custom_clock_format_pattern() {
            const sample = new Date(2026, 11, 19, 7, 5, 9); // 2026-12-19 07:05:09 (Sat)
            compare(DateFormat.formatWithPattern(sample, "yyyy/MM/dd HH:mm"), "2026/12/19 07:05");
            compare(DateFormat.formatWithPattern(sample, "%H:%M:%S"), "07:05:09");
            compare(DateFormat.formatShortDayDate(sample), "SAT 19 DEC");
        }

        function test_island_geometry_sparklines_and_overhang_mask() {
            compare(BarLayoutModel.computeIslandDrop(false), 5);
            compare(BarLayoutModel.computeIslandDrop(true), 6);

            compare(BarLayoutModel.shouldShowSparklines(1920, false), true);
            compare(BarLayoutModel.shouldShowSparklines(1600, false), true);
            compare(BarLayoutModel.shouldShowSparklines(1068, true), false);
            compare(BarLayoutModel.shouldShowSparklines(1068, false), false);
            compare(BarLayoutModel.shouldShowSparklines(0, false), true);

            const noMediaW = BarLayoutModel.computeIslandWidth(1600, false, true);
            const withMediaW = BarLayoutModel.computeIslandWidth(1600, true, true);
            verify(withMediaW > noMediaW);
            const narrowW = BarLayoutModel.computeIslandWidth(400, true, true);
            verify(narrowW <= Math.floor(400 * 0.44));

            const topMask = BarLayoutModel.computeOverhangMaskRect(1600, 42, 320, 6, false);
            compare(topMask.barRect.x, 0);
            compare(topMask.barRect.y, 0);
            compare(topMask.barRect.width, 1600);
            compare(topMask.barRect.height, 42);
            compare(topMask.islandRect.x, 640);
            compare(topMask.islandRect.y, 42);
            compare(topMask.islandRect.width, 320);
            compare(topMask.islandRect.height, 8);

            const bottomMask = BarLayoutModel.computeOverhangMaskRect(1920, 34, 400, 5, true);
            compare(bottomMask.barRect.y, 7);
            compare(bottomMask.islandRect.y, 0);
            compare(bottomMask.islandRect.height, 7);
        }

        function test_compute_status_bar_state() {
            // Tablet Fullscreen Home: visible, exclusiveZone 0, Top layer, trigger hidden.
            const home = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: true,
                tabletPeekActive: false,
                anyShadeOpen: false,
                barHeight: 40
            });
            compare(home.autoHidden, false);
            compare(home.visible, true);
            compare(home.exclusiveZone, 0);
            compare(home.overlayLayer, false);
            compare(home.triggerVisible, false);

            // Tablet Fullscreen over app (idle): auto-hidden, exclusiveZone 0, trigger visible.
            const appIdle = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                barHeight: 40
            });
            compare(appIdle.autoHidden, true);
            compare(appIdle.visible, false);
            compare(appIdle.exclusiveZone, 0);
            compare(appIdle.overlayLayer, false);
            compare(appIdle.triggerVisible, true);

            // Tablet Fullscreen peeked: visible on Overlay, exclusiveZone 0, trigger hidden.
            const peeked = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: true,
                anyShadeOpen: false,
                barHeight: 40
            });
            compare(peeked.autoHidden, false);
            compare(peeked.visible, true);
            compare(peeked.exclusiveZone, 0);
            compare(peeked.overlayLayer, true);
            compare(peeked.triggerVisible, false);

            // Tablet Fullscreen shade open: visible on Overlay, exclusiveZone 0, trigger hidden.
            const shadeOpen = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: true,
                barHeight: 40
            });
            compare(shadeOpen.autoHidden, false);
            compare(shadeOpen.visible, true);
            compare(shadeOpen.exclusiveZone, 0);
            compare(shadeOpen.overlayLayer, true);
            compare(shadeOpen.triggerVisible, false);

            // PC / Windowed: visible on Top, exclusiveZone == barHeight, trigger hidden.
            const desktop = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: false,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                barHeight: 36
            });
            compare(desktop.autoHidden, false);
            compare(desktop.visible, true);
            compare(desktop.exclusiveZone, 36);
            compare(desktop.overlayLayer, false);
            compare(desktop.triggerVisible, false);

            // Game Mode with suppressTouchGestures hides the top-edge trigger completely.
            const gameSuppress = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                gameModeActive: true,
                gameModeSuppressTouch: true,
                barHeight: 40
            });
            compare(gameSuppress.autoHidden, true);
            compare(gameSuppress.visible, false);
            compare(gameSuppress.triggerVisible, false);

            // Game Mode with suppressTouchGestures=false preserves top-edge trigger.
            const gameNoSuppress = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                gameModeActive: true,
                gameModeSuppressTouch: false,
                barHeight: 40
            });
            compare(gameNoSuppress.triggerVisible, true);
        }

        function test_classify_top_edge_pull_and_slim_tablet_bar() {
            compare(BarLayoutModel.classifyTopEdgePull(100, 1600, 0), "none");
            compare(BarLayoutModel.classifyTopEdgePull(100, 1600, 11), "none");
            compare(BarLayoutModel.classifyTopEdgePull(100, 1600, 12), "bar-peek");
            compare(BarLayoutModel.classifyTopEdgePull(1500, 1600, 27), "bar-peek");
            compare(BarLayoutModel.classifyTopEdgePull(0, 1600, 28), "notifications");
            compare(BarLayoutModel.classifyTopEdgePull(1151, 1600, 28), "notifications");
            compare(BarLayoutModel.classifyTopEdgePull(1152, 1600, 28), "quick-settings");
            compare(BarLayoutModel.classifyTopEdgePull(1599, 1600, 60), "quick-settings");
            // Custom rightRatio and zero-width fallback
            compare(BarLayoutModel.classifyTopEdgePull(799, 1000, 32, 0.2), "notifications");
            compare(BarLayoutModel.classifyTopEdgePull(800, 1000, 32, 0.2), "quick-settings");
            compare(BarLayoutModel.classifyTopEdgePull(0, 0, 40), "notifications");

            const slim = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: false,
                barHeight: 28
            });
            compare(slim.autoHidden, false);
            compare(slim.visible, true);
            compare(slim.exclusiveZone, 28);
            compare(slim.overlayLayer, false);
            compare(slim.triggerVisible, false);

            const slimNoReserve = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: false,
                gameModeActive: false,
                barHeight: 28
            });
            compare(slimNoReserve.visible, true);
            compare(slimNoReserve.exclusiveZone, 0);

            const slimHome = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: true,
                tabletPeekActive: false,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: false,
                barHeight: 28
            });
            compare(slimHome.visible, true);
            compare(slimHome.exclusiveZone, 0);

            const slimShade = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: true,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: false,
                barHeight: 28
            });
            compare(slimShade.overlayLayer, true);
            compare(slimShade.triggerVisible, false);

            const slimGameMode = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: true,
                barHeight: 28
            });
            compare(slimGameMode.autoHidden, true);
            compare(slimGameMode.visible, false);
            compare(slimGameMode.exclusiveZone, 0);
            compare(slimGameMode.triggerVisible, true);

            const slimPeek = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: true,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: false,
                trueFullscreenActive: false,
                barHeight: 28
            });
            compare(slimPeek.autoHidden, false);
            compare(slimPeek.visible, true);
            compare(slimPeek.exclusiveZone, 28);
            compare(slimPeek.overlayLayer, true);
            compare(slimPeek.triggerVisible, false);

            const slimTrueFs = BarLayoutModel.computeStatusBarState({
                showBar: true,
                isTabletFullscreen: true,
                isHomeVisible: false,
                tabletPeekActive: false,
                anyShadeOpen: false,
                tabletAlwaysVisible: true,
                tabletReserveSpace: true,
                gameModeActive: false,
                trueFullscreenActive: true,
                barHeight: 28
            });
            compare(slimTrueFs.autoHidden, true);
            compare(slimTrueFs.visible, false);
            compare(slimTrueFs.exclusiveZone, 0);
            compare(slimTrueFs.overlayLayer, false);
            compare(slimTrueFs.triggerVisible, true);

            compare(BarLayoutModel.shouldUseTrueFullscreen(false, false, true), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(false, true, true), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(true, false, true), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(true, false, false), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(true, true, false), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(true, true, true), false);
            compare(BarLayoutModel.shouldUseTrueFullscreen(true, true, undefined), false);
        }

        function test_ipc_bar_actions() {
            barActionSpy.clear();
            ipcRouter.barAction("peek");
            ipcRouter.barAction("hide");
            ipcRouter.barAction("toggle");
            compare(barActionSpy.count, 3);
            compare(barActionSpy.signalArguments[0][0], "peek");
            compare(barActionSpy.signalArguments[1][0], "hide");
            compare(barActionSpy.signalArguments[2][0], "toggle");

            // Confirm IpcHandler target "bar" exists on IpcRouter.
            let foundBarHandler = false;
            const kids = ipcRouter.data;
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && kids[i].target === "bar") {
                    foundBarHandler = true;
                    break;
                }
            }
            verify(foundBarHandler);
        }

        function test_profile_default_slots_and_windowed_badge_resolution() {
            const pcSlots = BarLayoutModel.defaultSlotsForProfile(false, false);
            compare(pcSlots.left, BarLayoutModel.DEFAULT_LEFT);
            compare(pcSlots.center, BarLayoutModel.DEFAULT_CENTER);
            compare(pcSlots.right, BarLayoutModel.DEFAULT_RIGHT);

            const fsSlots = BarLayoutModel.defaultSlotsForProfile(true, false);
            compare(fsSlots.left, ["launcher", "windowTitle"]);
            compare(fsSlots.center, ["clock"]);
            compare(fsSlots.right, ["windowedBadge", "osk", "privacy", "systemCluster"]);

            const winSlots = BarLayoutModel.defaultSlotsForProfile(false, true);
            compare(winSlots.left, ["launcher", "workspaces", "windowTitle"]);
            compare(winSlots.center, ["clock"]);
            verify(winSlots.right.indexOf("windowedBadge") !== -1);

            compare(BarLayoutModel.normalizeModuleId("windowed-badge"), "windowedBadge");
            compare(BarLayoutModel.normalizeModuleId("windowedBadge"), "windowedBadge");

            // Tablet devices converged/switched to laptop/desktop keep windowedBadge + osk visible.
            const kept = BarLayoutModel.ensureTabletDeviceRightModules(["privacy", "systemCluster"], true);
            compare(kept, ["windowedBadge", "osk", "privacy", "systemCluster"]);
            const noDup = BarLayoutModel.ensureTabletDeviceRightModules(["windowedBadge", "privacy", "osk"], true);
            compare(noDup, ["windowedBadge", "privacy", "osk"]);
            const pcUnchanged = BarLayoutModel.ensureTabletDeviceRightModules(["privacy", "systemCluster"], false);
            compare(pcUnchanged, ["privacy", "systemCluster"]);

            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/StatusBar.qml"), false);
            xhr.send();
            const statusBarSrc = String(xhr.responseText || "");
            verify(statusBarSrc.length > 0);
            verify(statusBarSrc.indexOf("windowedBadge: modWindowedBadgeComp") !== -1);
            verify(statusBarSrc.indexOf("BarLayoutModel.normalizeModuleId(modId)") !== -1);
            verify(statusBarSrc.indexOf("MouseArea") === -1);
            verify(statusBarSrc.indexOf("trueFullscreenActive: root.trueFullscreenActive") !== -1);
            verify(statusBarSrc.indexOf("y: root.barAtBottom ? 0 : (parent.height - height)") !== -1);
            verify(statusBarSrc.indexOf("anchors.top: root.barAtBottom") === -1);
            verify(statusBarSrc.indexOf("anchors.bottom: root.barAtBottom") === -1);

            const trigXhr = new XMLHttpRequest();
            trigXhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/StatusBarPeekTrigger.qml"), false);
            trigXhr.send();
            const trigSrc = String(trigXhr.responseText || "");
            verify(trigSrc.length > 0);
            verify(trigSrc.indexOf("BarLayoutModel.computeStatusBarState({") !== -1);
            verify(trigSrc.indexOf("trueFullscreenActive: root.trueFullscreenActive") !== -1);
            verify(trigSrc.indexOf("implicitHeight: 20") !== -1);
            verify(trigSrc.indexOf("exclusiveZone: -1") !== -1);

            verify(statusBarSrc.indexOf("steppedCenterIsland") !== -1);
            verify(statusBarSrc.indexOf("mask: Region {") !== -1);
            verify(statusBarSrc.indexOf("BarLayoutModel.computeOverhangMaskRect(") !== -1);
            verify(statusBarSrc.indexOf("MediaMiniCluster {") !== -1);
            verify(statusBarSrc.indexOf("radiusPill") < 0);
            verify(statusBarSrc.indexOf("color: Theme.flintBase") !== -1);
            verify(statusBarSrc.indexOf('? "transparent" : Theme.flintBase') < 0);
            verify(statusBarSrc.indexOf("visible: !(Profile.isTabletFullscreen && root.isHomeVisible)") < 0);
            verify(statusBarSrc.indexOf("readonly property bool useTabletSlimBar: false") !== -1);
            verify(statusBarSrc.indexOf("readonly property bool showCenterIsland: root.hasVisibleCenterContent") !== -1);
            verify(statusBarSrc.indexOf("statusBarMultitaskPill") < 0);
            verify(statusBarSrc.indexOf("Math.max(180, leftSlotRow.implicitWidth + 24)") < 0);
            verify(statusBarSrc.indexOf("Config.bar && Config.bar.hideClockOnHome === true") !== -1);
            const statusBarNorm = statusBarSrc.replace(/\s+/g, " ");
            verify(statusBarNorm.indexOf("barBaseHeight: Profile.isTablet ? ThemeTokens.BAR_HEIGHT_TABLET") !== -1);
            verify(statusBarNorm.indexOf("anchors.leftMargin: Profile.isTablet ? 10 : 8") !== -1);
            verify(statusBarNorm.indexOf("anchors.rightMargin: Profile.isTablet ? 10 : 8") !== -1);
            verify(statusBarNorm.indexOf("spacing: Profile.isTablet ? 8 : 6") !== -1);
            verify(statusBarNorm.indexOf("(root.tabletPeekActive || root.tabletAlwaysVisible)") !== -1);

            const modFiles = [
                "LauncherModule", "WorkspacesModule", "WindowedBadgeModule", "WindowTitleModule",
                "ClockModule", "MediaModule", "SysmonModule", "SystemClusterModule", "PowerModule",
                "TailscaleModule", "PrivacyModule", "RecordingModule", "NotificationsModule",
                "AttosJobsModule", "OskModule", "BrightnessModule"
            ];
            const modSources = {};
            for (let i = 0; i < modFiles.length; i++) {
                const mxhr = new XMLHttpRequest();
                mxhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/bar/modules/" + modFiles[i] + ".qml"), false);
                mxhr.send();
                const msrc = String(mxhr.responseText || "");
                verify(msrc.length > 0, "Failed to read " + modFiles[i]);
                verify(msrc.indexOf("radiusPill") < 0, modFiles[i] + " must not use radiusPill");
                modSources[modFiles[i]] = msrc;
            }

            // Unified tablet module sizing and behavior across Windowed, Home, and Fullscreen.
            const launcherSrc = modSources["LauncherModule"];
            verify(launcherSrc.indexOf("readonly property bool isTab: Profile.isTablet") !== -1);
            verify(launcherSrc.indexOf("height: root.isTab ? 28 : 22") !== -1);
            verify(launcherSrc.indexOf("horizontalPadding: root.isTab ? 10 : 8") !== -1);
            verify(launcherSrc.indexOf("verticalPadding: root.isTab ? 5 : 3") !== -1);

            const titleSrc = modSources["WindowTitleModule"];
            verify(titleSrc.indexOf("implicitHeight: Profile.isTablet ? 28 : 22") !== -1);
            verify(titleSrc.indexOf("horizontalAlignment: Text.AlignLeft") !== -1);
            verify(titleSrc.indexOf("Profile.isPortrait ? 150 : 220") !== -1);
            verify(titleSrc.indexOf("hideOnTabletHome") !== -1);
            verify(titleSrc.indexOf("hideForMultitaskPill") < 0);

            const clockSrc = modSources["ClockModule"];
            verify(clockSrc.indexOf("isTabFs") < 0);
            verify(clockSrc.indexOf("isSlimBar") < 0);
            verify(clockSrc.indexOf("clockRow.implicitWidth + 12") !== -1);
            verify(clockSrc.indexOf("implicitHeight: _hitH") !== -1);
            verify(clockSrc.indexOf("root.bar.calendarRequested()") !== -1);
            verify(clockSrc.indexOf("bar.showTabletHomeClock") !== -1);

            const badgeSrc = modSources["WindowedBadgeModule"];
            verify(badgeSrc.indexOf("readonly property bool moduleVisible: Profile.isTablet || isLaptopOnTablet") !== -1);
            verify(badgeSrc.indexOf("readonly property bool canToggle: Profile.isTablet || isLaptopOnTablet") !== -1);
            verify(badgeSrc.indexOf("height: (Profile.isTablet || root.isLaptopOnTablet) ? 34 : 22") !== -1);
            verify(badgeSrc.indexOf("iconText: Profile.isPortrait ? \"\" : root.modeIcon") !== -1);
            verify(badgeSrc.indexOf("iconPixelSize: Theme.px(15)") !== -1);
            verify(badgeSrc.indexOf("fontPixelSize: Theme.px((Profile.isTablet || root.isLaptopOnTablet) ? 12 : 10)") !== -1);
            verify(badgeSrc.indexOf('Profile.setTabletDisplayMode("windowed")') !== -1);

            const oskSrc = modSources["OskModule"];
            verify(oskSrc.indexOf("width: root.isTab ? 44 : 28") !== -1);
            verify(oskSrc.indexOf("height: root.isTab ? 34 : 24") !== -1);
            verify(oskSrc.indexOf("Theme.px(root.isTab ? 20 : 13)") !== -1);

            const privModSrc = modSources["PrivacyModule"];
            verify(privModSrc.indexOf("ChamferSurface {") !== -1);
            verify(privModSrc.indexOf("height: root.isTab ? 34 : 22") !== -1);
            verify(privModSrc.indexOf("Theme.px(root.isTab ? 17 : 11)") !== -1);

            const sysModSrc = modSources["SystemClusterModule"];
            verify(sysModSrc.indexOf("Math.max(root.isTab ? 34 : 24, clusterRow.implicitHeight + (root.isTab ? 10 : 8))") !== -1);
            verify(sysModSrc.indexOf("Theme.px(root.isTab ? 18 : 12)") !== -1);
            verify(sysModSrc.indexOf("Theme.px(root.isTab ? 17 : 12)") !== -1);
            verify(sysModSrc.indexOf("Theme.px(root.isTab ? 16 : 12)") !== -1);
            verify(sysModSrc.indexOf("Theme.px(root.isTab ? 14 : 10)") !== -1);
            verify(sysModSrc.indexOf("sysClusterDivider") !== -1);
            verify(sysModSrc.indexOf("implicitHeight: root.isTab ? 10 : 6") !== -1);
            verify(sysModSrc.indexOf("emptyColor: Theme.controlBorder") !== -1);

            const notifSrc = modSources["NotificationsModule"];
            verify(notifSrc.indexOf("isTabFs") < 0);

            const slotXhr = new XMLHttpRequest();
            slotXhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/bar/BarModuleSlot.qml"), false);
            slotXhr.send();
            const slotSrc = String(slotXhr.responseText || "");
            verify(slotSrc.indexOf("ChamferSurface {") !== -1);
            verify(slotSrc.indexOf("radius: 12") < 0);

            const privXhr = new XMLHttpRequest();
            privXhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/bar/BarPrivacyPopover.qml"), false);
            privXhr.send();
            const privSrc = String(privXhr.responseText || "");
            verify(privSrc.indexOf("ChamferSurface {") !== -1);
            verify(privSrc.indexOf("RecessedWell {") !== -1);
            verify(privSrc.indexOf("radiusPill") < 0);
            verify(privSrc.indexOf("#D97706") < 0);
            verify(privSrc.indexOf("#DC2626") < 0);
        }

        function test_status_bar_slot_fit_desktop_landscape_portrait() {
            function computeSideZone(viewportWidth) {
                const targetW = BarLayoutModel.computeIslandWidth(viewportWidth, false, Profile.isTablet);
                const islandPad = fitMockBar.isCompactPortraitBar ? 16 : (Profile.isTablet ? 28 : 24);
                const resolvedW = Math.max(targetW, Math.round(fitClockMod.implicitWidth + islandPad));
                return Math.max(80, Math.floor((viewportWidth - resolvedW) / 2) - (Profile.isTablet ? 18 : 14));
            }

            // 1. Desktop (1600px)
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "desktop" });
            Profile.isPortrait = false;
            fitMockBar.computedViewportWidth = 1600;
            wait(15);
            const deskMax = computeSideZone(1600);
            const deskLeft = fitLauncherMod.implicitWidth;
            const deskRight = fitNotifMod.implicitWidth + 6 + fitSysClusterMod.implicitWidth + 6 + fitPowerMod.implicitWidth;
            verify(deskLeft <= deskMax, "Desktop leftSlotRow overflow: " + deskLeft + " > " + deskMax);
            verify(deskRight <= deskMax, "Desktop rightSlotRow overflow: " + deskRight + " > " + deskMax);

            // 2. Tablet-landscape (830px logical width @ 1660x1220 scale 2)
            Config.loadConfigObject({ profile: "tablet" });
            Profile.isPortrait = false;
            fitMockBar.computedViewportWidth = 830;
            wait(15);
            compare(fitMockBar.isCompactPortraitBar, false);
            compare(fitMockBar.isCompactLandscapeBar, true);
            compare(fitClockMod.showDatePart, true);
            const landMax = computeSideZone(830);
            const landLeft = fitLauncherMod.implicitWidth;
            const landRight = fitWinBadgeMod.implicitWidth + 8 + fitOskMod.implicitWidth + 8 + fitSysClusterMod.implicitWidth;
            verify(landLeft <= landMax, "Tablet-landscape leftSlotRow overflow: " + landLeft + " > " + landMax);
            verify(landRight <= landMax, "Tablet-landscape rightSlotRow overflow: " + landRight + " > " + landMax);

            // 3. Tablet-portrait (570px logical width @ 1140x1760 scale 2)
            Config.loadConfigObject({ profile: "tablet" });
            Profile.isPortrait = true;
            fitMockBar.computedViewportWidth = 570;
            wait(15);
            compare(fitMockBar.isCompactPortraitBar, true);
            compare(fitClockMod.showDatePart, false);
            const meter = findChild(fitSysClusterMod, "sysClusterBatteryMeter");
            verify(meter !== null);
            compare(meter.segments, 3);
            const portMax = computeSideZone(570);
            const portLeft = fitLauncherMod.implicitWidth;
            const portRight = fitWinBadgeMod.implicitWidth + 4 + fitOskMod.implicitWidth + 4 + fitSysClusterMod.implicitWidth;
            verify(portLeft <= portMax, "Tablet-portrait leftSlotRow overflow: " + portLeft + " > " + portMax);
            verify(portRight <= portMax, "Tablet-portrait rightSlotRow overflow: " + portRight + " > " + portMax);

            // Verify StatusBar.qml exposes slot container/row objectNames for check-layout.py audit.
            const barXhr = new XMLHttpRequest();
            barXhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/StatusBar.qml"), false);
            barXhr.send();
            const barSrc = String(barXhr.responseText || "");
            verify(barSrc.indexOf('objectName: "statusBarLeftSlotContainer"') !== -1);
            verify(barSrc.indexOf('objectName: "statusBarLeftSlotRow"') !== -1);
            verify(barSrc.indexOf('objectName: "statusBarRightSlotContainer"') !== -1);
            verify(barSrc.indexOf('objectName: "statusBarRightSlotRow"') !== -1);

            Config.resetToDefaults();
            Profile.isPortrait = false;
        }
    }
}
