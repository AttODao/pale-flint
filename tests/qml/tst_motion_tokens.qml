import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/MotionTokens.js" as MotionTokens

TestCase {
    name: "MotionTokens"

    function init() {
        Config.resetToDefaults();
    }

    function test_resolve_motion_normal_and_reduced() {
        const normal = MotionTokens.resolveMotion(false);
        compare(normal.reduced, false);
        compare(normal.fastMs, 80);
        compare(normal.standardMs, 130);
        compare(normal.emphasizeMs, 180);
        compare(normal.snapFastMs, 80);
        compare(normal.panelTransitionMs, 130);
        compare(normal.sliderJumpMs, 90);
        compare(normal.elasticReboundMs, 320);
        compare(normal.flickDeceleration, 1800);
        compare(normal.flickMaxVelocity, 3600);

        const reduced = MotionTokens.resolveMotion(true);
        compare(reduced.reduced, true);
        compare(reduced.fastMs, 0);
        compare(reduced.standardMs, 0);
        compare(reduced.emphasizeMs, 0);
        compare(reduced.snapFastMs, 0);
        compare(reduced.panelTransitionMs, 0);
        compare(reduced.sliderJumpMs, 0);
        compare(reduced.elasticReboundMs, 0);
        compare(reduced.flickDeceleration, 1800);
        compare(reduced.flickMaxVelocity, 3600);
    }

    function test_theme_motion_bindings_react_to_config() {
        Config.loadConfigObject({
            theme: { reducedMotion: false }
        });
        compare(Theme.reducedMotion, false);
        compare(Theme.snapFastMs, 80);
        compare(Theme.panelTransitionMs, 130);
        compare(Theme.sliderJumpMs, 90);
        compare(Theme.motionFast, 80);
        compare(Theme.motionStandard, 130);
        compare(Theme.motionEmphasized, 180);
        compare(Theme.elasticReboundMs, 320);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);

        Config.setStateValue("theme.reducedMotion", true);
        compare(Theme.reducedMotion, true);
        compare(Theme.snapFastMs, 0);
        compare(Theme.panelTransitionMs, 0);
        compare(Theme.sliderJumpMs, 0);
        compare(Theme.motionFast, 0);
        compare(Theme.motionStandard, 0);
        compare(Theme.motionEmphasized, 0);
        compare(Theme.elasticReboundMs, 0);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);

        Config.setStateValue("theme.reducedMotion", false);
        compare(Theme.reducedMotion, false);
        compare(Theme.snapFastMs, 80);
        compare(Theme.panelTransitionMs, 130);
        compare(Theme.sliderJumpMs, 90);
        compare(Theme.motionFast, 80);
        compare(Theme.motionStandard, 130);
        compare(Theme.motionEmphasized, 180);
        compare(Theme.elasticReboundMs, 320);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);
    }
}
