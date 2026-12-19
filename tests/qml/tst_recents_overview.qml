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
            CompositorAdapter.impl.loadFixtureObject({
                monitors: [{ name: "DSI-1", width: 1280, height: 800, focused: true, activeWorkspaceId: 1 }],
                workspaces: [{ id: 1, name: "1", active: true }],
                toplevels: list
            });
            recents.active = false;
            wait(10);
            recents.active = true;
            closeSpy.clear();
            wait(20);
            waitForItemPolished(recents);
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet" });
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

            // 2. Swipe-up > 80px on last window closes it without focusing, and auto-closes overview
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
