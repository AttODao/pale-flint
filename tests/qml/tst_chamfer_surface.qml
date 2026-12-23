// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 320
    height: 200

    ChamferSurface {
        id: plate
        x: 16
        y: 16
        width: 200
        height: 80
        chamferTL: true
        chamferTR: true
        chamferBL: true
        chamferBR: true
        chamferSize: 10
        borderWidth: 1
        insetHairline: false
        topSparkActive: false
        cornerNotch: false
        cornerNotchSize: -1
        openBottom: false
        topGapStart: -1
        topGapEnd: -1
    }

    TestCase {
        name: "ChamferSurfaceTests"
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
            plate.width = 200;
            plate.height = 80;
            plate.chamferTL = true;
            plate.chamferTR = true;
            plate.chamferBL = true;
            plate.chamferBR = true;
            plate.chamferSize = 10;
            plate.borderWidth = 1;
            plate.insetHairline = false;
            plate.topSparkActive = false;
            plate.cornerNotch = false;
            plate.cornerNotchSize = -1;
            plate.openBottom = false;
            plate.topGapStart = -1;
            plate.topGapEnd = -1;
            wait(10);
            waitForItemPolished(root);
        }

        function test_shaderEffectActiveWithQsbAndNoFallback() {
            verify(plate.usingShader, "ChamferSurface should render using compiled chamfer.frag.qsb");
            const shader = _findByObjectName(plate, "chamferSurfaceShape");
            verify(shader !== null, "ShaderEffect chamferSurfaceShape must exist");
            verify(shader.visible, "ShaderEffect must be visible");
            verify(String(shader.fragmentShader).indexOf("chamfer.frag.qsb") >= 0,
                   "ShaderEffect must bind shaders/chamfer.frag.qsb");

            const fallbackLoader = _findByObjectName(plate, "chamferFallbackLoader");
            verify(fallbackLoader !== null, "Fallback loader must exist");
            compare(fallbackLoader.active, false, "Fallback Shape must stay inactive when shader is loaded");
            compare(fallbackLoader.item, null, "Fallback Shape must not be instantiated when shader is loaded");
        }

        function test_cornersNotchOpenBottomAndTopGapUniforms() {
            const shader = _findByObjectName(plate, "chamferSurfaceShape");
            verify(shader !== null);

            compare(shader.uSize.x, 200);
            compare(shader.uSize.y, 80);
            compare(shader.uSize.z, 10);
            compare(shader.uSize.w, 1);
            compare(shader.uCorners.x, 1.0);
            compare(shader.uCorners.y, 1.0);
            compare(shader.uCorners.z, 1.0);
            compare(shader.uCorners.w, 1.0);

            // Per-corner toggles
            plate.chamferTL = false;
            plate.chamferBR = false;
            compare(shader.uCorners.x, 0.0);
            compare(shader.uCorners.y, 1.0);
            compare(shader.uCorners.z, 1.0);
            compare(shader.uCorners.w, 0.0);

            // Chamfer clamping on small plate
            plate.chamferSize = 999;
            compare(plate._effectiveChamfer, 40);
            compare(shader.uSize.z, 40);
            plate.chamferSize = 10;

            // Inset hairline
            plate.insetHairline = true;
            compare(shader.uFlags.x, 1.0);
            verify(shader.uFlags.y > 0);

            // Top-right corner notch
            plate.cornerNotch = true;
            compare(plate._effectiveNotch, 10);
            compare(shader.uFlags.w, 10);
            plate.cornerNotchSize = 6;
            compare(plate._effectiveNotch, 6);
            compare(shader.uFlags.w, 6);
            plate.chamferTR = false;
            compare(plate._effectiveNotch, 0);
            compare(shader.uFlags.w, 0);
            plate.chamferTR = true;

            // Open bottom
            plate.openBottom = true;
            compare(shader.uFlags.z, 1.0);
            plate.openBottom = false;
            compare(shader.uFlags.z, 0.0);

            // Top gap
            plate.topGapStart = 24;
            plate.topGapEnd = 96;
            compare(shader.uTopGap.x, 24);
            compare(shader.uTopGap.y, 96);
            compare(shader.uTopGap.z, 1.0);
            plate.topGapStart = -1;
            plate.topGapEnd = -1;
            compare(shader.uTopGap.z, 0.0);

            // Top spark bar
            const topSpark = _findByObjectName(plate, "chamferTopSpark");
            verify(topSpark !== null);
            compare(topSpark.visible, false);
            plate.topSparkActive = true;
            compare(topSpark.visible, true);
        }
    }
}
