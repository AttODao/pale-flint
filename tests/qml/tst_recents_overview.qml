import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 800

    QtObject {
        id: mockSlideOver
        property bool enabled: true
        property var attached: []
        function attach(addr) {
            attached = attached.concat([String(addr || "")]);
            return true;
        }
        function reset() {
            attached = [];
        }
    }

    QtObject {
        id: mockTabletWin
        property var unstashed: []
        function unstashWindow(addr) {
            unstashed = unstashed.concat([String(addr || "")]);
            return true;
        }
        function reset() {
            unstashed = [];
        }
    }

    RecentsOverviewContent {
        id: recents
        anchors.fill: parent
        active: true
        windows: CompositorAdapter.toplevels
        parkedWindows: []
        isPortrait: false
    }

    SignalSpy {
        id: closeSpy
        target: recents
        signalName: "closeRequested"
    }

    SignalSpy {
        id: homeSpy
        target: recents
        signalName: "homeReturnRequested"
    }

    TestCase {
        name: "RecentsOverviewTests"
        when: windowShown

        function _findByObjectName(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], name);
                if (found) return found;
            }
            return null;
        }

        function _findInGrid(grid, name) {
            if (!grid) return null;
            return _findByObjectName(grid.contentItem, name);
        }

        function _countCommands(cmdName) {
            const log = CompositorAdapter.impl.commandLog;
            let count = 0;
            for (let i = 0; i < log.length; i++) {
                if (log[i].command === cmdName) count++;
            }
            return count;
        }

        function _lastCommand(cmdName) {
            const log = CompositorAdapter.impl.commandLog;
            for (let i = log.length - 1; i >= 0; i--) {
                if (log[i].command === cmdName) return log[i];
            }
            return null;
        }

        function _loadFixture(list) {
            CompositorAdapter.selectBackend("mock");
            recents.windows = Qt.binding(function() { return CompositorAdapter.toplevels; });
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1280, height: 800, focused: true, activeWorkspaceId: 1 }],
                workspaces: [{ id: 1, name: "1", active: true }],
                toplevels: list
            });
            recents.active = false;
            wait(20);
            recents.active = true;
            closeSpy.clear();
            homeSpy.clear();
            wait(220);
            waitForItemPolished(recents);
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet", theme: { reducedMotion: false } });
            Profile.hardwareInputAttached = false;
            recents.slideOverService = null;
            recents.tabletWindowService = null;
            recents.waylandToplevelLookup = null;
            recents.parkedWindows = [];
        }

        function test_close_button_and_swipe_up_and_autoclose() {
            _loadFixture([
                { address: "5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true },
                { address: "0x5583a2b4c1", appId: "firefox", title: "Firefox", workspaceId: 1, focused: false }
            ]);

            // ToplevelModel normalizes bare hex address to 0x-prefixed form
            compare(recents.windows.length, 2);
            compare(recents.windows[0].address, "0x5583a2b4c0");
            compare(recents.windows[1].address, "0x5583a2b4c1");

            const grid = _findByObjectName(recents, "recentsGrid");
            verify(grid !== null);
            compare(grid.count, 2);

            // 1. Close button triggers fly-away immediately & calls closeToplevel; card stays mid-flight
            const card0 = _findInGrid(grid, "recentsCard_0");
            const closeBtn0 = _findInGrid(grid, "recentsCloseBtn_0");
            verify(card0 !== null && closeBtn0 !== null);
            mouseClick(closeBtn0);

            const closeCmd1 = _lastCommand("closeToplevel");
            verify(closeCmd1 !== null);
            compare(closeCmd1.args.address, "0x5583a2b4c0");
            compare(recents.isAddressClosing("0x5583a2b4c0"), true);
            compare(card0.isClosing, true);
            compare(recents.remainingWindowCount(), 1);
            compare(closeSpy.count, 0);
            compare(homeSpy.count, 0);

            // Wait for 210ms fly-away completion -> card removed from grid
            wait(260);
            waitForItemPolished(recents);
            compare(grid.count, 1);
            compare(closeSpy.count, 0);
            compare(homeSpy.count, 0);

            // 2. Swipe-up on last window triggers fly-away without focusing or killing animation early
            const preview0 = _findInGrid(grid, "recentsPreview_0");
            verify(preview0 !== null, "Expected recentsPreview_0 for remaining window");
            const focusBefore = _countCommands("focusToplevel");

            mouseDrag(preview0, preview0.width / 2, preview0.height * 0.75, 0, -140);

            const closeCmd2 = _lastCommand("closeToplevel");
            verify(closeCmd2 !== null);
            compare(closeCmd2.args.address, "0x5583a2b4c1");
            compare(_countCommands("focusToplevel"), focusBefore, "Swipe-up must not trigger focusToplevel");
            compare(closeSpy.count, 0, "Must wait for fly-away animation before closing Recents");
            compare(homeSpy.count, 0, "Must wait for fly-away animation before returning Home");

            // After fly-away finishes, card is removed and homeReturnRequested + closeRequested fire
            wait(260);
            compare(grid.count, 0);
            compare(homeSpy.count, 1);
            compare(closeSpy.count, 1);
        }

        function test_slow_app_flyaway_dismiss_reflow_and_home_return() {
            CompositorAdapter.selectBackend("mock");
            Config.loadConfigObject({ profile: "tablet", theme: { reducedMotion: false } });
            const slowList = [
                { address: "0xaaa111", appId: "floorp", title: "Floorp", workspaceId: 1, focused: true },
                { address: "0xbbb222", appId: "foot", title: "Foot", workspaceId: 1, focused: false }
            ];
            recents.windows = slowList;
            recents.active = false;
            wait(20);
            recents.active = true;
            closeSpy.clear();
            homeSpy.clear();
            wait(220);
            waitForItemPolished(recents);

            const grid = _findByObjectName(recents, "recentsGrid");
            const card0 = _findInGrid(grid, "recentsCard_0");
            const surface0 = _findInGrid(grid, "recentsCardSurface_0");
            const closeBtn0 = _findInGrid(grid, "recentsCloseBtn_0");
            verify(grid !== null && card0 !== null && surface0 !== null && closeBtn0 !== null);
            compare(grid.count, 2);

            // Closing first slow app marks it closing while still present in windows[]
            mouseClick(closeBtn0);
            compare(recents.isAddressClosing("0xaaa111"), true);
            compare(card0.isClosing, true);
            compare(surface0.enabled, false);
            compare(recents.remainingWindowCount(), 1);
            compare(closeSpy.count, 0);
            compare(homeSpy.count, 0);

            // Mid-flight check: still rendered in grid while flying away
            wait(80);
            compare(grid.count, 2);
            verify(surface0.y < -10, "Expected card to fly upward mid-flight");

            // After 210ms fly-away finishes, card is filtered out immediately even though still in windows[]
            wait(200);
            waitForItemPolished(recents);
            compare(grid.count, 1);
            compare(recents.isAddressClosing("0xaaa111"), false);
            compare(recents.isAddressDismissed("0xaaa111"), true);
            compare(recents.remainingWindowCount(), 1);

            // Closing last slow app waits for fly-away before emitting homeReturnRequested + closeRequested
            const closeBtnLast = _findInGrid(grid, "recentsCloseBtn_0");
            verify(closeBtnLast !== null);
            mouseClick(closeBtnLast);
            compare(recents.isAddressClosing("0xbbb222"), true);
            compare(recents.remainingWindowCount(), 0);
            compare(homeSpy.count, 0);
            compare(closeSpy.count, 0);

            wait(260);
            compare(grid.count, 0);
            compare(homeSpy.count, 1);
            compare(closeSpy.count, 1);

            // Subsequent windows update to empty list must NOT double-emit and prunes maps
            recents.windows = [];
            wait(20);
            compare(homeSpy.count, 1);
            compare(closeSpy.count, 1);
            compare(recents.isAddressClosing("0xaaa111"), false);
            compare(recents.isAddressDismissed("0xaaa111"), false);
            compare(recents.isAddressClosing("0xbbb222"), false);
            compare(recents.isAddressDismissed("0xbbb222"), false);
        }

        function test_reduced_motion_instant_dismiss_and_overlay_visibility() {
            Config.loadConfigObject({ profile: "tablet", theme: { reducedMotion: true } });
            CompositorAdapter.selectBackend("mock");
            recents.windows = [
                { address: "0x111", appId: "app1", title: "App 1", workspaceId: 1, focused: true },
                { address: "0x222", appId: "app2", title: "App 2", workspaceId: 1, focused: false }
            ];
            recents.active = false;
            wait(10);
            recents.active = true;
            wait(20);
            waitForItemPolished(recents);

            const grid = _findByObjectName(recents, "recentsGrid");
            const surface0 = _findInGrid(grid, "recentsCardSurface_0");
            const closeBtn0 = _findInGrid(grid, "recentsCloseBtn_0");
            verify(grid !== null && surface0 !== null && closeBtn0 !== null);

            mouseClick(closeBtn0);
            // Instant fly-away geometry before 0ms timer ticks
            compare(Math.round(surface0.y), -(recents.gridMetrics.cardHeight + 90));
            verify(Math.abs(surface0.scale - 0.84) < 0.01);
            verify(surface0.opacity < 0.02);

            // Card removed on next timer tick
            wait(30);
            compare(grid.count, 1);
            compare(recents.isAddressDismissed("0x111"), true);

            // Closing overlay drops keepVisible immediately under reducedMotion
            recents.active = false;
            compare(recents.keepVisible, false);
            compare(recents.isAddressDismissed("0x111"), false);

            // Reopening resets any lingering closing/dismissed maps
            recents._closingAddresses = ({ "0x222": true });
            recents._dismissedAddresses = ({ "0x222": true });
            recents.active = true;
            compare(recents.isAddressClosing("0x222"), false);
            compare(recents.isAddressDismissed("0x222"), false);
        }

        function test_overlay_close_transition_keeps_visible_during_fade() {
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);
            compare(recents.keepVisible, true);

            recents.active = false;
            compare(recents.keepVisible, true, "keepVisible must stay true during exit fade");

            wait(240);
            compare(recents.keepVisible, false, "keepVisible must clear after exit transition finishes");
        }

        function test_short_drag_resets_without_close_or_focus() {
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);

            const grid = _findByObjectName(recents, "recentsGrid");
            const card0 = _findInGrid(grid, "recentsCard_0");
            const preview0 = _findInGrid(grid, "recentsPreview_0");
            verify(card0 !== null && preview0 !== null);

            mouseDrag(preview0, preview0.width / 2, preview0.height * 0.75, 0, -35);
            wait(30);

            compare(card0.dragOffsetY, 0);
            compare(_countCommands("closeToplevel"), 0);
            compare(_countCommands("focusToplevel"), 0);
            compare(recents.windows.length, 1);
            compare(closeSpy.count, 0);
        }

        function test_tap_preview_focuses_and_closes_overview() {
            _loadFixture([
                { address: "5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: false }
            ]);

            const grid = _findByObjectName(recents, "recentsGrid");
            const preview0 = _findInGrid(grid, "recentsPreview_0");
            verify(preview0 !== null);

            mouseClick(preview0, preview0.width * 0.4, preview0.height * 0.4);
            wait(20);

            const focusCmd = _lastCommand("focusToplevel");
            verify(focusCmd !== null);
            compare(focusCmd.args.address, "0x5583a2b4c0");
            compare(closeSpy.count, 1);
        }

        function test_tap_scrim_closes_overview() {
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);

            mouseClick(recents, 12, 12);
            wait(20);

            compare(_countCommands("closeToplevel"), 0);
            compare(_countCommands("focusToplevel"), 0);
            compare(closeSpy.count, 1);
        }

        function test_action_pill_split_does_not_fall_through_to_focus() {
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: false }
            ]);

            const grid = _findByObjectName(recents, "recentsGrid");
            const splitBtn0 = _findInGrid(grid, "recentsSplitBtn_0");
            verify(splitBtn0 !== null, "Expected recentsSplitBtn_0");

            mouseClick(splitBtn0);
            wait(20);

            const snapCmd = _lastCommand("snapToplevel");
            verify(snapCmd !== null);
            compare(snapCmd.args.address, "0x5583a2b4c0");
            compare(_countCommands("focusToplevel"), 0, "Split pill button must not fall through to previewTap");
            compare(closeSpy.count, 1);
        }

        function test_card_action_buttons_are_48px_and_pill_is_56px() {
            recents.slideOverService = mockSlideOver;
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);

            const grid = _findByObjectName(recents, "recentsGrid");
            const pill0 = _findInGrid(grid, "recentsActionPill_0");
            const closeBtn0 = _findInGrid(grid, "recentsCloseBtn_0");
            const splitBtn0 = _findInGrid(grid, "recentsSplitBtn_0");
            const freeformBtn0 = _findInGrid(grid, "recentsFreeformBtn_0");
            const slideBtn0 = _findInGrid(grid, "recentsSlideOverBtn_0");
            verify(pill0 !== null && closeBtn0 !== null && splitBtn0 !== null && freeformBtn0 !== null && slideBtn0 !== null);
            compare(pill0.height, 56);
            verify(closeBtn0.width >= 48 && closeBtn0.height >= 48);
            verify(splitBtn0.width >= 48 && splitBtn0.height >= 48);
            verify(freeformBtn0.width >= 48 && freeformBtn0.height >= 48);
            verify(slideBtn0.width >= 48 && slideBtn0.height >= 48);
        }

        function test_parked_shelf_visibility_restore_and_close() {
            mockSlideOver.reset();
            mockTabletWin.reset();
            recents.slideOverService = mockSlideOver;
            recents.tabletWindowService = mockTabletWin;
            recents.parkedWindows = [];
            _loadFixture([
                { address: "0x1", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);
            const shelf = _findByObjectName(recents, "recentsParkedShelf");
            verify(shelf !== null);
            compare(shelf.visible, false);

            recents.parkedWindows = [
                { address: "0xstash1", appId: "obsidian", title: "Notes", kind: "stash", badge: "STASHED", workspaceName: "special:pf-stash" },
                { address: "0xslide1", appId: "chat", title: "Chat", kind: "slideover", badge: "SLIDE OVER", workspaceName: "special:pf-slideover" }
            ];
            wait(20);
            waitForItemPolished(recents);
            compare(shelf.visible, true);

            const parkedList = _findByObjectName(recents, "recentsParkedList");
            verify(parkedList !== null);
            compare(parkedList.count, 2);

            const closeBtn0 = _findInGrid(parkedList, "recentsParkedCloseBtn_0");
            const restoreBtn0 = _findInGrid(parkedList, "recentsParkedRestoreBtn_0");
            const restoreBtn1 = _findInGrid(parkedList, "recentsParkedRestoreBtn_1");
            verify(closeBtn0 !== null && restoreBtn0 !== null && restoreBtn1 !== null);
            verify(closeBtn0.width >= 48 && closeBtn0.height >= 48);

            // Close parked stash window calls closeToplevel without closing Recents.
            mouseClick(closeBtn0);
            wait(20);
            const closeCmd = _lastCommand("closeToplevel");
            verify(closeCmd !== null);
            compare(closeCmd.args.address, "0xstash1");
            compare(closeSpy.count, 0);

            // Restore stashed window calls tabletWindowService.unstashWindow and closes Recents.
            mouseClick(restoreBtn0);
            wait(20);
            compare(mockTabletWin.unstashed, ["0xstash1"]);
            compare(closeSpy.count, 1);

            // Restore slide-over window calls slideOverService.attach and closes Recents.
            mouseClick(restoreBtn1);
            wait(20);
            compare(mockSlideOver.attached, ["0xslide1"]);
            compare(closeSpy.count, 2);

            recents.parkedWindows = [];
        }

        function test_screencopy_snapshot_only_and_detaches_before_close() {
            const fakeToplevels = {
                "0xaaa111": { id: "wl-aaa111" },
                "0xbbb222": { id: "wl-bbb222" }
            };
            recents.waylandToplevelLookup = function(win) {
                return win ? (fakeToplevels[win.address] || null) : null;
            };
            compare(recents.closeDispatchDelayMs, 45);

            _loadFixture([
                { address: "aaa111", appId: "foot", title: "Foot", workspaceId: 1, focused: true },
                { address: "bbb222", appId: "firefox", title: "Firefox", workspaceId: 1, focused: false }
            ]);

            const grid = _findByObjectName(recents, "recentsGrid");
            verify(grid !== null);
            compare(grid.count, 2);

            // (a) ScreencopyView is snapshot-only (live: false) with captureSource populated while active.
            const card0 = _findInGrid(grid, "recentsCard_0");
            const sc0 = _findInGrid(grid, "recentsScreencopy_0");
            const closeBtn0 = _findInGrid(grid, "recentsCloseBtn_0");
            verify(card0 !== null && sc0 !== null && closeBtn0 !== null);
            compare(sc0.live, false);
            compare(sc0.captureSource, fakeToplevels["0xaaa111"]);

            // (b) Clicking close immediately marks closing, clears captureSource, and defers closeToplevel.
            mouseClick(closeBtn0);
            compare(card0.isClosing, true);
            compare(sc0.captureSource, null);
            compare(sc0.visible, false);
            compare(card0.waylandSource, null);
            compare(_countCommands("closeToplevel"), 0);

            // (c) After closeDispatchDelayMs + 40ms, closeToplevel is dispatched with normalized address
            //     and stale _windowByAddress cache entry is dropped for the fast-exiting closing card.
            wait(recents.closeDispatchDelayMs + 40);
            compare(_countCommands("closeToplevel"), 1);
            const cmd1 = _lastCommand("closeToplevel");
            verify(cmd1 !== null);
            compare(cmd1.args.address, "0xaaa111");
            compare(card0.windowObj, null);

            wait(220);
            waitForItemPolished(recents);
            compare(grid.count, 1);

            // (d) Closing a card and immediately setting recents.active = false flushes queued closeToplevel.
            const cardLast = _findInGrid(grid, "recentsCard_0");
            const scLast = _findInGrid(grid, "recentsScreencopy_0");
            const closeBtnLast = _findInGrid(grid, "recentsCloseBtn_0");
            verify(cardLast !== null && scLast !== null && closeBtnLast !== null);
            compare(scLast.live, false);
            compare(scLast.captureSource, fakeToplevels["0xbbb222"]);

            mouseClick(closeBtnLast);
            compare(cardLast.isClosing, true);
            compare(scLast.captureSource, null);
            compare(_countCommands("closeToplevel"), 1);

            recents.active = false;
            compare(_countCommands("closeToplevel"), 2);
            const cmd2 = _lastCommand("closeToplevel");
            verify(cmd2 !== null);
            compare(cmd2.args.address, "0xbbb222");

            // Delayed timer must not double-dispatch an already flushed close request.
            wait(recents.closeDispatchDelayMs + 40);
            compare(_countCommands("closeToplevel"), 2);

            recents.waylandToplevelLookup = null;
        }
    }
}
