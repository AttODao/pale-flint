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
        compare(normal.fastMs, 120);
        compare(normal.standardMs, 200);
        compare(normal.emphasizeMs, 280);
        compare(normal.elasticReboundMs, 320);
        compare(normal.flickDeceleration, 1800);
        compare(normal.flickMaxVelocity, 3600);

        const reduced = MotionTokens.resolveMotion(true);
        compare(reduced.reduced, true);
        compare(reduced.fastMs, 0);
        compare(reduced.standardMs, 0);
        compare(reduced.emphasizeMs, 0);
        compare(reduced.elasticReboundMs, 0);
        compare(reduced.flickDeceleration, 1800);
        compare(reduced.flickMaxVelocity, 3600);
    }

    function test_theme_motion_bindings_react_to_config() {
        Config.loadConfigObject({
            theme: { reducedMotion: false }
        });
        compare(Theme.reducedMotion, false);
        compare(Theme.motionFast, 120);
        compare(Theme.motionStandard, 200);
        compare(Theme.motionEmphasized, 280);
        compare(Theme.elasticReboundMs, 320);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);

        Config.setStateValue("theme.reducedMotion", true);
        compare(Theme.reducedMotion, true);
        compare(Theme.motionFast, 0);
        compare(Theme.motionStandard, 0);
        compare(Theme.motionEmphasized, 0);
        compare(Theme.elasticReboundMs, 0);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);

        Config.setStateValue("theme.reducedMotion", false);
        compare(Theme.reducedMotion, false);
        compare(Theme.motionFast, 120);
        compare(Theme.motionStandard, 200);
        compare(Theme.motionEmphasized, 280);
        compare(Theme.elasticReboundMs, 320);
        compare(Theme.flickDeceleration, 1800);
        compare(Theme.flickMaxVelocity, 3600);
    }
}
