import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ConfigOverrideModel.js" as Model

TestCase {
    id: tc
    name: "ConfigOverrides"

    property var changedKeys: []
    property int reloadCount: 0

    Connections {
        target: Config
        function onStateKeyChanged(key) {
            tc.changedKeys.push(key);
        }
        function onReloaded() {
            tc.reloadCount++;
        }
    }

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            theme: {
                preset: "architectural-mineral",
                fontScale: 1.0,
                reducedMotion: false
            },
            tablet: {
                autoRotate: true,
                muteHiddenApps: true
            },
            audio: {
                overdrive: false
            },
            launcher: {
                snippets: [{ name: "Nix Snippet", value: "nix" }]
            }
        });
        tc.changedKeys = [];
        tc.reloadCount = 0;
    }

    function test_get_path_and_deep_equal() {
        var obj = {
            a: { b: 42, c: null, d: [1, { x: "y" }] },
            u: undefined
        };
        var hit = Model.getPath(obj, "a.b");
        verify(hit.exists);
        compare(hit.value, 42);

        var hitNull = Model.getPath(obj, "a.c");
        verify(hitNull.exists);
        compare(hitNull.value, null);

        var miss = Model.getPath(obj, "a.missing");
        verify(!miss.exists);
        verify(!Model.getPath(obj, "u").exists);
        verify(!Model.getPath(obj, "").exists);
        verify(!Model.getPath(null, "a.b").exists);

        verify(Model.deepEqual(1, 1));
        verify(Model.deepEqual(NaN, NaN));
        verify(!Model.deepEqual(1, "1"));
        verify(Model.deepEqual([1, { a: 2, b: 3 }], [1, { b: 3, a: 2 }]));
        verify(!Model.deepEqual([1, 2], [1, 2, 3]));
        verify(Model.deepEqual({ a: 1, b: undefined }, { a: 1 }));
        verify(!Model.deepEqual({ a: 1 }, { a: 2 }));
        verify(!Model.deepEqual([], {}));
    }

    function test_has_override_nix_base_and_prune() {
        verify(!Config.hasStateOverride("theme.fontScale"));
        compare(Config.nixBaseValue("theme.fontScale"), 1.0);
        compare(Config.nixBaseValue("audio.overdrive"), false);
        compare(Config.settingOverrideCount, 0);

        // Setting equal to Nix base is NOT considered an override.
        Config.setStateValue("theme.fontScale", 1.0);
        verify(!Config.hasStateOverride("theme.fontScale"));
        verify(!Config.hasStateOverride("theme"));
        compare(Config.settingOverrideCount, 0);

        // Setting differing value creates override.
        Config.setStateValue("theme.fontScale", 1.2);
        verify(Config.hasStateOverride("theme.fontScale"));
        verify(Config.hasStateOverride("theme"));
        compare(Config.nixBaseValue("theme.fontScale"), 1.0);
        compare(Config.theme.fontScale, 1.2);
        compare(Config.settingOverrideCount, 1);

        // Mutating returned nixBaseValue clone must not mutate configData.
        var snips = Config.nixBaseValue("launcher.snippets");
        snips.push({ name: "Mutated", value: "bad" });
        compare(Config.nixBaseValue("launcher.snippets").length, 1);

        // Clearing absent key is a no-op.
        tc.changedKeys = [];
        tc.reloadCount = 0;
        verify(!Config.clearStateValue("theme.nonexistent"));
        compare(tc.changedKeys.length, 0);
        compare(tc.reloadCount, 0);

        // Clearing last child prunes empty parent object.
        tc.changedKeys = [];
        tc.reloadCount = 0;
        verify(Config.clearStateValue("theme.fontScale"));
        verify(!Config.hasStateOverride("theme.fontScale"));
        compare(Config.stateData.theme, undefined);
        compare(Config.theme.fontScale, 1.0);
        compare(Config.settingOverrideCount, 0);
        compare(tc.changedKeys.length, 1);
        compare(tc.changedKeys[0], "theme.fontScale");
        compare(tc.reloadCount, 1);
    }

    function test_legacy_rotation_locked_normalization() {
        // Inject raw legacy stateData.tablet.rotationLocked without reloading.
        Config.stateData = { tablet: { rotationLocked: true } };
        verify(Config.hasStateOverride("tablet.autoRotate"));
        verify(Config.hasStateOverride("tablet.rotationLocked"));
        compare(Config.nixBaseValue("tablet.autoRotate"), true);
        compare(Config.nixBaseValue("tablet.rotationLocked"), false);
        compare(Config.settingOverrideCount, 1);

        var overrides = Config.listSettingOverrides();
        compare(overrides.length, 1);
        compare(overrides[0].key, "tablet.autoRotate");
        compare(overrides[0].value, false);
        compare(overrides[0].nixValue, true);

        // Clearing via legacy key removes both autoRotate and rotationLocked and prunes empty tablet.
        tc.changedKeys = [];
        verify(Config.clearStateValue("tablet.rotationLocked"));
        compare(Config.stateData.tablet, undefined);
        compare(Config.settingOverrideCount, 0);
        compare(tc.changedKeys[0], "tablet.autoRotate");

        // Clearing via canonical key also cleans legacy rotationLocked if present.
        Config.stateData = { tablet: { rotationLocked: true } };
        verify(Config.clearStateValue("tablet.autoRotate"));
        compare(Config.stateData.tablet, undefined);
    }

    function test_clear_prefix_and_empty_parent_pruning() {
        Config.setStateValue("theme.fontScale", 1.1);
        Config.setStateValue("theme.reducedMotion", true);
        Config.setStateValue("audio.overdrive", true);
        compare(Config.settingOverrideCount, 3);

        tc.changedKeys = [];
        verify(Config.clearStatePrefix("theme"));
        compare(Config.stateData.theme, undefined);
        verify(Config.hasStateOverride("audio.overdrive"));
        compare(Config.settingOverrideCount, 1);
        compare(tc.changedKeys[0], "theme");

        // Exact leaf prefix also works and rejects blank prefix.
        verify(!Config.clearStatePrefix("   "));
        verify(Config.clearStatePrefix("audio.overdrive"));
        compare(Config.stateData.audio, undefined);
        compare(Config.settingOverrideCount, 0);
    }

    function test_list_and_clear_all_preserves_non_setting_runtime_state() {
        Config.setStateValue("theme.fontScale", 1.15);
        Config.setStateValue("audio.overdrive", true);
        Config.setStateValue("launcher.snippets", [{ name: "Custom", value: "x" }]);
        Config.setStateValue("launcher.usage", { footclient: 7, floorp: 3 });
        Config.setStateValue("launcher.recentApps", ["footclient", "floorp"]);
        Config.setStateValue("launcher.history", ["nix"]);
        Config.setStateValue("quickNotes", { draft: "hello" });
        Config.setStateValue("clipboard.pinnedIds", ["clip-1", "clip-2"]);
        Config.setStateValue("dock.pinned", ["footclient", "floorp"]);
        Config.setStateValue("home.pageOrder", ["main", "tools"]);
        Config.setStateValue("windowState", { lastMode: "split" });
        Config.setStateValue("runtime", { tipDismissed: true });

        // Only setting overrides appear, sorted alphabetically (dead home.pageOrder is no longer exempted,
        // while dock.pinned IS preserved as user dock state and never reported against undefined).
        var list = Config.listSettingOverrides();
        compare(list.length, 4);
        compare(Config.settingOverrideCount, 4);
        compare(list[0].key, "audio.overdrive");
        compare(list[0].value, true);
        compare(list[0].nixValue, false);
        compare(list[1].key, "home.pageOrder");
        compare(list[2].key, "launcher.snippets");
        compare(list[3].key, "theme.fontScale");
        compare(list[3].value, 1.15);
        compare(list[3].nixValue, 1.0);

        tc.changedKeys = [];
        tc.reloadCount = 0;
        verify(Config.clearAllSettingOverrides());
        compare(Config.settingOverrideCount, 0);
        compare(Config.listSettingOverrides().length, 0);
        compare(tc.changedKeys[0], "*");
        compare(tc.reloadCount, 1);

        // Overridden setting parents pruned; merged values reverted to Nix base.
        compare(Config.stateData.theme, undefined);
        compare(Config.stateData.audio, undefined);
        compare(Config.stateData.launcher.snippets, undefined);
        compare(Config.theme.fontScale, 1.0);
        compare(Config.audio.overdrive, false);
        compare(Config.launcher.snippets.length, 1);
        compare(Config.launcher.snippets[0].name, "Nix Snippet");

        // All non-setting runtime state keys preserved verbatim.
        compare(Config.stateData.launcher.usage.footclient, 7);
        compare(Config.stateData.launcher.usage.floorp, 3);
        compare(Config.stateData.launcher.recentApps, ["footclient", "floorp"]);
        compare(Config.stateData.launcher.history, ["nix"]);
        compare(Config.stateData.quickNotes.draft, "hello");
        compare(Config.stateData.clipboard.pinnedIds, ["clip-1", "clip-2"]);
        compare(Config.stateData.dock.pinned, ["footclient", "floorp"]);
        compare(Config.stateData.home, undefined);
        compare(Config.stateData.windowState.lastMode, "split");
        compare(Config.stateData.runtime.tipDismissed, true);

        // Repeating clearAllSettingOverrides is a no-op returning false.
        verify(!Config.clearAllSettingOverrides());
    }

    function test_dock_pinned_override_compares_against_pinnedApps() {
        Config.loadConfigObject({
            dock: { pinnedApps: ["footclient", "floorp"] }
        });
        compare(Config.nixBaseValue("dock.pinned"), ["footclient", "floorp"]);
        verify(!Config.hasStateOverride("dock.pinned"));

        // Matching runtime pin list is not reported as an override.
        Config.setStateValue("dock.pinned", ["footclient", "floorp"]);
        verify(!Config.hasStateOverride("dock.pinned"));
        compare(Config.listSettingOverrides().length, 0);

        // Divergent runtime pin list is detected by explicit per-key check, yet preserved on clearAll.
        Config.setStateValue("dock.pinned", ["footclient", "yazi"]);
        verify(Config.hasStateOverride("dock.pinned"));
        compare(Config.listSettingOverrides().length, 0);
        verify(!Config.clearAllSettingOverrides());
        compare(Config.stateData.dock.pinned, ["footclient", "yazi"]);

        // Explicit reset clears runtime dock.pinned back to Nix baseline.
        verify(Config.clearStateValue("dock.pinned"));
        compare(Config.stateData.dock, undefined);
        verify(!Config.hasStateOverride("dock.pinned"));
    }

    function test_empty_parent_object_ignored_and_pruned() {
        var cleaned = Model.clearAllSettingOverrides({
            theme: {},
            audio: { nested: {} },
            quickNotes: "keep"
        });
        compare(cleaned.theme, undefined);
        compare(cleaned.audio, undefined);
        compare(cleaned.quickNotes, "keep");
        compare(Model.listSettingOverrides({}, { theme: {} }).length, 0);
        verify(!Model.hasStateOverride({}, { theme: {} }, "theme"));
    }

    function test_model_file_invariants_and_audio_service_contract() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/core/ConfigOverrideModel.js"), false);
        xhr.send();
        var modelSrc = (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        verify(modelSrc.length > 0);
        verify(modelSrc.indexOf("Array.isArray(") < 0);
        verify(modelSrc.indexOf("import Quickshell") < 0);

        var qmldirXhr = new XMLHttpRequest();
        qmldirXhr.open("GET", Qt.resolvedUrl("../../shell/core/qmldir"), false);
        qmldirXhr.send();
        var qmldirSrc = (qmldirXhr.status === 0 || qmldirXhr.status === 200) ? String(qmldirXhr.responseText || "") : "";
        verify(qmldirSrc.indexOf("ConfigOverrideModel 1.0 ConfigOverrideModel.js") >= 0);

        var audioXhr = new XMLHttpRequest();
        audioXhr.open("GET", Qt.resolvedUrl("../../shell/services/AudioService.qml"), false);
        audioXhr.send();
        var audioSrc = (audioXhr.status === 0 || audioXhr.status === 200) ? String(audioXhr.responseText || "") : "";
        verify(audioSrc.indexOf("readonly property real maxVolume:") >= 0);
        verify(audioSrc.indexOf("readonly property var sources:") >= 0);
        verify(audioSrc.indexOf("readonly property string sourceName:") >= 0);
        verify(audioSrc.indexOf("function setDefaultSource(node)") >= 0);
        verify(audioSrc.indexOf("function setSourceVolume(") >= 0);
    }
}
