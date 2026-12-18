import QtQuick
import QtTest
import "../../shell/core/ExtraDimModel.js" as ExtraDim
import "../../shell/core/PrivacyModel.js" as Privacy

TestCase {
    name: "ExtraDimPrivacy"

    function test_extra_dim_safety_cap_and_alpha() {
        compare(ExtraDim.MIN_INTENSITY, 0.10);
        compare(ExtraDim.MAX_INTENSITY, 0.75);
        compare(ExtraDim.DEFAULT_INTENSITY, 0.35);

        compare(ExtraDim.clampIntensity(0.0), 0.10);
        compare(ExtraDim.clampIntensity(-1.0), 0.10);
        compare(ExtraDim.clampIntensity(0.45), 0.45);
        // Safety cap: never black out the screen
        compare(ExtraDim.clampIntensity(0.75), 0.75);
        compare(ExtraDim.clampIntensity(0.95), 0.75);
        compare(ExtraDim.clampIntensity(2.0), 0.75);
        compare(ExtraDim.clampIntensity(NaN), 0.35);

        compare(ExtraDim.overlayAlpha(false, 0.60), 0.0);
        compare(ExtraDim.overlayAlpha(true, 0.60), 0.60);
        compare(ExtraDim.overlayAlpha(true, 0.99), 0.75);
        compare(ExtraDim.formatIntensityPercent(0.88), "75%");
    }

    function test_privacy_indicator_states_and_priority() {
        // Idle
        const idle = Privacy.evaluatePrivacy([], false);
        compare(idle.active, false);
        compare(idle.micActive, false);
        compare(idle.screenActive, false);
        compare(idle.dotColor, "");
        compare(idle.entries.length, 0);

        // Muted capture stream should not trigger indicator
        const mutedMic = Privacy.evaluatePrivacy([{ title: "Discord", muted: true }], false);
        compare(mutedMic.active, false);
        compare(mutedMic.dotColor, "");

        // Active mic -> amber
        const micOnly = Privacy.evaluatePrivacy([{ title: "Discord", muted: false }], false);
        compare(micOnly.active, true);
        compare(micOnly.micActive, true);
        compare(micOnly.screenActive, false);
        compare(micOnly.dotColor, Privacy.COLOR_MIC);
        compare(micOnly.entries.length, 1);
        compare(micOnly.entries[0].kind, "mic");
        compare(micOnly.entries[0].label, "Discord");

        // Active screen recording only -> red
        const screenOnly = Privacy.evaluatePrivacy([], true);
        compare(screenOnly.active, true);
        compare(screenOnly.micActive, false);
        compare(screenOnly.screenActive, true);
        compare(screenOnly.dotColor, Privacy.COLOR_SCREEN);
        compare(screenOnly.entries.length, 1);
        compare(screenOnly.entries[0].kind, "screen");

        // Both active -> red takes priority over amber, both listed
        const both = Privacy.evaluatePrivacy([{ title: "OBS Studio", muted: false }], true);
        compare(both.active, true);
        compare(both.micActive, true);
        compare(both.screenActive, true);
        compare(both.dotColor, Privacy.COLOR_SCREEN);
        compare(both.entries.length, 2);
        compare(both.entries[0].kind, "screen");
        compare(both.entries[1].kind, "mic");
    }
}
