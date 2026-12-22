import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    DroidloomService {
        id: androidSvc
        suspended: true
    }

    AttosJobsService {
        id: jobsSvc
    }

    TestCase {
        name: "WavePf4Tests"

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function init() {
            Config.resetToDefaults();
        }

        function test_android_provider_waydroid_default_and_droidloom_compat() {
            // Default disabled -> provider defaults to waydroid.
            compare(androidSvc.enabled, false);
            compare(androidSvc.provider, "waydroid");
            compare(androidSvc.unitName, "waydroid-container.service");

            // Enabling generic tablet.android uses waydroid defaults.
            Config.loadConfigObject({
                tablet: {
                    android: {
                        enable: true,
                        provider: "waydroid"
                    }
                }
            });
            compare(androidSvc.enabled, true);
            compare(androidSvc.provider, "waydroid");
            compare(androidSvc.unitName, "waydroid-container.service");
            verify(androidSvc.isAndroidNotification({ desktopEntry: "waydroid.com.example.chat" }));
            compare(androidSvc.resolveAndroidPackage({ id: "waydroid.com.example.chat", isAndroid: true }), "com.example.chat");

            // Legacy tablet.droidloom.enabled = true keeps working cleanly.
            Config.loadConfigObject({
                tablet: {
                    android: { enable: false },
                    droidloom: {
                        enabled: true,
                        unitName: "droidloom.service"
                    }
                }
            });
            compare(androidSvc.enabled, true);
            compare(androidSvc.provider, "droidloom");
            compare(androidSvc.unitName, "droidloom.service");
            verify(androidSvc.isAndroidNotification({ desktopEntry: "droidloom-org.example.app" }));
            compare(androidSvc.resolveAndroidPackage({ id: "droidloom-org.example.app", isAndroid: true }), "org.example.app");
        }

        function test_attos_jobs_inhibitor_fallback_mode() {
            // With attosJobs disabled (default), generic systemd-inhibit fallback is active.
            compare(jobsSvc.enabled, false);
            compare(jobsSvc.inhibitorFallbackEnabled, true);
            compare(jobsSvc.source, "systemd-inhibit");

            jobsSvc.applyInhibitorsJson(JSON.stringify({
                type: "a(ssssuu)",
                data: [[
                    ["shutdown", "nix-build", "Active build", "delay", 1000, 999],
                    ["sleep", "mpv", "Video playback", "block", 1000, 1000]
                ]]
            }), '{"type":"b","data":false}', Date.now());
            verify(jobsSvc.usingInhibitors);
            compare(jobsSvc.count, 1);
            compare(jobsSvc.items[0].stoppable, false);
            compare(jobsSvc.preparingForShutdown, false);

            Config.loadConfigObject({
                integrations: {
                    inhibitors: { enabled: false },
                    attosJobs: { enabled: false }
                }
            });
            compare(jobsSvc.inhibitorFallbackEnabled, false);
            compare(jobsSvc.source, "none");

            const panelSrc = _readRelativeFile("../../shell/surfaces/AttosJobsPanel.qml");
            verify(panelSrc.indexOf("visible: !!(root.attosJobsService && root.attosJobsService.enabled)") >= 0,
                   "AttosJobsPanel.qml must hide attos-jobs-only controls in read-only inhibitor mode");
            verify(panelSrc.indexOf("stopAllBtn.visible ? (stopAllBtn.width + 18) : 14") >= 0);
        }

        function test_osk_buttons_and_session_keyboard_wiring() {
            const shellSrc = _readRelativeFile("../../shell/shell.qml");
            verify(shellSrc.indexOf("SessionTouchKeyboard {") >= 0);
            verify(shellSrc.indexOf("oskAutoSvc.requestOskCommand(action)") >= 0);
            verify(shellSrc.indexOf("onOskToggleRequested: ipcRouter.dispatch(\"osk\", \"toggle\", [])") >= 0);

            const navSrc = _readRelativeFile("../../shell/surfaces/NavBar.qml");
            verify(navSrc.indexOf("CompositorAdapter.oskCommand") < 0,
                   "NavBar.qml must route OSK toggle through oskToggleRequested signal");
            verify(navSrc.indexOf("root.oskToggleRequested()") >= 0);

            const freeformSrc = _readRelativeFile("../../shell/surfaces/FreeformHeader.qml");
            verify(freeformSrc.indexOf("CompositorAdapter.oskCommand") < 0,
                   "FreeformHeader.qml must route OSK toggle through oskToggleRequested signal");

            const appRegSrc = _readRelativeFile("../../shell/services/AppRegistry.qml");
            verify(appRegSrc.indexOf("waydroid.") >= 0);
            verify(appRegSrc.indexOf("waydroid") >= 0);
            verify(appRegSrc.indexOf("Array.isArray(") < 0);
        }
    }
}
