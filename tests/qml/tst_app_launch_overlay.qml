import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/AppLaunchFeedbackModel.js" as Model
import "../../shell/surfaces"

Item {
    id: root
    width: 400
    height: 200

    AppLaunchOverlayContent {
        id: overlay
        anchors.centerIn: parent
        timeoutMs: 120
    }

    TestCase {
        name: "AppLaunchOverlayTests"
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

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet", theme: { reducedMotion: false } });
            overlay.timeoutMs = 120;
            overlay.dismiss();
            wait(10);
            waitForItemPolished(overlay);
        }

        function test_model_pure_transitions() {
            let st = Model.createInitialState();
            compare(st.active, false);
            compare(st.generation, 0);

            // Empty input leaves state unchanged
            const emptyNext = Model.startLaunch(st, { id: "  ", name: "" });
            compare(emptyNext.active, false);
            compare(emptyNext.generation, 0);

            st = Model.startLaunch(st, { id: "floorp", name: "Floorp", iconSource: "file:///icon.png", isAndroid: true });
            compare(st.active, true);
            compare(st.generation, 1);
            compare(st.appId, "floorp");
            compare(st.appName, "Floorp");
            compare(st.subtitle, "起動中...");
            compare(st.isAndroid, true);

            // Stale generation timeout does not dismiss
            const stale = Model.handleTimeout(st, 0);
            compare(stale.active, true);

            // Matching generation timeout dismisses
            const timedOut = Model.handleTimeout(st, 1);
            compare(timedOut.active, false);

            // String launch input + toplevelOpened dismissal
            st = Model.startLaunch(timedOut, "foot");
            compare(st.active, true);
            compare(st.generation, 2);
            compare(st.appName, "foot");

            st = Model.handleToplevelOpened(st, { address: "0x123" });
            compare(st.active, false);
        }

        function test_show_and_dismiss_on_toplevel_opened() {
            overlay.showLaunch({ id: "floorp", name: "Floorp Browser", iconSource: "", isAndroid: false });
            wait(10);
            compare(overlay.active, true);
            compare(overlay.appName, "Floorp Browser");
            compare(overlay.subtitle, "起動中...");

            const nameText = _findByObjectName(overlay, "appLaunchNameText");
            const subText = _findByObjectName(overlay, "appLaunchSubtitleText");
            const anim = _findByObjectName(overlay, "appLaunchProgressBar");
            verify(nameText !== null && subText !== null && anim !== null);
            compare(nameText.text, "Floorp Browser");
            compare(subText.text, "起動中...");

            overlay.handleToplevelOpened({ address: "0xabc", appId: "floorp" });
            compare(overlay.active, false);
        }

        function test_tap_dismisses_immediately() {
            overlay.showLaunch({ id: "gimp", name: "GIMP", iconSource: "", isAndroid: false });
            wait(10);
            compare(overlay.active, true);

            const pill = _findByObjectName(overlay, "appLaunchPill");
            verify(pill !== null);
            mouseClick(pill);
            wait(10);
            compare(overlay.active, false);
        }

        function test_safety_timeout_auto_dismisses() {
            overlay.timeoutMs = 80;
            overlay.showLaunch({ id: "slow-app", name: "Slow App", iconSource: "", isAndroid: false });
            compare(overlay.active, true);
            wait(180);
            compare(overlay.active, false);
        }

        function test_stale_timer_after_relaunch_does_not_dismiss() {
            overlay.timeoutMs = 100;
            overlay.showLaunch({ id: "app-one", name: "App One" });
            wait(60);
            overlay.showLaunch({ id: "app-two", name: "App Two" });
            wait(60);
            compare(overlay.active, true);
            compare(overlay.appId, "app-two");
            wait(100);
            compare(overlay.active, false);
        }
    }
}
