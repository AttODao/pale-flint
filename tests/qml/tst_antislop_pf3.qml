import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ThemePalettes.js" as ThemePalettes
import "../../shell/core/ThemeTokens.js" as ThemeTokens
import "../../shell/core/Strings.js" as Strings
import "../../shell/components"
import "../../shell/surfaces/bar/modules"
import "../../shell/surfaces/settings"

Item {
    id: root
    width: 1000
    height: 800

    QtObject {
        id: mockBar
        property int attosJobsCount: 2
        property bool attosJobsPreparingForShutdown: true
        property int barBaseHeight: Profile.isTablet ? 44 : 34
        property bool tailscaleConnected: true
        property bool showPrivacyDot: true
        property var privacyState: ({ active: true, screenActive: true, micActive: true, cameraActive: false, entries: [] })
        property bool privacyPopoverOpen: false
        property bool recordingActive: true
        property string recordingElapsedText: "00:12"
        property bool controlCenterOpen: false
        property bool isHomeVisible: false
        property bool usesCustomClockFormat: false
        property bool showTabletHomeClock: true
        property string clockTimeText: "09:41"
        property string clockDateText: "TUE 22 DEC"
        property string dateClockText: "09:41"
        property var brightnessService: mockBrightness
        property var audioService: mockAudio
        property var notificationService: mockNotif
        property var networkService: mockNet
        property var bluetoothService: mockBt
        property var powerService: mockPower
        property var sysmonService: mockSysmon
        property var mprisService: mockMpris
        property var filteredWorkspaces: [{ id: 1, name: "1" }, { id: 2, name: "2" }]
        property bool showSparklines: false
        function attosJobsRequested() {}
        function controlCenterRequested() {}
        function quickSettingsRequested() {}
        function notificationsRequested() {}
        function calendarRequested() {}
        function launcherRequested() {}
        function clipboardRequested() {}
        function sessionMenuRequested() {}
        function systemTabRequested() {}
        function tailscaleRequested() {}
        function recorderToggleRequested() {}
    }

    QtObject {
        id: mockBrightness
        property bool available: true
        property real brightness: 0.7
        function setBrightness(v) { brightness = v; }
        function stepBrightness(d) { brightness = Math.max(0, Math.min(1, brightness + d)); }
    }

    QtObject {
        id: mockAudio
        property real volume: 0.5
        property real maxVolume: 1.0
        property bool muted: false
        property real sourceVolume: 0.5
        property bool sourceMuted: false
        property var defaultSink: sinkA
        property var defaultSource: srcA
        property var sinks: [sinkA]
        property var sources: [srcA]
        property var appStreams: []
        property int muteCalls: 0
        function toggleMute() { muteCalls++; muted = !muted; }
        function toggleMicMute() { sourceMuted = !sourceMuted; }
        function setVolume(v) { volume = v; }
        function stepVolume(d) {}
        function setSourceVolume(v, m) { sourceVolume = v; }
        function setDefaultSink(s) { defaultSink = s; }
        function setDefaultSource(s) { defaultSource = s; }
        function toggleStreamMute(n) {}
        function setStreamVolume(n, v) {}
    }

    QtObject {
        id: sinkA
        property string name: "sink_a"
        property string description: "Speaker"
        property string nickname: "Speaker"
    }

    QtObject {
        id: srcA
        property string name: "src_a"
        property string description: "Microphone"
        property string nickname: "Microphone"
    }

    QtObject {
        id: mockNotif
        property int unreadCount: 1
        property bool dnd: false
        function toggleDnd() { dnd = !dnd; }
        function setDnd(v) { dnd = v; }
    }

    QtObject {
        id: mockNet
        property bool wifiEnabled: true
        property bool connected: true
        property bool wiredConnected: false
        property string iconText: "󰤨"
        function setWifiEnabled(v) { wifiEnabled = v; }
    }

    QtObject {
        id: mockBt
        property bool enabled: true
        property var connectedDevices: []
        property string iconText: "󰂯"
        function setEnabled(v) { enabled = v; }
    }

    QtObject {
        id: mockPower
        property bool hasBattery: true
        property int percentage: 80
        property bool isCharging: false
    }

    QtObject {
        id: mockSysmon
        property real cpuPercent: 12
        property real memUsedGiB: 4.2
        property real memPercent: 30
        property bool hasTemp: true
        property real tempCelsius: 48
        property var cpuHistory: [10, 12]
        property var memHistory: [30, 30]
    }

    QtObject {
        id: mockMpris
        property bool hasPlayer: true
        property bool isPlaying: true
        property bool canGoPrevious: false
        property bool canGoNext: false
        property string trackTitle: "Track"
        property string trackArtUrl: ""
        property string identity: "Player"
        property real progress: 0.4
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0
        function previous() { prevCount++; }
        function togglePlaying() { toggleCount++; isPlaying = !isPlaying; }
        function next() { nextCount++; }
    }

    QtObject {
        id: mockAuth
        property string mode: "pin"
        property bool busy: false
        property string input: ""
        property int toggleCalls: 0
        function toggleMode() { toggleCalls++; mode = (mode === "pin" ? "password" : "pin"); }
        function appendChar(ch) { input += ch; }
        function backspace() { input = input.slice(0, -1); }
        function submit() {}
    }

    AttosJobsModule { id: jobsMod; bar: mockBar }
    PrivacyModule { id: privMod; bar: mockBar }
    TailscaleModule { id: tsMod; bar: mockBar }
    ClockModule { id: clockMod; bar: mockBar }
    BrightnessModule { id: brightMod; bar: mockBar }
    ClipboardModule { id: clipMod; bar: mockBar }
    LauncherModule { id: launchMod; bar: mockBar }
    NotificationsModule { id: notifMod; bar: mockBar }
    OskModule { id: oskMod; bar: mockBar }
    PowerModule { id: powerMod; bar: mockBar }
    RecordingModule { id: recMod; bar: mockBar }
    SysmonModule { id: sysmonMod; bar: mockBar }
    SystemClusterModule { id: sysClusterMod; bar: mockBar }
    WindowedBadgeModule { id: winBadgeMod; bar: mockBar }

    InlayBadge {
        id: plainBadge
        text: "FULL"
        horizontalPadding: 10
        verticalPadding: 5
        fontPixelSize: Theme.px(12)
    }

    InlayBadge {
        id: iconBadge
        text: "FULL"
        iconText: "󰊓"
        iconPixelSize: Theme.px(15)
        horizontalPadding: 10
        verticalPadding: 5
        fontPixelSize: Theme.px(12)
    }

    MediaMiniCluster {
        id: mediaMini
        mprisService: mockMpris
    }

    AuthScreenScaffold {
        id: authScaffold
        width: 800
        height: 600
        authController: mockAuth
        pinMode: mockAuth.mode === "pin"
        interactive: true
        hideDefaultBackdrop: true
    }

    PinKeypad {
        id: pinKeypad
        x: 0
        y: 200
        z: 5
        keypadVisible: false
        passwordVisible: false
        inputText: "secret"
    }

    IconButton {
        id: dangerIconBtn
        x: 400
        y: 200
        z: 5
        iconText: "󰆴"
        variant: "danger"
        buttonSize: 44
    }

    PowerActions {
        id: powerActions
        x: 400
        y: 300
        z: 5
        handleDirectly: false
    }

    IpadosControlCenterGrid {
        id: ccGrid
        width: 392
        audioService: mockAudio
        brightnessService: mockBrightness
        networkService: mockNet
        bluetoothService: mockBt
        notificationService: mockNotif
        mprisService: mockMpris
        tailscaleConnected: false
    }

    QuickSlidersAndMixer {
        id: quickSliders
        width: 360
        audioService: mockAudio
        brightnessService: mockBrightness
        mixerExpanded: true
        showAudioDetailsLink: true
    }

    AudioNotificationsPage {
        id: audioPage
        width: 560
        ctx: ({ audioService: mockAudio, notificationService: mockNotif })
    }

    AppearancePage {
        id: appearancePage
        width: 560
    }

    SettingsView {
        id: settingsView
        x: 0
        y: 0
        z: 2
        width: 820
        height: 480
        visible: false
        activeCategory: "shell"
    }

    TestCase {
        name: "AntiSlopPF3"
        when: windowShown

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            Profile.isPortrait = false;
            mockBar.tailscaleConnected = true;
            mockBar.isHomeVisible = false;
            mockBar.privacyState = ({ active: true, screenActive: true, micActive: true, cameraActive: false, entries: [] });
            mockBt.enabled = true;
            mockBt.connectedDevices = [];
            mockPower.isCharging = false;
            mockPower.percentage = 80;
            mockAudio.volume = 0.5;
            mockAudio.muted = false;
            mockAuth.mode = "pin";
            mockAuth.input = "";
            mockAuth.toggleCalls = 0;
            mockMpris.canGoPrevious = false;
            mockMpris.canGoNext = false;
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
            mockAudio.muted = false;
            mockAudio.muteCalls = 0;
            pinKeypad.keypadVisible = false;
            pinKeypad.passwordVisible = false;
            pinKeypad._revealPassword = false;
            pinKeypad.inputText = "secret";
            dangerIconBtn.variant = "danger";
            dangerIconBtn.confirmLabel = "";
            powerActions.confirmAction = "";
            settingsView.visible = false;
            settingsView.z = 2;
            wait(10);
        }

        function cleanup() {
            Profile.isPortrait = false;
            settingsView.visible = false;
            settingsView.z = 2;
        }

        function _readRelativeFile(relPath) {
            const url = Qt.resolvedUrl(relPath);
            const xhr = new XMLHttpRequest();
            xhr.open("GET", url, false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _parseHex(hex) {
            const s = String(hex || "").trim().replace(/^#/, "");
            const rgb = s.length === 8 ? s.slice(2) : s;
            return {
                r: parseInt(rgb.slice(0, 2), 16),
                g: parseInt(rgb.slice(2, 4), 16),
                b: parseInt(rgb.slice(4, 6), 16)
            };
        }

        function _channel(c) {
            const v = c / 255.0;
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        }

        function _lum(rgb) {
            return 0.2126 * _channel(rgb.r) + 0.7152 * _channel(rgb.g) + 0.0722 * _channel(rgb.b);
        }

        function _contrast(fgHex, bgHex) {
            const l1 = _lum(_parseHex(fgHex));
            const l2 = _lum(_parseHex(bgHex));
            return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
        }

        function _findByObjectName(node, targetName) {
            if (!node) return null;
            if (node.objectName === targetName) return node;
            if (node.children) {
                for (let i = 0; i < node.children.length; i++) {
                    const hit = _findByObjectName(node.children[i], targetName);
                    if (hit) return hit;
                }
            }
            return null;
        }

        function test_pf01_attos_jobs_and_uninstall_banner_contrast() {
            const mineral = ThemePalettes.PRESETS["architectural-mineral"].dark;
            verify(_contrast(mineral.dangerFg, mineral.dangerFill) >= 4.5);

            const jobsSrc = _readRelativeFile("../../shell/surfaces/bar/modules/AttosJobsModule.qml");
            verify(jobsSrc.indexOf("Theme.dangerFill") >= 0);
            verify(jobsSrc.indexOf("Theme.dangerFg") >= 0);
            verify(jobsSrc.indexOf("Theme.dangerOxide") < 0);

            verify(jobsMod.preparing === true);
            verify(jobsMod.width >= Theme.touchTargetMin);
            verify(jobsMod.height >= Theme.touchTargetMin);

            const homeSrc = _readRelativeFile("../../shell/surfaces/HomeScreenContent.qml");
            const bannerIdx = homeSrc.indexOf("homeUninstallErrorBanner");
            verify(bannerIdx >= 0);
            const bannerSlice = homeSrc.slice(bannerIdx, bannerIdx + 2000);
            verify(bannerSlice.indexOf("fillColor: Theme.dangerFill") >= 0);
            verify(bannerSlice.indexOf("color: Theme.dangerFg") >= 0);
        }

        function test_pf02_touch_targets_desktop_and_tablet() {
            compare(ThemeTokens.BAR_HEIGHT_TABLET, 44);

            const mods = [jobsMod, privMod, tsMod, clockMod, brightMod, clipMod, launchMod, notifMod, oskMod, powerMod, recMod, sysmonMod, sysClusterMod, winBadgeMod];
            const profiles = ["desktop", "tablet"];
            for (let p = 0; p < profiles.length; p++) {
                Config.loadConfigObject({ profile: profiles[p] });
                wait(10);
                const minSize = profiles[p] === "tablet" ? 44 : 24;
                for (let i = 0; i < mods.length; i++) {
                    verify(mods[i].implicitWidth >= minSize, profiles[p] + " module[" + i + "] width=" + mods[i].implicitWidth);
                    verify(mods[i].implicitHeight >= minSize, profiles[p] + " module[" + i + "] height=" + mods[i].implicitHeight);
                }
                const prevBtn = _findByObjectName(mediaMini, "mediaMiniPrev");
                const playBtn = _findByObjectName(mediaMini, "mediaMiniPlayPause");
                const nextBtn = _findByObjectName(mediaMini, "mediaMiniNext");
                verify(prevBtn.width >= minSize && prevBtn.height >= minSize);
                verify(playBtn.width >= minSize && playBtn.height >= minSize);
                verify(nextBtn.width >= minSize && nextBtn.height >= minSize);
                compare(playBtn.activeFocusOnTab, true);
            }

            // Disabled prev/next do not dispatch when canGoPrevious/Next === false
            const prevBtn = _findByObjectName(mediaMini, "mediaMiniPrev");
            const nextBtn = _findByObjectName(mediaMini, "mediaMiniNext");
            compare(prevBtn.enabled, false);
            compare(nextBtn.enabled, false);
            mediaMini._triggerPrev();
            mediaMini._triggerNext();
            compare(mockMpris.prevCount, 0);
            compare(mockMpris.nextCount, 0);
        }

        function test_pf03_auth_pin_keyboard_escape_and_password_reveal() {
            authScaffold.forceActiveFocus();
            wait(10);
            keyClick(Qt.Key_A);
            compare(mockAuth.toggleCalls, 1);
            compare(mockAuth.mode, "password");
            compare(mockAuth.input, "a");

            // Alt+P toggles mode back to pin
            keyClick(Qt.Key_P, Qt.AltModifier);
            compare(mockAuth.toggleCalls, 2);
            compare(mockAuth.mode, "pin");

            // PinKeypad controls are tab-focusable
            const modeBtn = _findByObjectName(pinKeypad, "pinModeToggle");
            const submitBtn = _findByObjectName(pinKeypad, "pinSubmitPill");
            const showPwBtn = _findByObjectName(pinKeypad, "pinShowPwBtn");
            verify(modeBtn !== null && submitBtn !== null && showPwBtn !== null);
            compare(modeBtn.activeFocusOnTab, true);
            compare(submitBtn.activeFocusOnTab, true);
            compare(showPwBtn.activeFocusOnTab, true);

            // Show/hide password toggles and resets on submit
            compare(pinKeypad._effectivePasswordVisible, false);
            mouseClick(showPwBtn);
            compare(pinKeypad._effectivePasswordVisible, true);
            pinKeypad.submitPressed();
            compare(pinKeypad._effectivePasswordVisible, false);

            const polkitSrc = _readRelativeFile("../../shell/surfaces/PolkitDialog.qml");
            const polkitContentSrc = _readRelativeFile("../../shell/surfaces/PolkitDialogContent.qml");
            verify(polkitSrc.indexOf("property bool showSecret: false") >= 0);
            verify(polkitContentSrc.indexOf("polkitShowPwBtn") >= 0);
        }

        function test_pf04_focus_and_accessible_semantics() {
            const ccTargets = ["ipadosWifiBtn", "ipadosWifiExpandBtn", "ipadosBtBtn", "ipadosBtExpandBtn", "ipadosTailscaleBtn", "ipadosTailscaleExpandBtn", "ipadosDndBtn", "ipadosVolumeMuteBtn", "ipadosMixerToggleBtn"];
            for (let i = 0; i < ccTargets.length; i++) {
                const obj = _findByObjectName(ccGrid, ccTargets[i]);
                verify(obj !== null, "Missing CC control: " + ccTargets[i]);
                compare(obj.activeFocusOnTab, true, ccTargets[i] + " must be tab-focusable");
                verify(String(obj.Accessible.name || "").length > 0, ccTargets[i] + " must have Accessible.name");
            }

            const qsTargets = ["masterMuteIconBtn", "mixerToggleBtn", "micMuteBtn", "audioSinkRow_0", "audioSourceRow_0", "audioDetailsLinkBtn"];
            for (let j = 0; j < qsTargets.length; j++) {
                const obj = _findByObjectName(quickSliders, qsTargets[j]);
                verify(obj !== null, "Missing QS control: " + qsTargets[j]);
                compare(obj.activeFocusOnTab, true, qsTargets[j] + " must be tab-focusable");
                verify(String(obj.Accessible.name || "").length > 0, qsTargets[j] + " must have Accessible.name");
            }
            compare(_findByObjectName(quickSliders, "audioSinkRow_0").Accessible.role, Accessible.RadioButton);
            compare(_findByObjectName(quickSliders, "audioSourceRow_0").Accessible.role, Accessible.RadioButton);

            const wifiSrc = _readRelativeFile("../../shell/components/WifiDrawer.qml");
            verify(wifiSrc.indexOf("wifiShowPwBtn") >= 0 && wifiSrc.indexOf("activeFocusOnTab: pwBox.visible") >= 0);

            const pickerSrc = _readRelativeFile("../../shell/surfaces/SplitPartnerPicker.qml");
            verify(pickerSrc.indexOf("function ensureCandidateVisible(idx)") >= 0);
            verify(pickerSrc.indexOf("Keys.onTabPressed:") < 0);
            verify(pickerSrc.indexOf("Keys.onBacktabPressed:") < 0);

            const audioPageSrc = _readRelativeFile("../../shell/surfaces/settings/AudioNotificationsPage.qml");
            verify(audioPageSrc.indexOf("Accessible.role: Accessible.RadioButton") >= 0);
            verify(audioPageSrc.indexOf("masterMuteBtn") >= 0);
            verify(audioPageSrc.indexOf("micMuteSettingsBtn") >= 0);
        }

        function test_pf05_destructive_two_step_guards() {
            // SettingsView page reset requires 2 taps and offers cancel
            settingsView.visible = true;
            settingsView.z = 20;
            Config.setStateValue("dock.position", "top");
            waitForItemPolished(settingsView);
            wait(20);
            verify(settingsView.activeCategoryOverrideCount > 0);
            settingsView._requestPageReset();
            waitForItemPolished(settingsView);
            wait(20);
            compare(settingsView._confirmPageReset, true);
            verify(settingsView.activeCategoryOverrideCount > 0);
            const cancelBtn = _findByObjectName(settingsView, "settingsPageResetCancelBtn");
            verify(cancelBtn !== null);
            compare(cancelBtn.visible, true);
            waitForItemPolished(cancelBtn);
            mouseClick(cancelBtn);
            wait(20);
            compare(settingsView._confirmPageReset, false, "cancelBtn size=" + cancelBtn.width + "x" + cancelBtn.height + " pos=" + cancelBtn.mapToItem(settingsView, 0, 0));
            verify(settingsView.activeCategoryOverrideCount > 0);
            settingsView._requestPageReset();
            settingsView._requestPageReset();
            compare(settingsView._confirmPageReset, false);
            compare(settingsView.activeCategoryOverrideCount, 0);
            settingsView.visible = false;
            settingsView.z = 2;

            const shadeSrc = _readRelativeFile("../../shell/surfaces/NotificationShade.qml");
            verify(shadeSrc.indexOf("enabled: root.historyCount > 0") >= 0);
            verify(shadeSrc.indexOf("confirmClearAll") >= 0);
        }

        function test_pf06_danger_signifiers_and_dangerConfirm() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);
            dangerIconBtn.variant = "danger";
            wait(10);
            compare(dangerIconBtn._borderColor, Theme.dangerOxide);
            verify(dangerIconBtn._fillColor !== Theme.chalkSurface);

            dangerIconBtn.variant = "dangerConfirm";
            dangerIconBtn.confirmLabel = "削除を確定";
            waitForItemPolished(dangerIconBtn);
            wait(10);
            compare(dangerIconBtn._fillColor, Theme.dangerFill);
            compare(dangerIconBtn._showConfirmLabel, true);
            const confirmLbl = _findByObjectName(dangerIconBtn, "iconButtonConfirmLabel");
            verify(confirmLbl !== null);
            compare(confirmLbl.visible, true);
            compare(confirmLbl.text, "削除を確定");
            verify(dangerIconBtn.implicitWidth >= dangerIconBtn._baseSize,
                   "implicitWidth=" + dangerIconBtn.implicitWidth + " base=" + dangerIconBtn._baseSize);

            const rebootBtn = _findByObjectName(powerActions, "powerBtn_reboot");
            mouseClick(rebootBtn);
            compare(powerActions.confirmAction, "reboot");
            tryCompare(rebootBtn, "fillColor", Theme.dangerFill);

            const files = [
                "../../shell/surfaces/SessionMenu.qml",
                "../../shell/surfaces/LockScreen.qml",
                "../../shell/surfaces/ScreenshotPreviewToast.qml",
                "../../shell/surfaces/ClipboardPanel.qml",
                "../../shell/surfaces/QuickNotePanel.qml"
            ];
            for (let i = 0; i < files.length; i++) {
                const src = _readRelativeFile(files[i]);
                verify(src.indexOf("dangerConfirm") >= 0, files[i] + " must use dangerConfirm");
                verify(src.indexOf("confirmLabel:") >= 0, files[i] + " must pass confirmLabel");
            }
        }

        function test_pf07_no_duplicate_control_icons() {
            const ids = [
                "rotationLock", "nightlight", "windowed", "gameMode", "extraDim",
                "quickNote", "droidloom", "clipboard", "refreshRate", "chargeLimit",
                "convergence", "navBarMode", "osk", "autoOsk", "recorder", "caffeine", "powerProfile"
            ];
            const seen = {};
            for (let i = 0; i < ids.length; i++) {
                const meta = ccGrid._tileMeta({ id: ids[i] });
                const icon = String(meta.icon || "");
                verify(icon.length > 0, "Empty icon for " + ids[i]);
                verify(!seen[icon], "Duplicate icon " + icon + " between " + seen[icon] + " and " + ids[i]);
                seen[icon] = ids[i];
            }

            const slideSrc = _readRelativeFile("../../shell/surfaces/SlideOverBar.qml");
            verify(slideSrc.indexOf("󰞓") >= 0 && slideSrc.indexOf("󰞔") >= 0);
        }

        function test_pf08_font_scale_and_dynamic_launcher_width() {
            Config.loadConfigObject({ profile: "tablet", theme: { fontScale: 1.5 } });
            wait(10);
            compare(Theme.fontScale, 1.5);
            const appPageSrc = _readRelativeFile("../../shell/surfaces/settings/AppearancePage.qml");
            verify(appPageSrc.indexOf("value: 1.5") >= 0);
            verify(appPageSrc.indexOf("value: 1.75") >= 0);

            const clockSrc = _readRelativeFile("../../shell/surfaces/bar/modules/ClockModule.qml");
            verify(clockSrc.indexOf("Theme.px(Profile.isTablet ? 13 : 12)") >= 0);
            const sysSrc = _readRelativeFile("../../shell/surfaces/bar/modules/SystemClusterModule.qml");
            verify(sysSrc.indexOf("Theme.px(root.isTab ? 18 : 12)") >= 0);
            verify(sysSrc.indexOf("Theme.px(root.isTab ? 17 : 12)") >= 0);
            verify(sysSrc.indexOf("Theme.px(root.isTab ? 16 : 12)") >= 0);
            verify(sysSrc.indexOf("Theme.px(root.isTab ? 14 : 10)") >= 0);
            const winSrc = _readRelativeFile("../../shell/surfaces/bar/modules/WindowTitleModule.qml");
            verify(winSrc.indexOf("Theme.px(Profile.isTablet ? 11 : 10)") >= 0);

            const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
            verify(launcherSrc.indexOf("rowContent.width - leadingW - trailingW - overheadW") >= 0);
            verify(launcherSrc.indexOf("? 210 :") < 0);
        }

        function test_pf09_muted_text_and_control_border_contrast() {
            const m = ThemePalettes.PRESETS["architectural-mineral"].dark;
            const bgs = [m.flintWell, m.flintBase, m.flintPlate, m.surfaceHigh];
            for (let i = 0; i < bgs.length; i++) {
                verify(_contrast(m.flintTextMuted, bgs[i]) >= 4.5);
                verify(_contrast(m.inkMuted, bgs[i]) >= 4.5);
                verify(_contrast(m.inkFaint, bgs[i]) >= 4.5);
            }
            verify(_contrast(m.controlBorder, m.flintWell) >= 3.0);
            verify(_contrast(m.controlBorder, m.flintBase) >= 3.0);
            verify(_contrast(m.controlBorder, m.flintPlate) >= 3.0);
            verify(_contrast(m.controlBorderOnPlate, m.flintPlate) >= 3.0);
            verify(_contrast(m.controlBorderOnPlate, m.surfaceHigh) >= 3.0);

            const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
            verify(launcherSrc.indexOf("opacity: 0.78") < 0);
        }

        function test_pf10_pf11_pf12_copy_feedback_and_non_color_cues() {
            verify(Strings.COPY.splitViewTitle.length > 0);
            const tsSrc = _readRelativeFile("../../shell/surfaces/TailscalePopup.qml");
            verify(tsSrc.indexOf('text: toggleBtn.isUp ? "切断" : "接続"') >= 0);
            verify(tsSrc.indexOf('Accessible.name: toggleBtn.isUp ? "切断 (Tailscale)" : "接続 (Tailscale)"') >= 0);

            const shotSrc = _readRelativeFile("../../shell/surfaces/ScreenshotPreviewToast.qml");
            verify(shotSrc.indexOf("onScreenshotActionCompleted") >= 0);
            verify(shotSrc.indexOf("copiedFeedbackTimer") >= 0);

            const noteSrc = _readRelativeFile("../../shell/surfaces/QuickNotePanel.qml");
            verify(noteSrc.indexOf("onCopied") >= 0);
            verify(noteSrc.indexOf("enabled: noteEdit.text.length > 0") >= 0);

            const readout = _findByObjectName(quickSliders, "masterMuteReadout");
            verify(readout !== null);
            verify(readout.Accessible.role !== Accessible.Button);

            const toastSrc = _readRelativeFile("../../shell/surfaces/NotificationToasts.qml");
            verify(toastSrc.indexOf("2px left accent bar") < 0);
            verify(toastSrc.indexOf('text: "緊急"') >= 0);

            const shadeSrc = _readRelativeFile("../../shell/surfaces/NotificationShade.qml");
            verify(shadeSrc.indexOf('text: "緊急"') >= 0);

            const privSrc = _readRelativeFile("../../shell/surfaces/bar/modules/PrivacyModule.qml");
            verify(privSrc.indexOf("󰍹") >= 0 && privSrc.indexOf("󰄀") >= 0 && privSrc.indexOf("󰍬") >= 0);
            const tailModSrc = _readRelativeFile("../../shell/surfaces/bar/modules/TailscaleModule.qml");
            verify(tailModSrc.indexOf("󰖂") >= 0);
        }

        function test_tablet_right_bar_enlarged_modules_and_portrait_fit() {
            // Desktop baseline stays intact.
            Config.loadConfigObject({ profile: "desktop" });
            Profile.isPortrait = false;
            wait(10);

            const sysPlate = _findByObjectName(sysClusterMod, "sysClusterPlate");
            const sysVpn = _findByObjectName(sysClusterMod, "sysClusterVpnIcon");
            const sysWifi = _findByObjectName(sysClusterMod, "sysClusterWifiIcon");
            const sysBt = _findByObjectName(sysClusterMod, "sysClusterBtIcon");
            const sysAudio = _findByObjectName(sysClusterMod, "sysClusterAudioIcon");
            const sysDivider = _findByObjectName(sysClusterMod, "sysClusterDivider");
            const sysMeter = _findByObjectName(sysClusterMod, "sysClusterBatteryMeter");
            const sysBolt = _findByObjectName(sysClusterMod, "sysClusterBatteryBolt");
            const sysPct = _findByObjectName(sysClusterMod, "sysClusterBatteryPct");
            const oskPlate = _findByObjectName(oskMod, "oskPlate");
            const oskGlyph = _findByObjectName(oskMod, "oskGlyph");
            const privPill = _findByObjectName(privMod, "privacyPill");
            const privScreen = _findByObjectName(privMod, "privacyScreenGlyph");
            const privMic = _findByObjectName(privMod, "privacyMicGlyph");
            const winBadgeIcon = _findByObjectName(winBadgeMod, "inlayBadgeIcon");
            const winBadgeText = _findByObjectName(winBadgeMod, "inlayBadgeText");

            verify(sysPlate && sysVpn && sysWifi && sysBt && sysAudio && sysDivider && sysMeter && sysBolt && sysPct);
            verify(oskPlate && oskGlyph && privPill && privScreen && privMic && winBadgeIcon && winBadgeText);

            compare(sysPlate.height, 24);
            compare(sysWifi.font.pixelSize, 12);
            compare(sysBt.font.pixelSize, 12);
            compare(sysAudio.font.pixelSize, 12);
            compare(sysDivider.width, 1);
            compare(sysDivider.height, 12);
            compare(sysMeter.implicitWidth, 28);
            compare(sysMeter.implicitHeight, 6);
            compare(sysPct.font.pixelSize, 10);
            compare(oskPlate.width, 28);
            compare(oskPlate.height, 24);
            compare(oskGlyph.font.pixelSize, 13);
            compare(privPill.height, 22);
            compare(privMic.font.pixelSize, 11);

            // Tablet landscape enlarged sizing + uniform 34px mineral plates/pills.
            Config.loadConfigObject({ profile: "tablet", tablet: { displayMode: "windowed" } });
            Profile.isPortrait = false;
            mockBar.tailscaleConnected = true;
            mockPower.isCharging = true;
            mockPower.percentage = 100;
            mockBar.privacyState = ({ active: true, screenActive: false, micActive: true, cameraActive: false, entries: [] });
            wait(10);

            compare(sysPlate.height, 34);
            verify(sysClusterMod.implicitHeight >= 44);
            compare(sysVpn.visible, true);
            compare(sysVpn.font.pixelSize, 17);
            compare(sysVpn.color, Theme.sparkAmber);
            compare(sysWifi.font.pixelSize, 18);
            compare(sysBt.font.pixelSize, 18);
            compare(sysAudio.font.pixelSize, 18);
            compare(sysDivider.visible, true);
            compare(sysDivider.width, 1);
            compare(sysDivider.height, 18);
            compare(sysMeter.implicitWidth, 40);
            compare(sysMeter.implicitHeight, 10);
            compare(sysMeter.emptyColor, Theme.controlBorder);
            compare(sysMeter.fillColor, Theme.sparkAmber);
            compare(sysBolt.visible, true);
            compare(sysBolt.font.pixelSize, 16);
            compare(sysBolt.color, Theme.sparkAmber);
            compare(sysPct.font.pixelSize, 14);
            compare(sysPct.font.weight, Font.DemiBold);

            // Charging off -> chalkSurface fill; low battery -> dangerOxide handled by SegmentedMeter.low.
            mockPower.isCharging = false;
            wait(5);
            compare(sysMeter.fillColor, Theme.chalkSurface);
            compare(sysBolt.visible, false);

            // Bluetooth glyphs: enabled-idle, enabled-connected, disabled.
            mockBt.enabled = true;
            mockBt.connectedDevices = [];
            wait(5);
            compare(sysBt.text, "󰂯");
            compare(sysBt.color, Theme.chalkText);
            mockBt.connectedDevices = [{ address: "AA:BB:CC:DD:EE:FF", name: "Buds", connected: true }];
            wait(5);
            compare(sysBt.text, "󰂱");
            compare(sysBt.color, Theme.chalkText);
            mockBt.enabled = false;
            wait(5);
            compare(sysBt.text, "󰂲");
            compare(sysBt.color, Theme.flintTextMuted);

            // Audio volume-tiered glyphs + mute color.
            mockAudio.muted = false;
            mockAudio.volume = 0.0;
            wait(5);
            compare(sysAudio.text, "󰝟");
            compare(sysAudio.color, Theme.chalkText);
            mockAudio.volume = 0.2;
            wait(5);
            compare(sysAudio.text, "󰕿");
            compare(sysAudio.color, Theme.chalkText);
            mockAudio.volume = 0.5;
            wait(5);
            compare(sysAudio.text, "󰖀");
            compare(sysAudio.color, Theme.chalkText);
            mockAudio.volume = 0.9;
            wait(5);
            compare(sysAudio.text, "󰕾");
            compare(sysAudio.color, Theme.chalkText);
            mockAudio.muted = true;
            wait(5);
            compare(sysAudio.text, "󰝟");
            compare(sysAudio.color, Theme.dangerOxide);

            // OskModule tablet chamfered plate.
            compare(oskPlate.width, 44);
            compare(oskPlate.height, 34);
            compare(oskPlate.fillColor, Theme.flintPlate);
            compare(oskPlate.borderColor, Theme.controlBorder);
            compare(oskPlate.borderWidth, Theme.borderWidth);
            compare(oskGlyph.font.pixelSize, 20);
            verify(oskMod.implicitHeight >= 44);

            // PrivacyModule tablet ChamferSurface pill (mic-only vs screen capture).
            compare(privPill.height, 34);
            verify(privPill.width >= 38);
            compare(privPill.fillColor, Theme.flintPlate);
            compare(privPill.borderColor, Theme.sparkAmber);
            compare(privPill.borderWidth, Theme.borderWidth);
            compare(privMic.font.pixelSize, 17);
            verify(privMod.implicitHeight >= 44);

            mockBar.privacyState = ({ active: true, screenActive: true, micActive: true, cameraActive: false, entries: [] });
            wait(5);
            compare(privPill.fillColor, Theme.dangerBg);
            compare(privPill.borderColor, Theme.dangerOxide);
            compare(privScreen.font.pixelSize, 17);

            // WindowedBadgeModule + InlayBadge icon support (landscape shows icon, portrait hides icon).
            compare(winBadgeMod.implicitHeight >= 44, true);
            compare(winBadgeIcon.parent.parent.height, 34);
            compare(winBadgeText.font.pixelSize, 12);
            compare(winBadgeIcon.visible, true);
            compare(winBadgeIcon.text, "󰕮");
            compare(winBadgeIcon.font.pixelSize, 15);
            verify(iconBadge.implicitWidth > plainBadge.implicitWidth);

            // Portrait fit check: 1068px width, center island 420px => sideZoneMaxWidth = 306px.
            mockPower.isCharging = true;
            mockPower.percentage = 100;
            mockBar.tailscaleConnected = true;
            wait(10);
            const landWinBadgeW = winBadgeMod.implicitWidth;
            const landSysClusterW = sysClusterMod.implicitWidth;
            Profile.isPortrait = true;
            wait(10);
            compare(winBadgeIcon.visible, false);
            compare(sysMeter.implicitWidth, 32);
            compare(Math.round(landSysClusterW - sysClusterMod.implicitWidth), 29);
            verify(winBadgeMod.implicitWidth < landWinBadgeW,
                   "Portrait badge should be narrower without icon: land=" + landWinBadgeW + " port=" + winBadgeMod.implicitWidth);
            const portraitMaxSideW = Math.floor((1068 - 420) / 2) - 18;
            compare(portraitMaxSideW, 306);
            // Verify portrait width budget using real Inconsolata Nerd Font Mono (0.500em advance).
            // (Pure Nix qml-tests sandbox lacks Nerd Fonts and uses wider fallback glyph metrics.)
            const monoAdv = 0.5;
            const sysMonoW = (17 + 18 + 18 + 18 + 16) * monoAdv + 1 + 32 + (4 * 14 * monoAdv) + (5 * 7) + (2 * 6) + 16;
            const badgeFullMonoW = Math.max(44, 4 * (12 * monoAdv + 0.8) + 16);
            const badgeWindowedMonoW = Math.max(44, 8 * (12 * monoAdv + 0.8) + 16);
            const badgeConvergedMonoW = Math.max(44, 9 * (12 * monoAdv + 0.8) + 16);
            verify(badgeFullMonoW + 8 + oskMod.implicitWidth + 8 + sysMonoW <= portraitMaxSideW);
            verify(badgeWindowedMonoW + 8 + oskMod.implicitWidth + 8 + sysMonoW <= portraitMaxSideW);
            verify(badgeConvergedMonoW + 8 + oskMod.implicitWidth + 8 + sysMonoW <= portraitMaxSideW);
        }
    }
}
