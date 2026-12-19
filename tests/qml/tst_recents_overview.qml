import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/compositor"
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 800

    RecentsOverviewContent {
        id: recents
        anchors.fill: parent
        active: true
        windows: CompositorAdapter.toplevels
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

        function _findInListView(carousel, name) {
            if (!carousel) return null;
            const item = carousel.contentItem;
            return _findByObjectName(item, name);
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
            wait(10);
            recents.active = true;
            closeSpy.clear();
            homeSpy.clear();
            wait(20);
            waitForItemPolished(recents);
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet", theme: { reducedMotion: false } });
            Profile.hardwareInputAttached = false;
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

            const carousel = _findByObjectName(recents, "recentsCarousel");
            verify(carousel !== null);

            // 1. Close button closes first window with normalized 0x address; overview stays open
            const closeBtn0 = _findInListView(carousel, "recentsCloseBtn_0");
            verify(closeBtn0 !== null, "Expected recentsCloseBtn_0");
            mouseClick(closeBtn0);
            wait(20);

            const closeCmd1 = _lastCommand("closeToplevel");
            verify(closeCmd1 !== null);
            compare(closeCmd1.args.address, "0x5583a2b4c0");
            compare(recents.windows.length, 1);
            compare(closeSpy.count, 0);
            compare(homeSpy.count, 0);

            // 2. Swipe-up > 80px on last window closes it without focusing, and auto-closes + returns Home
            waitForItemPolished(recents);
            const preview0 = _findInListView(carousel, "recentsPreview_0");
            verify(preview0 !== null, "Expected recentsPreview_0 for remaining window");
            const focusBefore = _countCommands("focusToplevel");

            mouseDrag(preview0, preview0.width / 2, preview0.height * 0.75, 0, -140);
            wait(30);

            const closeCmd2 = _lastCommand("closeToplevel");
            verify(closeCmd2 !== null);
            compare(closeCmd2.args.address, "0x5583a2b4c1");
            compare(_countCommands("focusToplevel"), focusBefore, "Swipe-up must not trigger focusToplevel");
            compare(recents.windows.length, 0);
            compare(closeSpy.count, 1);
            compare(homeSpy.count, 1);
        }

        function test_optimistic_closing_animation_and_slow_app_home_return() {
            CompositorAdapter.selectBackend("mock");
            const slowList = [
                { address: "0xaaa111", appId: "floorp", title: "Floorp", workspaceId: 1, focused: true },
                { address: "0xbbb222", appId: "foot", title: "Foot", workspaceId: 1, focused: false }
            ];
            recents.windows = slowList;
            recents.active = false;
            wait(10);
            recents.active = true;
            closeSpy.clear();
            homeSpy.clear();
            wait(20);
            waitForItemPolished(recents);

            const carousel = _findByObjectName(recents, "recentsCarousel");
            const card0 = _findInListView(carousel, "recentsCard_0");
            const surface0 = _findInListView(carousel, "recentsCardSurface_0");
            const closeBtn0 = _findInListView(carousel, "recentsCloseBtn_0");
            verify(card0 !== null && surface0 !== null && closeBtn0 !== null);

            // Closing first window marks it optimistically while slow app is still in windows[]
            mouseClick(closeBtn0);
            compare(recents.isAddressClosing("0xaaa111"), true);
            compare(card0.isClosing, true);
            compare(surface0.enabled, false);
            compare(recents.remainingWindowCount(), 1);
            compare(closeSpy.count, 0);
            compare(homeSpy.count, 0);

            // Let 200ms OutCubic dismiss animation settle
            wait(260);
            compare(Math.round(surface0.y), -220);
            verify(Math.abs(surface0.scale - 0.92) < 0.01);
            verify(surface0.opacity < 0.02);

            // Closing last non-closing window triggers homeReturnRequested + closeRequested immediately
            const closeBtn1 = _findInListView(carousel, "recentsCloseBtn_1");
            verify(closeBtn1 !== null);
            mouseClick(closeBtn1);
            compare(recents.isAddressClosing("0xbbb222"), true);
            compare(recents.remainingWindowCount(), 0);
            compare(homeSpy.count, 1);
            compare(closeSpy.count, 1);

            // Subsequent windows update to empty list must NOT double-emit close/home
            recents.windows = [];
            wait(20);
            compare(homeSpy.count, 1);
            compare(closeSpy.count, 1);
            compare(recents.isAddressClosing("0xaaa111"), false);
            compare(recents.isAddressClosing("0xbbb222"), false);
        }

        function test_reduced_motion_instant_dismiss_and_prune() {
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

            const carousel = _findByObjectName(recents, "recentsCarousel");
            const surface0 = _findInListView(carousel, "recentsCardSurface_0");
            const closeBtn0 = _findInListView(carousel, "recentsCloseBtn_0");
            verify(surface0 !== null && closeBtn0 !== null);

            mouseClick(closeBtn0);
            wait(10);
            compare(Math.round(surface0.y), -220);
            verify(Math.abs(surface0.scale - 0.92) < 0.01);
            verify(surface0.opacity < 0.02);

            // Pruning removes closed address when windows list drops it
            recents.windows = [
                { address: "0x222", appId: "app2", title: "App 2", workspaceId: 1, focused: true }
            ];
            wait(10);
            compare(recents.isAddressClosing("0x111"), false);

            // Reopening resets any lingering closing map
            recents._closingAddresses = ({ "0x222": true });
            recents.active = false;
            recents.active = true;
            compare(recents.isAddressClosing("0x222"), false);
        }

        function test_short_drag_resets_without_close_or_focus() {
            _loadFixture([
                { address: "0x5583a2b4c0", appId: "foot", title: "Foot", workspaceId: 1, focused: true }
            ]);

            const carousel = _findByObjectName(recents, "recentsCarousel");
            const card0 = _findInListView(carousel, "recentsCard_0");
            const preview0 = _findInListView(carousel, "recentsPreview_0");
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

            const carousel = _findByObjectName(recents, "recentsCarousel");
            const preview0 = _findInListView(carousel, "recentsPreview_0");
            verify(preview0 !== null);

            mouseClick(preview0);
            wait(20);

            const focusCmd = _lastCommand("focusToplevel");
            verify(focusCmd !== null);
            compare(focusCmd.args.address, "0x5583a2b4c0");
            compare(closeSpy.count, 1);
        }
    }
}
