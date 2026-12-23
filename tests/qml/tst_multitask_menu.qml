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
        compare(MultitaskModel.resolveWindowMode({ floating: true }, true, false), "freeform");
        compare(MultitaskModel.resolveWindowMode({ floating: false }, true, false), "split");
        compare(MultitaskModel.resolveWindowMode({ floating: true }, true, true), "slideover");
    }

    function test_computePillAndPopoverTopMargins() {
        compare(MultitaskModel.computePillTopMargin(true, true, 28, true), 0);
        compare(MultitaskModel.computePillTopMargin(true, true, 40, true), 0);
        compare(MultitaskModel.computePillTopMargin(true, false, 28, true), 4);
        compare(MultitaskModel.computePillTopMargin(true, true, 28, false), 4);
        compare(MultitaskModel.computePillTopMargin(false, false, 40, true), 44);
        compare(MultitaskModel.computePillTopMargin(false, false, 0, true), 44);

        compare(MultitaskModel.computePopoverTopMargin(true, true, 28, true), 36);
        compare(MultitaskModel.computePopoverTopMargin(true, true, 40, true), 48);
        compare(MultitaskModel.computePopoverTopMargin(true, false, 28, true), 40);
        compare(MultitaskModel.computePopoverTopMargin(true, true, 28, false), 40);
        compare(MultitaskModel.computePopoverTopMargin(false, false, 40, true), 78);
        compare(MultitaskModel.computePopoverTopMargin(false, false, 0, true), 78);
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
        verify(menuSrc.indexOf("implicitWidth: 88") >= 0);
        verify(menuSrc.indexOf("implicitHeight: 44") >= 0);
        verify(menuSrc.indexOf("multitaskPillDownDrag") >= 0);
        verify(menuSrc.indexOf("activeTranslation.y >= 18") >= 0);
        verify(menuSrc.indexOf("exclusiveZone: Profile.isTabletFullscreen ? 0 : -1") >= 0);
        verify(menuSrc.indexOf("WlrLayershell.layer: WlrLayer.Overlay") >= 0);
        verify(menuSrc.indexOf("anchors.topMargin: root.popoverTopMargin") >= 0);
        verify(menuSrc.indexOf("Math.max(48, Profile.minTouchTarget)") >= 0);
        verify(menuSrc.indexOf("Array.isArray(") < 0);
        verify(menuSrc.indexOf("readonly property bool menuAvailable:") >= 0);
        verify(menuSrc.indexOf("if (!menuAvailable) return;") >= 0);
        verify(menuSrc.indexOf("onMenuAvailableChanged:") >= 0);
        const pillVisIdx = menuSrc.indexOf("readonly property bool pillVisible:");
        verify(pillVisIdx >= 0);
        const pillVisBlock = menuSrc.slice(pillVisIdx, menuSrc.indexOf("readonly property string windowMode:", pillVisIdx));
        verify(pillVisBlock.indexOf("menuAvailable") >= 0);
        verify(pillVisBlock.indexOf("!embedInSlimBar") >= 0);
        verify(pillVisBlock.indexOf("!statusBarPeeking") >= 0);
        verify(pillVisBlock.indexOf("!trueFullscreenActive || active") >= 0);
        verify(menuSrc.indexOf("tabletWindowService.isWindowInSplit(winAddress)") >= 0);
        verify(menuSrc.indexOf("property bool statusBarPeeking: false") >= 0);
        const freeformBranchIdx = menuSrc.indexOf('} else if (id === "freeform") {');
        verify(freeformBranchIdx >= 0);
        const freeformBranch = menuSrc.slice(freeformBranchIdx, menuSrc.indexOf('} else if (id === "swap") {', freeformBranchIdx));
        verify(freeformBranch.indexOf("root.slideOverService.detach(addr)") < 0);
        verify(freeformBranch.indexOf("root.tabletWindowService.toggleFreeform(addr)") >= 0);
        verify(menuSrc.indexOf("Profile.isTablet") >= 0);
        verify(menuSrc.indexOf("!gameModeActive") >= 0);
        verify(menuSrc.indexOf("!anyShadeOpen") >= 0);
        verify(menuSrc.indexOf("!anyOverlayOpen") >= 0);
        verify(menuSrc.indexOf("!dockPeeking") >= 0);

        const statusBarSrc = _readRelativeFile("../../shell/surfaces/StatusBar.qml");
        verify(statusBarSrc.length > 0);
        verify(statusBarSrc.indexOf("statusBarMultitaskPill") < 0);
        verify(statusBarSrc.indexOf("peekMultitaskPill") >= 0);
        verify(statusBarSrc.indexOf("showPeekMultitaskPill") >= 0);
        verify(statusBarSrc.indexOf("dragThreshold: Profile.isTabletWindowed ? 14 : 6") >= 0);
        verify(statusBarSrc.indexOf("multitaskRequested") >= 0);
        const peekPillIdx = statusBarSrc.indexOf('id: peekMultitaskPill');
        verify(peekPillIdx >= 0);
        const peekPillBlock = statusBarSrc.slice(peekPillIdx, statusBarSrc.indexOf("chamferTL:", peekPillIdx));
        verify(peekPillBlock.indexOf("width: 72") >= 0);
        verify(peekPillBlock.indexOf("height: 24") >= 0);
        const statusBarNorm = statusBarSrc.replace(/\s+/g, " ");
        verify(statusBarNorm.indexOf("(root.tabletPeekActive || root.tabletAlwaysVisible) && !root.isHomeVisible && root.hasActiveToplevel && !root.gameModeActive") >= 0);

        // Wave W3 / PF-02 touch targets, icon consistency, and WindowedBadge invariants.
        const wsSrc = _readRelativeFile("../../shell/surfaces/bar/modules/WorkspacesModule.qml");
        verify(wsSrc.indexOf("width: root.isTab ? 44 : 24") >= 0);
        verify(wsSrc.indexOf("height: root.isTab ? 44 : 24") >= 0);
        verify(wsSrc.indexOf("spacing: root.isTab ? 6 : 2") >= 0);

        const oskSrc = _readRelativeFile("../../shell/surfaces/bar/modules/OskModule.qml");
        verify(oskSrc.indexOf("implicitWidth: Math.max(Theme.touchTargetMin, isTab ? 44 : 28)") >= 0);
        verify(oskSrc.indexOf("implicitHeight: _hitH") >= 0);

        const stashSrc = _readRelativeFile("../../shell/surfaces/FreeformStashTab.qml");
        verify(stashSrc.indexOf("implicitWidth: 44") >= 0);
        verify(stashSrc.indexOf("implicitHeight: 96") >= 0);

        const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
        verify(launcherSrc.indexOf("isAppRow && (Profile.isTablet || isSelected || rowMouse.containsMouse)") >= 0);
        verify(launcherSrc.indexOf("quickAppActionsRow.implicitWidth + rowContent.spacing") >= 0);
        verify(launcherSrc.indexOf("svcActionsRow.implicitWidth + rowContent.spacing") >= 0);
        verify(launcherSrc.indexOf('iconText: "󰖲"') >= 0);
        verify(launcherSrc.indexOf('iconText: "󰖯"') < 0);

        const ipadosCcSrc = _readRelativeFile("../../shell/components/IpadosControlCenterGrid.qml");
        const winTileIdx = ipadosCcSrc.indexOf('objectName: "ipadosWindowedTile"');
        verify(winTileIdx >= 0);
        const winTileBlock = ipadosCcSrc.slice(winTileIdx, ipadosCcSrc.indexOf("}", winTileIdx));
        verify(winTileBlock.indexOf('iconText: "󰕮"') >= 0);
        verify(winTileBlock.indexOf('iconText: "󰖲"') < 0);

        const qsGridSrc = _readRelativeFile("../../shell/components/QuickSettingsTileGrid.qml");
        const qsWinIdx = qsGridSrc.indexOf("windowed: function()");
        verify(qsWinIdx >= 0);
        const qsWinBlock = qsGridSrc.slice(qsWinIdx, qsGridSrc.indexOf("gameMode: function()", qsWinIdx));
        verify(qsWinBlock.indexOf('icon: "󰕮"') >= 0);
        verify(qsWinBlock.indexOf('icon: "󰖲"') < 0);

        const badgeSrc = _readRelativeFile("../../shell/surfaces/bar/modules/WindowedBadgeModule.qml");
        verify(badgeSrc.indexOf('"SPLIT"') < 0);
        verify(badgeSrc.indexOf('"SLIDE"') < 0);
        verify(badgeSrc.indexOf('"CONVERGED"') >= 0);
        verify(badgeSrc.indexOf('"WINDOWED"') >= 0);
        verify(badgeSrc.indexOf('"LAPTOP"') >= 0);

        const winTitleSrc = _readRelativeFile("../../shell/surfaces/bar/modules/WindowTitleModule.qml");
        verify(winTitleSrc.length > 0);
        verify(winTitleSrc.indexOf("hideForMultitaskPill") < 0);
        verify(winTitleSrc.indexOf("useTabletSlimBar") < 0);
        verify(winTitleSrc.indexOf("!hideOnTabletHome") >= 0);
        verify(winTitleSrc.indexOf("horizontalAlignment: Text.AlignLeft") >= 0);

        // Wave M2 Architectural Mineral checks.
        verify(menuSrc.indexOf("ChamferSurface {") >= 0);
        verify(menuSrc.indexOf("cornerNotch: modeTile.isActive") >= 0);
        verify(menuSrc.indexOf("radiusPill") < 0);
        verify(freeformSrc.indexOf("topSparkActive: root.winFocused") >= 0);
        verify(freeformSrc.indexOf("[•••]") >= 0);
        verify(freeformSrc.indexOf("radiusPill") < 0);
    }
}
