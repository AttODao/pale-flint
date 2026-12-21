import QtQuick
import QtTest
import "../../shell/core/SplitDividerModel.js" as SplitModel

TestCase {
    id: testCase
    name: "SplitDividerTests"

    function _readRelativeFile(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function test_constantsAndNearestPreset() {
        compare(SplitModel.SNAP_PRESETS, [0.33, 0.5, 0.67]);
        compare(SplitModel.DISMISS_LOW, 0.16);
        compare(SplitModel.DISMISS_HIGH, 0.84);
        compare(SplitModel.DIVIDER_THICKNESS, 48);
        compare(SplitModel.DIVIDER_VISUAL_THICKNESS, 12);
        compare(SplitModel.DIVIDER_MASK_LENGTH, 140);

        compare(SplitModel.nearestPreset(0.25), 0.33);
        compare(SplitModel.nearestPreset(0.41), 0.33);
        compare(SplitModel.nearestPreset(0.42), 0.5);
        compare(SplitModel.nearestPreset(0.58), 0.5);
        compare(SplitModel.nearestPreset(0.59), 0.67);
        compare(SplitModel.nearestPreset(0.80), 0.67);
        compare(SplitModel.nearestPreset(NaN), 0.33);

        // QVariantList-like array object (non-Array) must work cleanly without Array.isArray.
        const variantPresets = { length: 2, 0: 0.35, 1: 0.65 };
        verify(!Array.isArray(variantPresets));
        compare(SplitModel.nearestPreset(0.62, variantPresets), 0.65);
        compare(SplitModel.nearestPreset(0.40, variantPresets), 0.35);
    }

    function test_classifyDividerDrag() {
        const low = SplitModel.classifyDividerDrag(160, 1000);
        compare(low.action, "dismiss-primary");
        compare(low.ratio, 1.0);
        compare(low.previewZone, "maximize-secondary");

        const high = SplitModel.classifyDividerDrag(840, 1000);
        compare(high.action, "dismiss-secondary");
        compare(high.ratio, 1.0);
        compare(high.previewZone, "maximize-primary");

        const leftSnap = SplitModel.classifyDividerDrag(320, 1000);
        compare(leftSnap.action, "snap");
        compare(leftSnap.ratio, 0.33);
        compare(leftSnap.previewZone, "split-left");

        const midSnap = SplitModel.classifyDividerDrag(505, 1000);
        compare(midSnap.action, "snap");
        compare(midSnap.ratio, 0.5);
        compare(midSnap.previewZone, "split-left");

        const rightSnap = SplitModel.classifyDividerDrag(700, 1000);
        compare(rightSnap.action, "snap");
        compare(rightSnap.ratio, 0.67);
        compare(rightSnap.previewZone, "split-left");

        const customSnap = SplitModel.classifyDividerDrag(260, 1000, [0.25, 0.5, 0.75]);
        compare(customSnap.action, "snap");
        compare(customSnap.ratio, 0.25);

        const badSpan = SplitModel.classifyDividerDrag(500, 0);
        compare(badSpan.action, "dismiss-secondary");
    }

    function test_computeDividerGeometry() {
        const land = SplitModel.computeDividerGeometry(0.5, 1600, 1068, false, 28, 52);
        compare(land.x, 800 - 24);
        compare(land.y, 28);
        compare(land.width, 48);
        compare(land.height, 1068 - 28 - 52);
        compare(land.visualWidth, 12);
        compare(land.visualHeight, 1068 - 28 - 52);
        compare(land.maskX, 0);
        compare(land.maskWidth, 48);
        compare(land.maskHeight, 140);
        compare(land.maskY, Math.round((land.height - 140) / 2));
        compare(land.grabberWidth, 4);
        compare(land.grabberHeight, 40);

        const port = SplitModel.computeDividerGeometry(0.33, 1068, 1600, true, 28, 52);
        const usableH = 1600 - 28 - 52;
        compare(port.x, 0);
        compare(port.y, 28 + Math.round(usableH * 0.33) - 24);
        compare(port.width, 1068);
        compare(port.height, 48);
        compare(port.visualWidth, 1068);
        compare(port.visualHeight, 12);
        compare(port.maskY, 0);
        compare(port.maskWidth, 140);
        compare(port.maskHeight, 48);
        compare(port.maskX, Math.round((1068 - 140) / 2));
        compare(port.grabberWidth, 40);
        compare(port.grabberHeight, 4);

        const clampedLow = SplitModel.computeDividerGeometry(0.0, 1600, 1000, false, 0, 0);
        verify(clampedLow.x >= 0);
        const clampedHigh = SplitModel.computeDividerGeometry(1.0, 1600, 1000, false, 0, 0);
        compare(clampedHigh.x, 1600 - 48);
    }

    function test_splitDividerSurfaceInvariants() {
        const src = _readRelativeFile("../../shell/surfaces/SplitDivider.qml");
        verify(src.length > 0);
        verify(src.indexOf("pale-flint-split-divider") >= 0);
        verify(src.indexOf("mask: Region {") >= 0);
        verify(src.indexOf("dividerGrabMask") >= 0);
        verify(src.indexOf("splitDividerVisualBar") >= 0);
        verify(src.indexOf("tabletWindowService.isSplitPaired") >= 0);
        verify(src.indexOf("tabletWindowService.isSplitActiveOnCurrentWorkspace") >= 0);
        verify(src.indexOf("tabletWindowService.splitPresets") >= 0);
        verify(src.indexOf("SplitModel.SNAP_PRESETS") >= 0);
        verify(src.indexOf("DragHandler {") >= 0);
        verify(src.indexOf("TapHandler {") >= 0);
        verify(src.indexOf("swapSplit()") >= 0);
        verify(src.indexOf("setSplitRatio(") >= 0);
        verify(src.indexOf("svc.maximize(") >= 0);
        verify(src.indexOf("Theme.flintBase") >= 0);
        verify(src.indexOf("Theme.hairlineOuter") >= 0);
        verify(src.indexOf("Theme.sparkAmber") >= 0);
        verify(src.indexOf("Math.round(Math.min(width, height) / 2)") < 0);
        verify(src.indexOf("Array.isArray(") < 0);
    }
}
