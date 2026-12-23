import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 640
    height: 480

    QtObject {
        id: mockMpris
        property bool hasPlayer: true
        property bool isPlaying: true
        property string identity: "mpv"
        property string trackTitle: "mineral echo"
        property string trackArtUrl: ""
        property bool canGoPrevious: true
        property bool canGoNext: true
        property real progress: 0.5
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0
        function previous() { prevCount += 1; }
        function togglePlaying() { toggleCount += 1; isPlaying = !isPlaying; }
        function next() { nextCount += 1; }
    }

    QtObject {
        id: mockPower
        property bool hasPeripheralBatteries: true
        property var peripheralBatteries: [
            { name: "HHKB", iconText: "󰌌", percentage: 80, charging: true, low: false },
            { name: "Pen", iconText: "󰏪", percentage: 15, charging: false, low: true }
        ]
    }

    ChamferSurface {
        id: chamferSurf
        x: 10; y: 10; width: 140; height: 48
        chamferTL: false
        chamferTR: true
        chamferBL: false
        chamferBR: false
        chamferSize: 6
        insetHairline: true
        topSparkActive: true
        cornerNotch: true
    }

    RecessedWell {
        id: well
        x: 160; y: 10; width: 120; height: 40
    }

    InlayBadge {
        id: badge
        x: 290; y: 10
        text: "full"
        active: false
        clickable: true
    }

    SparklineReadout {
        id: spark
        x: 380; y: 10
        label: "cpu"
        valueText: "24%"
        values: [10, 20, 15, 35, 24]
    }

    SegmentedMeter {
        id: meter
        x: 500; y: 18
        width: 58; height: 6
        segments: 5
        value: 0.6
        gap: 2
    }

    ChannelSlider {
        id: hSlider
        x: 10; y: 76
        width: 240; height: 40
        orientation: Qt.Horizontal
        iconText: "󰃠"
        label: "bright"
        value: 0.3
    }

    ChannelSlider {
        id: vSlider
        x: 264; y: 76
        width: 60; height: 140
        orientation: Qt.Vertical
        iconText: "󰕾"
        value: 0.4
    }

    MediaMiniCluster {
        id: mediaMini
        x: 10; y: 130
        mprisService: mockMpris
    }

    Surface {
        id: surf
        x: 10; y: 170; width: 120; height: 44
        elevation: "tonal"
        radius: 26
    }

    PopupScrim {
        id: scrim
        x: 340; y: 76; width: 60; height: 40
        active: true
    }

    SegmentedChoiceRow {
        id: segRow
        x: 10; y: 230
        title: "mode"
        options: [
            { value: "full", label: "Full" },
            { value: "split", label: "Split" }
        ]
        currentValue: "full"
        monospace: true
    }

    SegmentedChoiceRow {
        id: segNarrow
        x: 420; y: 230
        width: 340
        title: "convergence"
        optionWidth: 110
        fontSize: 13
        options: ["auto", "tablet", "laptop", "desktop"]
        currentValue: "auto"
    }

    SegmentedChoiceRow {
        id: segWrap
        x: 420; y: 340
        width: 240
        title: "density"
        fontSize: 12
        options: [
            { value: "compact", label: "Compact" },
            { value: "comfortable", label: "Comfortable" },
            { value: "spacious", label: "Spacious" }
        ]
        currentValue: "comfortable"
    }

    ShadeFooterBar {
        id: footerBar
        x: 10; y: 310
        width: 260
    }

    PeripheralBatteryStrip {
        id: batteryStrip
        x: 300; y: 230
        width: 300
        powerService: mockPower
    }

    AppIcon {
        id: appIcon
        x: 340; y: 130
        appId: "org.example.App"
        label: "App"
        iconSize: 48
        badgeCount: 3
        isAndroid: true
    }

    PillSlider {
        id: pillSlider
        x: 10; y: 390
        width: 200; height: 40
        value: 0.5
    }

    VerticalPillSlider {
        id: vPillSlider
        x: 340; y: 310
        width: 60; height: 130
        value: 0.5
    }

    SignalSpy { id: badgeClickSpy; target: badge; signalName: "clicked" }
    SignalSpy { id: hSliderSpy; target: hSlider; signalName: "moved" }
    SignalSpy { id: vSliderSpy; target: vSlider; signalName: "moved" }
    SignalSpy { id: scrimSpy; target: scrim; signalName: "dismissed" }
    SignalSpy { id: segSpy; target: segRow; signalName: "selected" }
    SignalSpy { id: prevSpy; target: mediaMini; signalName: "prevClicked" }
    SignalSpy { id: playSpy; target: mediaMini; signalName: "playPauseClicked" }
    SignalSpy { id: nextSpy; target: mediaMini; signalName: "nextClicked" }
    SignalSpy { id: footerClipSpy; target: footerBar; signalName: "clipboardRequested" }

    TestCase {
        name: "MineralPrimitivesTests"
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
            Profile.hardwareInputAttached = false;
            badge.active = false;
            mockMpris.hasPlayer = true;
            mockMpris.isPlaying = true;
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
            badgeClickSpy.clear();
            hSliderSpy.clear();
            vSliderSpy.clear();
            scrimSpy.clear();
            segSpy.clear();
            prevSpy.clear();
            playSpy.clear();
            nextSpy.clear();
            footerClipSpy.clear();
            wait(10);
            waitForItemPolished(root);
        }

        function test_chamferSurfaceAndWell() {
            const shaderNode = _findByObjectName(chamferSurf, "chamferSurfaceShape");
            verify(shaderNode !== null && shaderNode.visible);
            verify(chamferSurf.usingShader);
            compare(chamferSurf._effectiveChamfer, 6);
            compare(chamferSurf._effectiveNotch, 6);
            compare(shaderNode.uSize.x, 140);
            compare(shaderNode.uSize.y, 48);
            compare(shaderNode.uCorners.y, 1.0);
            compare(shaderNode.uCorners.x, 0.0);
            compare(shaderNode.uFlags.x, 1.0);
            const topSpark = _findByObjectName(chamferSurf, "chamferTopSpark");
            verify(topSpark !== null && topSpark.visible);
            compare(topSpark.height, Theme.sparkLineWidth);

            // Open bottom & top gap update shader uniforms cleanly
            chamferSurf.openBottom = true;
            compare(shaderNode.uFlags.z, 1.0);
            chamferSurf.openBottom = false;
            compare(shaderNode.uFlags.z, 0.0);
            chamferSurf.topGapStart = 10;
            chamferSurf.topGapEnd = 60;
            compare(shaderNode.uTopGap.x, 10);
            compare(shaderNode.uTopGap.y, 60);
            compare(shaderNode.uTopGap.z, 1.0);
            chamferSurf.topGapStart = -1;
            chamferSurf.topGapEnd = -1;
            compare(shaderNode.uTopGap.z, 0.0);

            compare(well.fillColor.toString(), "#141619");
            compare(well.topBorderColor.toString(), "#0c0e10");
            compare(well.bottomBorderColor.toString(), "#2b3038");
        }

        function test_inlayBadgeSparklineAndSegmentedMeter() {
            compare(badge.displayText, "FULL");
            compare(badge.resolvedFillColor.toString(), "#25292e");
            compare(badge.resolvedTextColor.toString(), "#eae9e4");
            mouseClick(badge);
            compare(badgeClickSpy.count, 1);

            badge.active = true;
            compare(badge.resolvedFillColor.toString(), "#e6e5e0");
            compare(badge.resolvedTextColor.toString(), "#181a1d");

            const lbl = _findByObjectName(spark, "sparklineLabel");
            const val = _findByObjectName(spark, "sparklineValue");
            const cvs = _findByObjectName(spark, "sparklineCanvas");
            verify(lbl !== null && val !== null && cvs !== null);
            compare(lbl.text, "CPU");
            compare(val.text, "24%");

            compare(meter.filledCount, 3);
            meter.value = 1.0;
            compare(meter.filledCount, 5);
            meter.low = true;
            const seg0 = _findByObjectName(meter, "meterSegment_0");
            verify(seg0 !== null);
            compare(seg0.color.toString(), "#e68373");
            meter.low = false;
            meter.value = 0.6;
        }

        function test_channelSliderHorizontalAndVertical() {
            mousePress(hSlider, 180, 20, Qt.LeftButton);
            verify(hSlider.dragging);
            verify(hSliderSpy.count >= 1);
            verify(hSlider.dragValue > 0.7);
            mouseRelease(hSlider, 180, 20, Qt.LeftButton);
            verify(!hSlider.dragging);

            mousePress(vSlider, 30, 70, Qt.LeftButton);
            mouseMove(vSlider, 30, -40, Qt.LeftButton);
            compare(vSlider.dragValue, 1.0);
            verify(vSlider.overshootPx > 0 && vSlider.overshootPx <= 6);
            mouseRelease(vSlider, 30, -40, Qt.LeftButton);
            verify(!vSlider.dragging);
            tryCompare(vSlider, "overshootPx", 0, 600);
            verify(vSliderSpy.count >= 1);

            // Wrapped PillSlider and VerticalPillSlider smoke check
            compare(pillSlider.displayValue, 0.5);
            compare(vPillSlider.displayValue, 0.5);
        }

        function test_mediaMiniClusterControlsAndCollapse() {
            verify(mediaMini.visible);
            compare(mediaMini.trackLabel, "MINERAL ECHO");

            const prevBtn = _findByObjectName(mediaMini, "mediaMiniPrev");
            const playBtn = _findByObjectName(mediaMini, "mediaMiniPlayPause");
            const nextBtn = _findByObjectName(mediaMini, "mediaMiniNext");
            verify(prevBtn !== null && playBtn !== null && nextBtn !== null);

            mouseClick(prevBtn);
            mouseClick(playBtn);
            mouseClick(nextBtn);
            compare(prevSpy.count, 1);
            compare(playSpy.count, 1);
            compare(nextSpy.count, 1);
            compare(mockMpris.prevCount, 1);
            compare(mockMpris.toggleCount, 1);
            compare(mockMpris.nextCount, 1);
            compare(mockMpris.isPlaying, false);

            mockMpris.hasPlayer = false;
            compare(mediaMini.visible, false);
            compare(mediaMini.implicitHeight, 0);
        }

        function test_migratedCoreComponents() {
            // Surface clamps legacy radius: 26 down to chamferLg (10)
            compare(surf._resolvedChamfer, 10);
            compare(surf.fillColor.toString(), "#25292e");

            // PopupScrim uses mineral scrim color and dismisses on tap
            compare(scrim.color.toString(), "#7a0c0e10");
            mouseClick(scrim);
            compare(scrimSpy.count, 1);

            // SegmentedChoiceRow renders recessed well + InlayBadges
            verify(segRow._optionList.length === 2);

            // AppIcon preserves original image with no shader/effect filter and shows Android badge
            const img = _findByObjectName(appIcon, "appIconImage");
            const aBadge = _findByObjectName(appIcon, "appIconAndroidBadge");
            verify(img !== null);
            verify(aBadge !== null && aBadge.visible);

            // PeripheralBatteryStrip stays visible when batteries present
            verify(batteryStrip.visible);
            compare(batteryStrip._batteries.length, 2);

            // ShadeFooterBar renders cleanly
            verify(footerBar.visible);
        }

        function test_segmentedChoiceRowResponsiveAndTabletHeight() {
            const narrowTray = _findByObjectName(segNarrow, "segmentedChoiceTray");
            const narrowGrid = _findByObjectName(segNarrow, "segmentedChoiceGrid");
            verify(narrowTray !== null && narrowGrid !== null);
            verify(narrowTray.width <= segNarrow.width,
                   "Expected tray width " + narrowTray.width + " <= " + segNarrow.width);
            verify(segNarrow._isConstrained);

            const wrapTray = _findByObjectName(segWrap, "segmentedChoiceTray");
            const wrapGrid = _findByObjectName(segWrap, "segmentedChoiceGrid");
            verify(wrapTray !== null && wrapGrid !== null);
            verify(wrapTray.width <= segWrap.width,
                   "Expected wrap tray width " + wrapTray.width + " <= " + segWrap.width);
            verify(wrapGrid.columns < 3,
                   "Expected wrapped columns < 3 at 240px, got " + wrapGrid.columns);
            verify(segWrap._effectiveRows >= 2);

            // Tablet profile enforces >=48px touch target row height.
            Config.loadConfigObject({ profile: "tablet" });
            Profile.hardwareInputAttached = false;
            wait(10);
            verify(Profile.isTablet);
            verify(segNarrow._resolvedRowHeight >= 48,
                   "Expected tablet row height >= 48, got " + segNarrow._resolvedRowHeight);
            verify(wrapTray.height >= (segWrap._effectiveRows * 48));
        }
    }
}
