import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ThemePalettes.js" as ThemePalettes
import "../../shell/core/ThemeTokens.js" as ThemeTokens
import "../../shell/core/HomeLayoutModel.js" as HomeLayoutModel
import "../../shell/components"
import "../../shell/surfaces"

Item {
    id: root
    width: 1280
    height: 800

    Surface {
        id: nonMineralSurface
        width: 120
        height: 60
        elevation: "panel"
    }

    IconButton {
        id: iconBtn
        iconText: "✕"
        variant: "tonal"
        accessibleLabel: "Close dialog"
    }

    InlayBadge {
        id: badge
        text: "TEST"
        clickable: true
    }

    SegmentedChoiceRow {
        id: segRow
        title: "Mode"
        options: [
            { value: "a", label: "Alpha" },
            { value: "b", label: "Beta" }
        ]
        currentValue: "a"
    }

    ChannelSlider {
        id: slider
        width: 240
        height: 44
        label: "Volume"
        iconText: "󰕾"
        value: 0.5
        orientation: Qt.Horizontal
    }

    ChannelSlider {
        id: vSlider
        x: 400
        y: 100
        width: 68
        height: 152
        label: "Level"
        iconText: "󰕾"
        value: 0.5
        orientation: Qt.Vertical
    }

    SegmentedMeter {
        id: meter
        width: 60
        height: 8
        segments: 5
        value: 0.4
    }

    AppIcon {
        id: framelessIcon
        appId: "org.example.app"
        label: "Example"
        showFrame: false
        iconSize: 48
    }

    HomeScreenContent {
        id: homeContent
        visible: false
        width: 1280
        height: 800
        isHomeVisible: true
        tailscaleConnected: true
        attosJobsRunning: 0
    }

    SignalSpy { id: iconClickSpy; target: iconBtn; signalName: "clicked" }
    SignalSpy { id: badgeClickSpy; target: badge; signalName: "clicked" }
    SignalSpy { id: sliderMovedSpy; target: slider; signalName: "moved" }

    TestCase {
        name: "AntiSlopPF1Tests"
        when: windowShown

        function _parseHex(hex) {
            const raw = String(hex || "").trim().replace(/^#/, "");
            let a = 255;
            let rgb = raw;
            if (raw.length === 8) {
                a = parseInt(raw.slice(0, 2), 16);
                rgb = raw.slice(2);
            }
            return {
                a: a / 255.0,
                r: parseInt(rgb.slice(0, 2), 16) / 255.0,
                g: parseInt(rgb.slice(2, 4), 16) / 255.0,
                b: parseInt(rgb.slice(4, 6), 16) / 255.0
            };
        }

        function _composite(fg, bg) {
            const a = fg.a;
            return {
                a: 1.0,
                r: fg.r * a + bg.r * (1.0 - a),
                g: fg.g * a + bg.g * (1.0 - a),
                b: fg.b * a + bg.b * (1.0 - a)
            };
        }

        function _lin(c) {
            return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        }

        function _lum(c) {
            return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
        }

        function _contrast(hexFg, hexBg) {
            const bg = _parseHex(hexBg);
            const fgRaw = _parseHex(hexFg);
            const fg = fgRaw.a < 1.0 ? _composite(fgRaw, bg) : fgRaw;
            const l1 = _lum(fg);
            const l2 = _lum(bg);
            const hi = Math.max(l1, l2);
            const lo = Math.min(l1, l2);
            return (hi + 0.05) / (lo + 0.05);
        }

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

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
            iconBtn.enabled = true;
            badge.enabled = true;
            slider.value = 0.5;
            slider.dragValue = 0.5;
            vSlider.value = 0.5;
            homeContent.visible = false;
            homeContent.attosJobsHistory = [];
            homeContent._recordedJobsSamples = [];
            homeContent.attosJobsRunning = 0;
            homeContent.setActiveTab("ALL");
            iconClickSpy.clear();
            badgeClickSpy.clear();
            sliderMovedSpy.clear();
            wait(10);
            waitForItemPolished(root);
        }

        function test_wcag_contrast_all_presets() {
            const mineral = ThemePalettes.PRESETS["architectural-mineral"].dark;
            verify(_contrast(mineral.dangerOxide, mineral.flintBase) >= 4.5);
            verify(_contrast(mineral.dangerOxide, mineral.flintPlate) >= 4.5);
            const dangerBgOnBase = _composite(_parseHex(mineral.dangerBg), _parseHex(mineral.flintBase));
            const dangerOxL = _lum(_parseHex(mineral.dangerOxide));
            const dangerBgL = _lum(dangerBgOnBase);
            verify((Math.max(dangerOxL, dangerBgL) + 0.05) / (Math.min(dangerOxL, dangerBgL) + 0.05) >= 4.5);
            verify(_contrast(mineral.dangerFg, mineral.dangerFill) >= 4.5);
            verify(_contrast(mineral.inkFaint, mineral.flintBase) >= 4.5);
            verify(_contrast(mineral.inkFaint, mineral.flintWell) >= 4.5);
            const tabIdleOnWhite = _composite(_parseHex(mineral.tabIdleFill), _parseHex("#FFFFFF"));
            const tabIdleL = _lum(tabIdleOnWhite);
            const chalkL = _lum(_parseHex(mineral.chalkText));
            verify((Math.max(tabIdleL, chalkL) + 0.05) / (Math.min(tabIdleL, chalkL) + 0.05) >= 4.5);

            const variants = [
                { p: ThemePalettes.PRESETS.monochrome.dark, bg: "#18181b" },
                { p: ThemePalettes.PRESETS.monochrome.light, bg: "#fafafc" },
                { p: ThemePalettes.PRESETS.everforest.dark, bg: "#272e33" },
                { p: ThemePalettes.PRESETS.everforest.light, bg: "#fdf6e3" }
            ];
            for (let i = 0; i < variants.length; i++) {
                const v = variants[i].p;
                const bg = variants[i].bg;
                verify(_contrast(v.dangerFg, v.dangerFill) >= 4.5);
                verify(_contrast(v.inkFaint, bg) >= 4.5);
                verify(_contrast(v.inkMuted, bg) >= 4.5);
                verify(_contrast(v.focusRing, bg) >= 3.0);
                verify(_contrast(v.accentFg, v.accent) >= 4.5);
                verify(_contrast(v.ok, bg) >= 4.5);
                // Opaque 6-digit hex futaba keys
                const fKeys = ["background", "key", "key_special", "text", "text_special", "accent"];
                for (let k = 0; k < fKeys.length; k++) {
                    verify(/^#[0-9a-fA-F]{6}$/.test(v.futaba[fKeys[k]]),
                           "Expected opaque 6-digit hex for futaba." + fKeys[k] + ", got " + v.futaba[fKeys[k]]);
                }
            }
            verify(_contrast(ThemePalettes.PRESETS.monochrome.dark.sparkAmber, "#18181b") >= 4.5);
        }

        function test_surface_opacity_and_chamfers() {
            Config.loadConfigObject({
                theme: {
                    preset: "monochrome",
                    mode: "dark",
                    surfaceOpacity: 0.80
                }
            });
            wait(10);
            compare(Theme.isMineral, false);
            compare(nonMineralSurface.color.toString(), Theme.surface.toString());

            compare(ThemeTokens.resolveChamfers("sharp").md, 3);
            compare(ThemeTokens.resolveChamfers("rounded").md, 6);
            compare(ThemeTokens.resolveChamfers("pill").md, 10);

            Config.loadConfigObject({
                theme: { preset: "architectural-mineral", mode: "dark" }
            });
            Theme.setSurfaceOpacity(0.70);
            compare(Theme.surfaceOpacity, 1.0);
        }

        function test_primitives_a11y_keyboard_and_frames() {
            // IconButton
            compare(iconBtn.Accessible.role, Accessible.Button);
            compare(iconBtn.Accessible.name, "Close dialog");
            compare(iconBtn.opacity, 1.0);
            iconBtn.forceActiveFocus();
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Space);
            compare(iconClickSpy.count, 2);

            iconBtn.enabled = false;
            verify(Math.abs(iconBtn.opacity - 0.42) < 0.01);
            keyClick(Qt.Key_Return);
            compare(iconClickSpy.count, 2);

            // InlayBadge
            compare(badge.Accessible.role, Accessible.Button);
            badge.forceActiveFocus();
            keyClick(Qt.Key_Return);
            compare(badgeClickSpy.count, 1);

            // ChannelSlider keyboard + reducedMotion overshoot gate
            compare(slider.Accessible.role, Accessible.Slider);
            slider.forceActiveFocus();
            keyClick(Qt.Key_Right);
            verify(sliderMovedSpy.count >= 1);
            verify(slider.dragValue > 0.5);
            keyClick(Qt.Key_Home);
            compare(slider.dragValue, 0.0);
            keyClick(Qt.Key_End);
            compare(slider.dragValue, 1.0);

            Config.loadConfigObject({ theme: { reducedMotion: true } });
            wait(10);
            mousePress(vSlider, 30, 60, Qt.LeftButton);
            mouseMove(vSlider, 30, -80, 20);
            verify(vSlider.dragValue >= 0.99);
            compare(vSlider.overshootPx, 0);
            mouseRelease(vSlider, 30, -80, Qt.LeftButton);

            // SegmentedMeter empty segment contrast on flintPlate
            const emptyColor = meter.emptyColor;
            const bg = { a: 1.0, r: Theme.flintPlate.r, g: Theme.flintPlate.g, b: Theme.flintPlate.b };
            const fg = _composite({ a: emptyColor.a, r: emptyColor.r, g: emptyColor.g, b: emptyColor.b }, bg);
            const l1 = _lum(fg);
            const l2 = _lum(bg);
            verify((Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05) >= 3.0);

            // AppIcon.showFrame: false
            const iconFrame = _findByObjectName(framelessIcon, "appIconFrame");
            verify(iconFrame !== null);
            compare(iconFrame.borderWidth, 0);
            compare(iconFrame.fillColor.a, 0);
        }

        function test_home_sparkline_tailscale_and_font_scale() {
            homeContent.visible = true;
            wait(10);
            // No fabricated sparkline before >= 2 real samples
            homeContent._recordedJobsSamples = [];
            homeContent.attosJobsHistory = [];
            verify(homeContent.jobsSparkPoints.length < 2);

            homeContent.attosJobsHistory = [1, 3, 2];
            compare(homeContent.jobsSparkPoints.length, 3);
            compare(homeContent.jobsSparkPoints[1], 3);

            // HomeLayoutModel scales row heights cleanly with fontScale
            const plan = HomeLayoutModel.widgetLayout(["clock", "calendar", "mpris"], 1200, false, 1.5);
            compare(plan.items[0].height, 240);
            const planPort = HomeLayoutModel.widgetLayout(["clock", "calendar", "mpris"], 900, true, 1.5);
            compare(planPort.items[0].height, 240);
            compare(planPort.items[2].height, 144);

            // Empty-tab show all button present
            homeContent.setActiveTab("GAMES");
            wait(10);
            const showAllBtn = _findByObjectName(homeContent, "homeDrawerShowAllBtn");
            verify(showAllBtn !== null && showAllBtn.visible);
            mouseClick(showAllBtn);
            compare(homeContent.activeTab, "ALL");
        }

        function test_part1_static_invariants() {
            const shellSrc = _readRelativeFile("../../shell/shell.qml");
            verify(shellSrc.indexOf("if (!ws || ws.id !== homeWs) return false;") >= 0);

            const switcherSrc = _readRelativeFile("../../shell/surfaces/WindowSwitcher.qml");
            verify(switcherSrc.indexOf("Keys.onBacktabPressed") >= 0);
            verify(switcherSrc.indexOf("id: cardFlick") >= 0);

            const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
            verify(launcherSrc.indexOf("emojiLoadFailed") >= 0);
            verify(launcherSrc.indexOf("grinning face") < 0);
            verify(launcherSrc.indexOf("Qt.ShiftModifier") >= 0);
            verify(launcherSrc.indexOf("Theme.flintTextMuted") >= 0);

            const dockSrc = _readRelativeFile("../../shell/surfaces/Dock.qml");
            verify(dockSrc.indexOf("MOVE LEFT") >= 0);
            verify(dockSrc.indexOf("MOVE RIGHT") >= 0);
            verify(dockSrc.indexOf("maxDockWidth") >= 0);
            verify(dockSrc.indexOf("showFrame: false") >= 0);
            verify(dockSrc.indexOf("circular:") < 0);

            const barSrc = _readRelativeFile("../../shell/surfaces/StatusBar.qml");
            verify(barSrc.indexOf("sideZoneMaxWidth") >= 0);

            const headerSrc = _readRelativeFile("../../shell/surfaces/FreeformHeader.qml");
            verify(headerSrc.indexOf("barOccupyingTop") >= 0);
            verify(headerSrc.indexOf("root.winTitle.toUpperCase()") < 0);

            const mmSrc = _readRelativeFile("../../shell/surfaces/MultitaskMenu.qml");
            verify(mmSrc.indexOf("root.winTitle.toUpperCase()") < 0);

            const homeWinSrc = _readRelativeFile("../../shell/surfaces/HomeScreen.qml");
            verify(homeWinSrc.indexOf("WlrLayershell.keyboardFocus: root.isHomeVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None") >= 0);

            const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
            verify(homeSrc.indexOf("TAILSCALE // ON") >= 0);
            verify(homeSrc.indexOf("TAILSCALE // OFF") >= 0);
            verify(homeSrc.indexOf("homeUninstallingBanner") >= 0);
            verify(homeSrc.indexOf("Droidloom service unavailable.") < 0);
            verify(homeSrc.indexOf("Failed to uninstall ") < 0);
            verify(homeSrc.indexOf("Failed to start Droidloom uninstall.") < 0);
            verify(homeSrc.indexOf("[1, 2, 1, 3") < 0);
            verify(homeSrc.indexOf("—") < 0 || homeSrc.indexOf("SPLIT VIEW —") < 0);
        }
    }
}
