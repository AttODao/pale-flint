import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"
import "../../shell/surfaces"
import "../../shell/surfaces/settings"

Item {
    id: root
    width: 1000
    height: 760

    SettingToggle {
        id: settingToggle
        checked: false
    }

    ToggleTile {
        id: expandTile
        title: "Wi-Fi"
        subtitle: "Connected"
        iconText: "󰤨"
        checked: false
        hasExpand: true
        activeFocusOnTab: true
    }

    PowerActions {
        id: powerActions
        x: 20
        y: 460
        z: 10
        handleDirectly: false
    }

    PinKeypad {
        id: pinKeypad
        keypadVisible: true
        inputText: "12"
    }

    CalendarPopover {
        id: calPopover
        width: 356
        displayYear: 2026
        displayMonth: 12
        selectedDate: ({ year: 2026, month: 12, day: 15 })
        caldavService: mockCaldav
    }

    QtObject {
        id: mockCaldav
        property bool refreshing: false
        property bool loading: false
        property string lastError: ""
    }

    QtObject {
        id: mockTailscale
        property bool available: true
        property bool connected: false
        property bool refreshing: false
        property bool busy: false
        property string lastError: ""
        property string activeExitNodeName: ""
        property var peers: []
        function toggleUp() {}
        function clearExitNode() {}
        function setExitNode(v) {}
    }

    TailscaleDrawer {
        id: tsDrawer
        width: 340
        tailscaleService: mockTailscale
    }

    SettingsView {
        id: settingsView
        x: 0
        y: 0
        width: 820
        height: 400
        visible: false
    }

    Flickable {
        id: scrollTestFlick
        objectName: "settingsDetailFlick"
        width: 400
        height: 200
        contentWidth: 400
        contentHeight: 900
        boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds

        Item {
            width: 400
            height: 900

            SettingRow {
                id: offscreenRow
                y: 520
                width: 380
                label: "Below fold setting"
                highlighted: false
            }
        }
    }

    TestCase {
        name: "AntiSlopPF2"
        when: windowShown

        function _readRelativeFile(relPath) {
            const url = Qt.resolvedUrl(relPath);
            const xhr = new XMLHttpRequest();
            xhr.open("GET", url, false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _findByObjectName(item, targetName) {
            if (!item) return null;
            if (item.objectName === targetName) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], targetName);
                if (found !== null) return found;
            }
            return null;
        }

        function cleanup() {
            Theme.setReducedMotion(false);
            powerActions.confirmAction = "";
            mockCaldav.refreshing = false;
            mockCaldav.lastError = "";
            mockTailscale.refreshing = false;
            mockTailscale.lastError = "";
            offscreenRow.highlighted = false;
            scrollTestFlick.contentY = 0;
        }

        function test_em_dashes_removed() {
            const files = [
                "../../shell/surfaces/SettingsWindow.qml",
                "../../shell/surfaces/settings/DisplayPage.qml",
                "../../shell/surfaces/settings/SystemPowerPage.qml"
            ];
            for (let i = 0; i < files.length; i++) {
                const src = _readRelativeFile(files[i]);
                verify(src.length > 0, "Failed to read " + files[i]);
                verify(src.indexOf("—") < 0, files[i] + " must not contain em dash");
            }
        }

        function test_contrast_and_visual_tokens() {
            const jobsSrc = _readRelativeFile("../../shell/surfaces/AttosJobsPanel.qml");
            verify(jobsSrc.indexOf("Theme.dangerFill") >= 0);
            verify(jobsSrc.indexOf("Theme.dangerFg") >= 0);

            const rowSrc = _readRelativeFile("../../shell/surfaces/settings/SettingRow.qml");
            verify(rowSrc.indexOf("inactiveTextColor: Theme.flintTextMuted") >= 0);

            const clipSrc = _readRelativeFile("../../shell/surfaces/ClipboardPanel.qml");
            verify(clipSrc.indexOf("color: Theme.inkFaint") < 0);

            const btSrc = _readRelativeFile("../../shell/components/BluetoothDrawer.qml");
            verify(btSrc.indexOf("root.showUnnamedDevices ? Theme.chalkText : Theme.flintTextMuted") >= 0);

            const lockSrc = _readRelativeFile("../../shell/surfaces/LockScreen.qml");
            verify(lockSrc.indexOf("\"#c70c0e10\"") >= 0);
            verify(lockSrc.indexOf("dateColor: Theme.chalkText") >= 0);

            const calSrc = _readRelativeFile("../../shell/surfaces/CalendarPopover.qml");
            verify(calSrc.indexOf("opacity: cellSlot.isOut ? 0.45 : 1.0") < 0);
            verify(calSrc.indexOf("opacity: 1.0") >= 0);

            // PinKeypad unfilled dot border uses flintTextMuted.
            const dotsRow = _findByObjectName(pinKeypad, "pinDotsRow");
            verify(dotsRow !== null);
            let unfilledDot = null;
            for (let i = 0; i < dotsRow.children.length; i++) {
                const c = dotsRow.children[i];
                if (c && c.objectName === "pinDot" && !c.filled) {
                    unfilledDot = c;
                    break;
                }
            }
            verify(unfilledDot !== null);
            compare(unfilledDot.border.color.toString(), Theme.flintTextMuted.toString());
        }

        function test_settings_search_scroll_into_view() {
            scrollTestFlick.contentY = 0;
            offscreenRow.highlighted = true;
            wait(30);
            verify(scrollTestFlick.contentY > 400,
                   "Expected settingsDetailFlick to scroll to highlighted row, got " + scrollTestFlick.contentY);
        }

        function test_reduced_motion_flickable_bounds() {
            Theme.setReducedMotion(false);
            wait(10);
            compare(scrollTestFlick.boundsBehavior, Flickable.DragAndOvershootBounds);

            Theme.setReducedMotion(true);
            wait(10);
            compare(scrollTestFlick.boundsBehavior, Flickable.StopAtBounds);

            const files = [
                "../../shell/components/BluetoothDrawer.qml",
                "../../shell/components/ConnectivitySubView.qml",
                "../../shell/components/IpadosControlCenterGrid.qml",
                "../../shell/components/TailscaleDrawer.qml",
                "../../shell/components/WifiDrawer.qml",
                "../../shell/surfaces/AttosJobsPanel.qml",
                "../../shell/surfaces/ClipboardPanel.qml",
                "../../shell/surfaces/ControlCenter.qml",
                "../../shell/surfaces/NotificationShade.qml",
                "../../shell/surfaces/QuickNotePanel.qml",
                "../../shell/surfaces/QuickSettingsShade.qml",
                "../../shell/surfaces/TailscalePopup.qml",
                "../../shell/surfaces/settings/SettingsView.qml",
                "../../shell/surfaces/LockScreen.qml"
            ];
            for (let i = 0; i < files.length; i++) {
                const src = _readRelativeFile(files[i]);
                verify(src.indexOf("Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds") >= 0,
                       files[i] + " must bind boundsBehavior to Theme.reducedMotion");
            }
        }

        function test_destructive_two_tap_confirmation() {
            // PowerActions live 2-tap test
            const rebootBtn = _findByObjectName(powerActions, "powerBtn_reboot");
            const poweroffBtn = _findByObjectName(powerActions, "powerBtn_poweroff");
            verify(rebootBtn !== null && poweroffBtn !== null);

            let rebootCount = 0;
            let poweroffCount = 0;
            const onReboot = function() { rebootCount++; };
            const onPoweroff = function() { poweroffCount++; };
            powerActions.rebootRequested.connect(onReboot);
            powerActions.poweroffRequested.connect(onPoweroff);

            mouseClick(rebootBtn);
            compare(powerActions.confirmAction, "reboot");
            compare(rebootCount, 0);
            mouseClick(rebootBtn);
            compare(powerActions.confirmAction, "");
            compare(rebootCount, 1);

            mouseClick(poweroffBtn);
            compare(powerActions.confirmAction, "poweroff");
            compare(poweroffCount, 0);
            mouseClick(poweroffBtn);
            compare(powerActions.confirmAction, "");
            compare(poweroffCount, 1);

            powerActions.rebootRequested.disconnect(onReboot);
            powerActions.poweroffRequested.disconnect(onPoweroff);

            // Static checks for SessionMenu, ScreenshotPreviewToast, ClipboardPanel
            const sessionSrc = _readRelativeFile("../../shell/surfaces/SessionMenu.qml");
            verify(sessionSrc.indexOf("property string confirmAction: \"\"") >= 0);
            verify(sessionSrc.indexOf("_requestConfirmedSystemctl(\"reboot\")") >= 0);
            verify(sessionSrc.indexOf("_requestConfirmedSystemctl(\"poweroff\")") >= 0);

            const shotSrc = _readRelativeFile("../../shell/surfaces/ScreenshotPreviewToast.qml");
            verify(shotSrc.indexOf("property bool confirmDelete: false") >= 0);
            verify(shotSrc.indexOf("root.setPaused(true)") >= 0);

            const clipSrc = _readRelativeFile("../../shell/surfaces/ClipboardPanel.qml");
            verify(clipSrc.indexOf("property bool confirmClear: false") >= 0);
            verify(clipSrc.indexOf("confirmClearTimer") >= 0);
        }

        function test_loading_error_and_empty_states() {
            // TailscaleDrawer error and refreshing states
            const tsErr = _findByObjectName(tsDrawer, "tailscaleErrorText");
            verify(tsErr !== null);
            compare(tsErr.visible, false);
            mockTailscale.lastError = "接続エラー";
            wait(10);
            compare(tsErr.visible, true);
            compare(tsErr.text, "接続エラー");

            mockTailscale.refreshing = true;
            wait(10);
            compare(tsDrawer.refreshing, true);

            // CalendarPopover syncing and error states
            const calErr = _findByObjectName(calPopover, "calendarSyncErrorText");
            const calSync = _findByObjectName(calPopover, "calendarSyncingText");
            verify(calErr !== null && calSync !== null);
            mockCaldav.refreshing = true;
            wait(10);
            compare(calSync.visible, true);
            mockCaldav.lastError = "同期失敗";
            wait(10);
            compare(calErr.visible, true);

            // Static checks for ClipboardPanel, WifiDrawer, TailscalePopup, AttosJobsPanel
            const clipSrc = _readRelativeFile("../../shell/surfaces/ClipboardPanel.qml");
            verify(clipSrc.indexOf("一致する履歴がありません") >= 0);
            verify(clipSrc.indexOf("クリップボードは空です") >= 0);

            const wifiSrc = _readRelativeFile("../../shell/components/WifiDrawer.qml");
            verify(wifiSrc.indexOf("readonly property bool canSubmit: pwInput.text.length > 0") >= 0);
            verify(wifiSrc.indexOf("opacity: canSubmit ? 1.0 : 0.45") >= 0);

            const tsPopSrc = _readRelativeFile("../../shell/surfaces/TailscalePopup.qml");
            verify(tsPopSrc.indexOf("tailscaleErrorText") >= 0);
            verify(tsPopSrc.indexOf("ピアを取得中...") >= 0);

            const jobsSrc = _readRelativeFile("../../shell/surfaces/AttosJobsPanel.qml");
            verify(jobsSrc.indexOf("attosJobsErrorText") >= 0);
            verify(jobsSrc.indexOf("ジョブを取得中...") >= 0);
        }

        function test_osk_layout_and_keyboard_a11y() {
            // SettingToggle keyboard & a11y
            compare(settingToggle.activeFocusOnTab, true);
            compare(settingToggle.Accessible.role, Accessible.CheckBox);

            // ToggleTile expandArea focusable & accessible
            const expandArea = _findByObjectName(expandTile, "toggleTileExpand");
            verify(expandArea !== null);
            compare(expandArea.activeFocusOnTab, true);
            compare(expandArea.Accessible.role, Accessible.Button);
            compare(expandTile.Accessible.role, Accessible.CheckBox);

            // SettingsView Escape emits closeRequested when search is empty and not drilldown
            settingsView.visible = true;
            let closed = 0;
            const onClose = function() { closed++; };
            settingsView.closeRequested.connect(onClose);
            settingsView.forceActiveFocus();
            wait(10);
            keyClick(Qt.Key_Escape);
            compare(closed, 1);
            settingsView.closeRequested.disconnect(onClose);
            settingsView.visible = false;

            // OSK wiring and reserve static checks
            const shellSrc = _readRelativeFile("../../shell/shell.qml");
            verify(shellSrc.indexOf("PolkitDialog {") >= 0);
            verify(shellSrc.indexOf("ClipboardPanel {") >= 0);
            verify(shellSrc.indexOf("caldavService: calDavSvc") >= 0);
            verify(shellSrc.indexOf("if (!ws || ws.id !== homeWs) return false;") >= 0);

            const polkitSrc = _readRelativeFile("../../shell/surfaces/PolkitDialog.qml");
            verify(polkitSrc.indexOf("property var oskAutoService: null") >= 0);
            verify(polkitSrc.indexOf("setShellInputFocused") >= 0);
            verify(polkitSrc.indexOf("Math.min(parent.width - 32") >= 0);

            const clipSrc = _readRelativeFile("../../shell/surfaces/ClipboardPanel.qml");
            verify(clipSrc.indexOf("property var oskAutoService: null") >= 0);
            verify(clipSrc.indexOf("setShellInputFocused") >= 0);

            const noteSrc = _readRelativeFile("../../shell/surfaces/QuickNotePanel.qml");
            verify(noteSrc.indexOf("_oskReserve") >= 0);
            verify(noteSrc.indexOf("メモを入力...") >= 0);

            const layoutSrc = _readRelativeFile("../../shell/surfaces/settings/ShellLayoutPage.qml");
            verify(layoutSrc.indexOf("readonly property int btnSize: Profile.isTablet ? 44 : 30") >= 0);
            verify(layoutSrc.indexOf("narrowWrap") >= 0);

            const lockSrc = _readRelativeFile("../../shell/surfaces/LockScreen.qml");
            verify(lockSrc.indexOf("18 + Profile.navBarHeight") >= 0);
            verify(lockSrc.indexOf("lockCoverCardsFlick") >= 0);

            const appPageSrc = _readRelativeFile("../../shell/surfaces/settings/AppearancePage.qml");
            verify(appPageSrc.indexOf("コーナースタイル (レガシー)") >= 0);
            verify(appPageSrc.indexOf("サーフェス不透明度 (レガシー)") >= 0);
        }
    }
}
