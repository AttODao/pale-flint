// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/FileIO.js" as FileIO
import "../../shell/core/AppLaunchModel.js" as AppLaunchModel

TestCase {
    name: "ConfigDiagnosticsAndFontconfigTests"

    function init() {
        Config.stateWriter = null;
        Config.resetToDefaults();
    }

    function cleanup() {
        Config.stateWriter = null;
        Config.resetToDefaults();
    }

    function test_readJsonResultDistinguishesMissingValidAndMalformed() {
        const missingUrl = Qt.resolvedUrl("../fixtures/definitely-missing-config.json");
        const missingRes = FileIO.readJsonResult(missingUrl);
        compare(missingRes.ok, true);
        compare(missingRes.exists, false);
        compare(missingRes.data, null);
        compare(missingRes.error, "");

        const validUrl = Qt.resolvedUrl("../fixtures/default-fixture.json");
        const validRes = FileIO.readJsonResult(validUrl);
        compare(validRes.ok, true);
        compare(validRes.exists, true);
        verify(validRes.data !== null && typeof validRes.data === "object");
        compare(validRes.error, "");

        const badUrl = Qt.resolvedUrl("../fixtures/malformed-json.txt");
        const badRes = FileIO.readJsonResult(badUrl);
        compare(badRes.ok, false);
        compare(badRes.exists, true);
        compare(badRes.data, null);
        verify(badRes.error.length > 0);
        // Legacy readJson still returns null on error
        compare(FileIO.readJson(badUrl), null);
    }

    function test_configReloadSurfacesMalformedJsonAndClearsOnMissing() {
        const badUrl = Qt.resolvedUrl("../fixtures/malformed-json.txt");
        Config.configurePaths(badUrl, "");
        verify(Config.configParseError.length > 0);
        verify(Config.configParseError.indexOf("Failed to parse") === 0);
        // Falls back cleanly to defaults
        compare(Config.profile, "desktop");
        compare(Theme.preset, "architectural-mineral");

        // Missing file clears parse error (missing != malformed)
        const missingUrl = Qt.resolvedUrl("../fixtures/definitely-missing-config.json");
        Config.configurePaths(missingUrl, "");
        compare(Config.configParseError, "");
    }

    function test_themePaletteFallbackAlias() {
        Config.loadConfigObject({
            theme: { palette: "everforest" }
        });
        compare(Config.theme.preset, "everforest");
        compare(Theme.preset, "everforest");

        // Explicit preset takes precedence over palette alias
        Config.loadConfigObject({
            theme: { preset: "monochrome", palette: "everforest" }
        });
        compare(Config.theme.preset, "monochrome");
        compare(Theme.preset, "monochrome");

        // Empty preset still falls back to palette
        Config.loadConfigObject({
            theme: { preset: "", palette: "everforest" }
        });
        compare(Config.theme.preset, "everforest");
        compare(Theme.preset, "everforest");

        // Neither set defaults to architectural-mineral
        Config.loadConfigObject({});
        compare(Theme.preset, "architectural-mineral");
    }

    function test_cleanFontconfigEnvArgsAndShellWrap() {
        // Saved + originally unset -> unsets FONTCONFIG_FILE and helper vars
        const unsetArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
            saved: "1",
            origUnset: "1",
            origFontconfig: "",
            currentFontconfig: "/nix/store/abc-pale-flint/share/pale-flint/fonts.conf"
        });
        compare(unsetArgs, [
            "env",
            "-u", "FONTCONFIG_FILE",
            "-u", "PALE_FLINT_FONTCONFIG_SAVED",
            "-u", "PALE_FLINT_ORIG_FONTCONFIG_UNSET",
            "-u", "PALE_FLINT_ORIG_FONTCONFIG_FILE"
        ]);

        // Saved + different original -> restores original FONTCONFIG_FILE
        const restoreArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
            saved: "1",
            origUnset: "",
            origFontconfig: "/etc/fonts/fonts.conf",
            currentFontconfig: "/nix/store/abc-pale-flint/share/pale-flint/fonts.conf"
        });
        compare(restoreArgs[0], "env");
        compare(restoreArgs[1], "FONTCONFIG_FILE=/etc/fonts/fonts.conf");

        // Saved + identical original -> no wrapping needed
        const sameArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
            saved: "1",
            origUnset: "",
            origFontconfig: "/etc/fonts/fonts.conf",
            currentFontconfig: "/etc/fonts/fonts.conf"
        });
        compare(sameArgs, []);

        // Unsaved but current path is pale-flint private fonts.conf -> unsets FONTCONFIG_FILE
        const privArgs = AppLaunchModel.buildCleanFontconfigEnvArgs({
            saved: "",
            origUnset: "",
            origFontconfig: "",
            currentFontconfig: "/nix/store/xyz/share/pale-flint/fonts.conf"
        });
        compare(privArgs, ["env", "-u", "FONTCONFIG_FILE"]);

        // Clean shell command wrap quotes compound commands and apostrophes
        const wrapped = AppLaunchModel.wrapShellCommandWithCleanFontconfig("echo 'hi' && app", {
            saved: "1",
            origUnset: "1",
            origFontconfig: "",
            currentFontconfig: "/nix/store/abc-pale-flint/share/pale-flint/fonts.conf"
        });
        verify(wrapped.indexOf("'-u' 'FONTCONFIG_FILE'") >= 0);
        verify(wrapped.indexOf("sh -c 'echo '\\''hi'\\'' && app'") >= 0);

        // No cleanup needed leaves command verbatim
        compare(AppLaunchModel.wrapShellCommandWithCleanFontconfig("foot", {
            saved: "",
            origUnset: "",
            origFontconfig: "",
            currentFontconfig: "/etc/fonts/fonts.conf"
        }), "foot");
    }

    function test_stateWriterRoutesAtomicPayloadsAndTracksDirty() {
        const calls = [];
        let savedSignals = 0;
        const onSaved = function() { savedSignals++; };
        Config.stateSaved.connect(onSaved);

        try {
            Config.statePath = "/tmp/nonexistent-pf-state/state.json";
            Config.stateWriter = function(path, payload) {
                calls.push({ path: path, payload: payload });
                return true;
            };

            compare(Config._saveStateTimer.interval, 80);
            compare(Config._stateDirty, false);

            Config.setStateValue("tablet.display.refreshRate", 120);
            verify(Config._stateDirty);
            verify(Config._saveStateTimer.running);

            Config.saveStateNow();
            compare(Config._stateDirty, false);
            compare(Config._saveStateTimer.running, false);
            compare(calls.length, 1);
            compare(calls[0].path, "/tmp/nonexistent-pf-state/state.json");
            verify(calls[0].payload.slice(-1) === "\n");
            const parsed = JSON.parse(calls[0].payload);
            compare(parsed.tablet.display.refreshRate, 120);
            compare(savedSignals, 1);

            // Returning false from stateWriter suppresses stateSaved.
            Config.stateWriter = function() { return false; };
            Config.setStateValue("tablet.power.powerProfile", "saver");
            Config.saveStateNow();
            compare(Config._stateDirty, false);
            compare(savedSignals, 1);
        } finally {
            Config.stateSaved.disconnect(onSaved);
        }
    }

    function test_malformedStateSetsErrorWithoutAutoOverwrite() {
        const calls = [];
        Config.stateWriter = function(path, payload) {
            calls.push({ path: path, payload: payload });
            return true;
        };

        const badUrl = Qt.resolvedUrl("../fixtures/malformed-json.txt");
        Config.configurePaths("", badUrl);
        verify(Config.stateParseError.length > 0);
        verify(Config.stateParseError.indexOf("Failed to parse") === 0);
        compare(calls.length, 0);
        compare(Config._stateDirty, false);

        const missingUrl = Qt.resolvedUrl("../fixtures/definitely-missing-state.json");
        Config.configurePaths("", missingUrl);
        compare(Config.stateParseError, "");
        compare(calls.length, 0);
    }

    function test_stateOverridesSurviveConfigReload() {
        Config.loadConfigObject({
            tablet: {
                display: { refreshRate: 60 },
                power: { powerProfile: "balanced" }
            }
        });
        Config.setStateValue("tablet.display.refreshRate", 120);
        Config.setStateValue("tablet.power.powerProfile", "saver");

        // Simulate a Nix config update changing base values.
        Config.loadConfigObject({
            tablet: {
                display: { refreshRate: 90 },
                power: { powerProfile: "performance" }
            }
        });
        compare(Config.tablet.display.refreshRate, 120);
        compare(Config.nixBaseValue("tablet.display.refreshRate"), 90);
        verify(Config.hasStateOverride("tablet.display.refreshRate"));

        compare(Config.tablet.power.powerProfile, "saver");
        compare(Config.nixBaseValue("tablet.power.powerProfile"), "performance");
        verify(Config.hasStateOverride("tablet.power.powerProfile"));
    }

    function test_configAndShellAtomicWriterContract() {
        const readRel = function(relPath) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(relPath), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        };

        const cfgSrc = readRel("../../shell/core/Config.qml");
        verify(cfgSrc.length > 0);
        verify(cfgSrc.indexOf("import Quickshell") < 0, "Config.qml must stay free of Quickshell imports");
        verify(cfgSrc.indexOf("property var stateWriter: null") >= 0);
        verify(cfgSrc.indexOf("Component.onDestruction:") >= 0);

        const shellSrc = readRel("../../shell/shell.qml");
        verify(shellSrc.length > 0);
        const writerIdx = shellSrc.indexOf("Config.stateWriter =");
        const configureIdx = shellSrc.indexOf("Config.configurePaths(");
        verify(writerIdx >= 0 && configureIdx > writerIdx, "shell.qml must wire Config.stateWriter before Config.configurePaths");
        verify(shellSrc.indexOf("mkdir -p") >= 0);
        verify(shellSrc.indexOf("mktemp") >= 0);
        verify(shellSrc.indexOf("chmod 600") >= 0);
        verify(shellSrc.indexOf("mv -f") >= 0);
        verify(shellSrc.indexOf("_hasPendingStateWrite") >= 0);
        verify(shellSrc.indexOf("Component.onDestruction:") >= 0);
    }
}
