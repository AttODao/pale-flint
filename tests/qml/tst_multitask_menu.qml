import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/MultitaskMenuModel.js" as MultitaskModel

TestCase {
    id: testCase
    name: "MultitaskMenuTests"

    function _readRelativeFile(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function init() {
        Config.resetToDefaults();
    }

    function test_resolveWindowModePrecedence() {
        compare(MultitaskModel.resolveWindowMode(null, false, false), "fullscreen");
        compare(MultitaskModel.resolveWindowMode({ floating: false }, false, false), "fullscreen");
        compare(MultitaskModel.resolveWindowMode({ floating: true }, false, false), "freeform");
        compare(MultitaskModel.resolveWindowMode({ lastIpcObject: { floating: true } }, false, false), "freeform");
        compare(MultitaskModel.resolveWindowMode({ floating: true }, true, false), "split");
        compare(MultitaskModel.resolveWindowMode({ floating: true }, true, true), "slideover");
    }

    function test_computePillTopMarginAvoidsSlimStatusBar() {
        compare(MultitaskModel.computePillTopMargin(true, true, 28, true), 32);
        compare(MultitaskModel.computePillTopMargin(true, true, 40, true), 44);
        compare(MultitaskModel.computePillTopMargin(true, false, 28, true), 6);
        compare(MultitaskModel.computePillTopMargin(true, true, 28, false), 6);
        compare(MultitaskModel.computePillTopMargin(false, false, 40, true), 6);
    }

    function test_buildActionsPerModeAndSlideOverToggle() {
        function idsOf(list) {
            const out = [];
            for (let i = 0; i < list.length; i++) out.push(list[i].id);
            return out;
        }

        const fullActions = MultitaskModel.buildActions("fullscreen", true);
        compare(idsOf(fullActions), ["fullscreen", "split", "slideover", "freeform", "close"]);
        compare(fullActions[0].active, true);
        compare(fullActions[0].variant, "accent");
        compare(fullActions[4].variant, "danger");

        const splitActions = MultitaskModel.buildActions("split", true);
        compare(idsOf(splitActions), ["fullscreen", "split", "slideover", "freeform", "swap", "ratio", "close"]);
        compare(splitActions[1].active, true);
        compare(splitActions[1].variant, "accent");

        const freeformActions = MultitaskModel.buildActions("freeform", true);
        compare(idsOf(freeformActions), ["fullscreen", "split", "slideover", "freeform", "corner", "stash", "close"]);
        compare(freeformActions[3].active, true);

        const slideActions = MultitaskModel.buildActions("slideover", true);
        compare(idsOf(slideActions), ["fullscreen", "split", "slideover", "freeform", "close"]);
        compare(slideActions[2].active, true);

        const noSlideActions = MultitaskModel.buildActions("fullscreen", false);
        compare(idsOf(noSlideActions), ["fullscreen", "split", "freeform", "close"]);
    }

    function test_legacyFreeformHeaderDefaultAndSurfaceGuards() {
        compare(Config.tablet.legacyFreeformHeader, false);

        const freeformSrc = _readRelativeFile("../../shell/surfaces/FreeformHeader.qml");
        verify(freeformSrc.length > 0);
        verify(freeformSrc.indexOf("Config.tablet.legacyFreeformHeader === true") >= 0);

        const menuSrc = _readRelativeFile("../../shell/surfaces/MultitaskMenu.qml");
        verify(menuSrc.length > 0);
        verify(menuSrc.indexOf("pale-flint-multitask-pill") >= 0);
        verify(menuSrc.indexOf("pale-flint-multitask-menu") >= 0);
        verify(menuSrc.indexOf("OverlayPanelWindow {") >= 0);
        verify(menuSrc.indexOf("implicitWidth: 64") >= 0);
        verify(menuSrc.indexOf("implicitHeight: 30") >= 0);
        verify(menuSrc.indexOf("Math.max(48, Profile.minTouchTarget)") >= 0);
        verify(menuSrc.indexOf("Array.isArray(") < 0);
        verify(menuSrc.indexOf("Profile.isTablet") >= 0);
        verify(menuSrc.indexOf("!gameModeActive") >= 0);
        verify(menuSrc.indexOf("!anyShadeOpen") >= 0);
    }
}
