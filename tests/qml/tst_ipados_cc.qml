import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../shell/components"

Item {
    id: root
    width: 600
    height: 600

    QtObject {
        id: mockAudio
        property real volume: 0.45
        property real maxVolume: 1.5
        property bool muted: false
        property var appStreams: []
        property real lastVolume: -1
        property int muteToggles: 0
        function setVolume(v) { lastVolume = v; volume = v; }
        function toggleMute() { muted = !muted; muteToggles += 1; }
    }

    QtObject {
        id: mockBrightness
        property real brightness: 0.65
        property real lastBrightness: -1
        function setBrightness(v) { lastBrightness = v; brightness = v; }
    }

    QtObject {
        id: mockNetwork
        property bool wifiEnabled: true
        property string iconText: "󰤨"
        property int toggleCount: 0
        function setWifiEnabled(next) { wifiEnabled = next; toggleCount += 1; }
    }

    QtObject {
        id: mockBt
        property bool enabled: false
        property string iconText: "󰂯"
        property int toggleCount: 0
        function setEnabled(next) { enabled = next; toggleCount += 1; }
    }

    QtObject {
        id: mockNotif
        property bool dnd: false
        function setDnd(next) { dnd = next; }
    }

    QtObject {
        id: mockMpris
        property bool hasPlayer: true
        property bool isPlaying: false
        property string identity: "Player"
        property string trackTitle: "Track"
        property string trackArtist: "Artist"
        property string trackAlbum: ""
        property string trackArtUrl: ""
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0
        function previous() { prevCount += 1; }
        function togglePlaying() { toggleCount += 1; isPlaying = !isPlaying; }
        function next() { nextCount += 1; }
    }

    QtObject {
        id: mockSensor
        property bool rotationLocked: false
        function setRotationLocked(next) { rotationLocked = next; }
    }

    QtObject {
        id: mockGameMode
        property bool active: false
        function toggle() { active = !active; }
    }

    QtObject {
        id: mockExtraDim
        property bool dimEnabled: false
        function toggle() { dimEnabled = !dimEnabled; }
    }

    QtObject {
        id: mockDisplayMode
        property bool available: true
        property var availableRates: [60, 120]
        property int currentHz: 60
        function cycleRefreshRate() { currentHz = (currentHz === 60) ? 120 : 60; }
    }

    QtObject {
        id: mockChargeLimit
        property bool supported: true
        property bool enabled: false
        property string backend: "threshold"
        property int currentLimit: 80
        function toggle() { enabled = !enabled; }
    }

    QtObject {
        id: mockIdle
        property bool inhibited: false
        function setInhibited(v) { inhibited = !!v; }
    }

    QtObject {
        id: mockPower
        property int powerProfile: 0
        property string powerProfileKey: "saver"
        property bool hasPerformanceProfile: true
        property int cycleCount: 0
        function cyclePowerProfile() {
            cycleCount += 1;
            powerProfile = (powerProfile + 1) % 3;
            powerProfileKey = powerProfile === 0 ? "saver" : (powerProfile === 2 ? "performance" : "balanced");
        }
    }

    QtObject {
        id: mockCustomTile
        property int toggleCount: 0
        property string lastToggled: ""
        function tileSpec(name) {
            return { icon: "󰌾", label: "VPN-" + name };
        }
        function tileState(_name) {
            return { active: toggleCount > 0, subtitle: toggleCount > 0 ? "オン" : "オフ", busy: false };
        }
        function toggleTile(name) {
            toggleCount += 1;
            lastToggled = String(name || "");
        }
    }

    VerticalPillSlider {
        id: slider
        x: 20
        y: 20
        width: 68
        height: 152
        iconText: "󰃠"
        value: 0.5
    }

    SignalSpy {
        id: sliderMovedSpy
        target: slider
        signalName: "moved"
    }

    IpadosControlCenterGrid {
        id: ccGrid
        x: 120
        y: 20
        width: 392
        audioService: mockAudio
        brightnessService: mockBrightness
        networkService: mockNetwork
        bluetoothService: mockBt
        notificationService: mockNotif
        mprisService: mockMpris
        customTileService: mockCustomTile
        idleService: mockIdle
        powerService: mockPower
        sensorService: mockSensor
        gameModeService: mockGameMode
        extraDimOverlay: mockExtraDim
        displayModeService: mockDisplayMode
        chargeLimitService: mockChargeLimit
    }

    SignalSpy {
        id: recorderSpy
        target: ccGrid
        signalName: "recorderToggleRequested"
    }

    SignalSpy {
        id: settingsPageSpy
        target: ccGrid
        signalName: "openSettingsPageRequested"
    }

    SignalSpy {
        id: expandDrawerSpy
        target: ccGrid
        signalName: "expandDrawerRequested"
    }

    SignalSpy {
        id: tailscaleSpy
        target: ccGrid
        signalName: "tailscaleRequested"
    }

    SignalSpy {
        id: tailscaleToggleSpy
        target: ccGrid
        signalName: "tailscaleToggleRequested"
    }

    SignalSpy {
        id: mixerSpy
        target: ccGrid
        signalName: "mixerToggleRequested"
    }

    TestCase {
        name: "IpadosControlCenter"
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
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true },
                integrations: { recorder: { enabled: true } },
                tablet: { droidloom: { enabled: true } }
            });
            Profile.hardwareInputAttached = false;
            slider.from = 0.0;
            slider.to = 1.0;
            slider.value = 0.5;
            slider.dragging = false;
            slider.overshootPx = 0.0;
            sliderMovedSpy.clear();
            expandDrawerSpy.clear();
            tailscaleSpy.clear();
            tailscaleToggleSpy.clear();
            mixerSpy.clear();
            mockNetwork.wifiEnabled = true;
            mockBt.enabled = false;
            mockNotif.dnd = false;
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
            mockSensor.rotationLocked = false;
            mockGameMode.active = false;
            mockExtraDim.dimEnabled = false;
            mockDisplayMode.currentHz = 60;
            mockChargeLimit.enabled = false;
            mockChargeLimit.backend = "threshold";
            mockChargeLimit.currentLimit = 80;
            mockAudio.volume = 0.45;
            mockAudio.maxVolume = 1.5;
            mockAudio.muted = false;
            mockAudio.muteToggles = 0;
            mockIdle.inhibited = false;
            mockPower.powerProfile = 0;
            mockPower.powerProfileKey = "saver";
            mockPower.cycleCount = 0;
            mockCustomTile.toggleCount = 0;
            mockCustomTile.lastToggled = "";
            recorderSpy.clear();
            settingsPageSpy.clear();
            ccGrid.tiles = [];
        }

        function test_layout_resolution_and_default_config() {
            compare(Config.quickSettings.layout, "auto");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("auto", true), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("auto", false), "material");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("", true), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("", false), "material");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("ipados", false), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("material", true), "material");
        }

        function test_vertical_pill_slider_value_clamping_and_overshoot() {
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: false }
            });
            wait(10);
            compare(slider.implicitWidth, 68);
            compare(slider.implicitHeight, 152);
            compare(slider.maxOvershootPx, 6);

            slider.value = 1.5;
            compare(slider.normalizedValue, 1.0);
            slider.value = -0.3;
            compare(slider.normalizedValue, 0.0);
            slider.value = 0.25;
            compare(slider.normalizedValue, 0.25);

            // Drag near top -> close to 1.0.
            mousePress(slider, 34, 76);
            mouseMove(slider, 34, 0);
            verify(slider.dragValue >= 0.99);
            verify(sliderMovedSpy.count >= 1);

            // Over-drag above top clamps value to 1.0 and applies positive overshoot <= 6.
            mouseMove(slider, 34, -80);
            compare(slider.dragValue, 1.0);
            verify(slider.overshootPx > 0 && slider.overshootPx <= 6);

            // Over-drag below bottom clamps value to 0.0 and applies negative overshoot >= -6.
            mouseMove(slider, 34, 240);
            compare(slider.dragValue, 0.0);
            verify(slider.overshootPx < 0 && slider.overshootPx >= -6);

            mouseRelease(slider, 34, 240);
            compare(slider.dragging, false);
            tryVerify(function() { return Math.abs(slider.overshootPx) < 0.01; }, 1000);
        }

        function test_ipados_modules_and_single_screen_fit() {
            wait(10);
            waitForItemPolished(ccGrid);
            verify(ccGrid.implicitHeight <= 420, "IpadosControlCenterGrid should fit compactly without scrolling: " + ccGrid.implicitHeight);

            const requiredNames = [
                "ipadosConnModule",
                "ipadosWifiBtn",
                "ipadosWifiIcon",
                "ipadosWifiExpandBtn",
                "ipadosBtBtn",
                "ipadosBtIcon",
                "ipadosBtExpandBtn",
                "ipadosTailscaleBtn",
                "ipadosTailscaleIcon",
                "ipadosDndBtn",
                "ipadosDndIcon",
                "ipadosMediaCard",
                "ipadosMediaPrev",
                "ipadosMediaPlayPause",
                "ipadosMediaNext",
                "ipadosRotationLockTile",
                "ipadosNightlightTile",
                "ipadosSlot2Tile",
                "ipadosWindowedTile",
                "ipadosBrightnessSlider",
                "ipadosVolumeSlider",
                "ipadosVolumeMuteBtn",
                "ipadosMixerToggleBtn",
                "ipadosTileStrip",
                "ipadosStripFlick",
                "ipadosStrip_gameMode",
                "ipadosStrip_extraDim",
                "ipadosStrip_quickNote",
                "ipadosStrip_droidloom",
                "ipadosStrip_clipboard",
                "ipadosStrip_refreshRate",
                "ipadosStrip_chargeLimit",
                "ipadosStrip_caffeine"
            ];
            for (let i = 0; i < requiredNames.length; i++) {
                verify(_findByObjectName(ccGrid, requiredNames[i]) !== null, "Missing " + requiredNames[i]);
            }
            verify(_findByObjectName(ccGrid, "ipadosThemeModeTile") === null, "Static ipadosThemeModeTile placeholder must be removed");

            // Connectivity toggles & drawer expand signals.
            mouseClick(_findByObjectName(ccGrid, "ipadosWifiBtn"));
            compare(mockNetwork.wifiEnabled, false);
            mouseClick(_findByObjectName(ccGrid, "ipadosWifiExpandBtn"));
            compare(expandDrawerSpy.count, 1);
            compare(expandDrawerSpy.signalArguments[0][0], "wifi");

            mouseClick(_findByObjectName(ccGrid, "ipadosBtBtn"));
            compare(mockBt.enabled, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosBtExpandBtn"));
            compare(expandDrawerSpy.count, 2);
            compare(expandDrawerSpy.signalArguments[1][0], "bluetooth");

            mouseClick(_findByObjectName(ccGrid, "ipadosTailscaleBtn"));
            compare(tailscaleToggleSpy.count, 1);
            compare(tailscaleSpy.count, 0);
            mouseClick(_findByObjectName(ccGrid, "ipadosTailscaleExpandBtn"));
            compare(tailscaleSpy.count, 1);

            mouseClick(_findByObjectName(ccGrid, "ipadosDndBtn"));
            compare(mockNotif.dnd, true);

            // Media controls.
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaPrev"));
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaPlayPause"));
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaNext"));
            compare(mockMpris.prevCount, 1);
            compare(mockMpris.toggleCount, 1);
            compare(mockMpris.nextCount, 1);

            // Quick tiles + actionable slot2 (defaults to recorder) + mute/overdrive + mixer + strip actions.
            mouseClick(_findByObjectName(ccGrid, "ipadosRotationLockTile"));
            compare(mockSensor.rotationLocked, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosSlot2Tile"));
            compare(recorderSpy.count, 1);

            const volSlider = _findByObjectName(ccGrid, "ipadosVolumeSlider");
            fuzzyCompare(volSlider.to, 1.5, 0.001);
            fuzzyCompare(volSlider.markerRatio, 1.0 / 1.5, 0.001);
            mouseClick(_findByObjectName(ccGrid, "ipadosVolumeMuteBtn"));
            compare(mockAudio.muted, true);
            fuzzyCompare(mockAudio.volume, 0.45, 0.001);

            mouseClick(_findByObjectName(ccGrid, "ipadosMixerToggleBtn"));
            compare(mixerSpy.count, 1);
            const stripFlick = _findByObjectName(ccGrid, "ipadosStripFlick");
            const gmBtn = _findByObjectName(ccGrid, "ipadosStrip_gameMode");
            tryVerify(function() { return stripFlick.contentWidth > stripFlick.width; }, 1000);
            waitForItemPolished(gmBtn.parent);
            const gmPos = gmBtn.mapToItem(ccGrid, gmBtn.width / 2, gmBtn.height / 2);
            mouseClick(gmBtn);
            compare(
                mockGameMode.active,
                true,
                "gameMode not toggled; gmPos=" + gmPos.x + "," + gmPos.y
                    + " btn=" + gmBtn.x + "," + gmBtn.y + " " + gmBtn.width + "x" + gmBtn.height
                    + " vis=" + gmBtn.visible + " contentX=" + stripFlick.contentX
                    + " contentW=" + stripFlick.contentWidth + " flickW=" + stripFlick.width
                    + " originX=" + stripFlick.originX
            );
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_extraDim"));
            compare(mockExtraDim.dimEnabled, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_refreshRate"));
            compare(mockDisplayMode.currentHz, 120);
            compare(ccGrid._tileMeta({ isCustom: false, id: "chargeLimit" }).shortLabel, "充電上限");
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_chargeLimit"));
            compare(mockChargeLimit.enabled, true);
            compare(ccGrid._tileMeta({ isCustom: false, id: "chargeLimit" }).shortLabel, "80%");
            mockChargeLimit.backend = "conservation";
            compare(ccGrid._tileMeta({ isCustom: false, id: "chargeLimit" }).shortLabel, "保全");
            mockChargeLimit.backend = "threshold";

            // Scroll horizontal strip slightly to reach caffeine cleanly.
            compare(stripFlick.flickableDirection, Flickable.HorizontalFlick);
            compare(stripFlick.boundsBehavior, Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds);
            verify(stripFlick.contentWidth >= stripFlick.width);
            stripFlick.contentX = Math.max(0, stripFlick.contentWidth - stripFlick.width);
            wait(15);
            waitForItemPolished(ccGrid);
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_caffeine"));
            compare(mockIdle.inhibited, true);
        }

        function test_dynamic_tiles_hidden_filter_custom_tile_and_power_profile() {
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true },
                quickSettings: {
                    tiles: ["wifi", "bluetooth", "themeMode", "caffeine", "powerProfile", "extraDim", "custom:vpn"],
                    hiddenTiles: ["extraDim"],
                    customTiles: { vpn: { label: "VPN", icon: "󰌾" } }
                }
            });
            wait(15);
            waitForItemPolished(ccGrid);

            compare(ccGrid.slot2Tile.id, "caffeine");
            verify(_findByObjectName(ccGrid, "ipadosStrip_extraDim") === null);
            verify(_findByObjectName(ccGrid, "ipadosStrip_caffeine") === null);
            verify(_findByObjectName(ccGrid, "ipadosStrip_powerProfile") !== null);
            verify(_findByObjectName(ccGrid, "ipadosStrip_custom_vpn") !== null);

            mouseClick(_findByObjectName(ccGrid, "ipadosSlot2Tile"));
            compare(mockIdle.inhibited, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_powerProfile"));
            compare(mockPower.cycleCount, 1);
            compare(mockPower.powerProfile, 1);
            mouseClick(_findByObjectName(ccGrid, "ipadosStrip_custom_vpn"));
            compare(mockCustomTile.toggleCount, 1);
            compare(mockCustomTile.lastToggled, "vpn");
        }

        function test_connectivity_grid_axis_alignment() {
            wait(10);
            waitForItemPolished(ccGrid);

            const connMod = _findByObjectName(ccGrid, "ipadosConnModule");
            const wifiIcon = _findByObjectName(ccGrid, "ipadosWifiIcon");
            const btIcon = _findByObjectName(ccGrid, "ipadosBtIcon");
            const vpnIcon = _findByObjectName(ccGrid, "ipadosTailscaleIcon");
            const dndIcon = _findByObjectName(ccGrid, "ipadosDndIcon");
            const wifiExpand = _findByObjectName(ccGrid, "ipadosWifiExpandBtn");
            const btExpand = _findByObjectName(ccGrid, "ipadosBtExpandBtn");
            const vpnExpand = _findByObjectName(ccGrid, "ipadosTailscaleExpandBtn");
            const btChevron = _findByObjectName(ccGrid, "ipadosBtExpandBtnGlyph");

            verify(connMod !== null, "Missing ipadosConnModule");
            verify(wifiIcon !== null, "Missing ipadosWifiIcon");
            verify(btIcon !== null, "Missing ipadosBtIcon");
            verify(vpnIcon !== null, "Missing ipadosTailscaleIcon");
            verify(dndIcon !== null, "Missing ipadosDndIcon");
            verify(wifiExpand !== null, "Missing ipadosWifiExpandBtn");
            verify(btExpand !== null, "Missing ipadosBtExpandBtn");
            verify(vpnExpand !== null, "Missing ipadosTailscaleExpandBtn");
            verify(btChevron !== null, "Missing ipadosBtExpandBtnGlyph");

            const wifiPos = wifiIcon.mapToItem(connMod, 0, 0);
            const btPos = btIcon.mapToItem(connMod, 0, 0);
            const vpnPos = vpnIcon.mapToItem(connMod, 0, 0);
            const dndPos = dndIcon.mapToItem(connMod, 0, 0);
            const wifiExpandPos = wifiExpand.mapToItem(connMod, 0, 0);
            const btExpandPos = btExpand.mapToItem(connMod, 0, 0);
            const vpnExpandPos = vpnExpand.mapToItem(connMod, 0, 0);
            const btChevronPos = btChevron.mapToItem(connMod, 0, 0);

            // Identical 40x40 icon boxes.
            compare(wifiIcon.width, 40);
            compare(wifiIcon.height, 40);
            compare(btIcon.width, 40);
            compare(btIcon.height, 40);
            compare(vpnIcon.width, 40);
            compare(vpnIcon.height, 40);
            compare(dndIcon.width, 40);
            compare(dndIcon.height, 40);

            // Exact 0px column and row axis alignment across all 4 cells.
            verify(wifiPos.x === vpnPos.x,
                   "Left column x mismatch: wifi=" + wifiPos.x + " vpn=" + vpnPos.x);
            verify(btPos.x === dndPos.x,
                   "Right column x mismatch: bt=" + btPos.x + " dnd=" + dndPos.x);
            verify(wifiPos.y === btPos.y, "Top row y mismatch: wifi=" + wifiPos.y + " bt=" + btPos.y);
            verify(vpnPos.y === dndPos.y, "Bottom row y mismatch: vpn=" + vpnPos.y + " dnd=" + dndPos.y);

            // Balanced left/right visual outer margins inside connModule (<= 2px difference).
            const rightMarginFromChevron = connMod.width - (btChevronPos.x + btChevron.width);
            verify(Math.abs(wifiPos.x - rightMarginFromChevron) <= 2,
                   "Left/right outer margin imbalance: left=" + wifiPos.x + " rightFromChevron=" + rightMarginFromChevron
                   + " chevronX=" + btChevronPos.x + " chevronW=" + btChevron.width + " connW=" + connMod.width);

            // Expand chevron centered inside btExpand within 1px.
            const btChevronCenterX = btChevronPos.x + btChevron.width / 2;
            const btExpandCenterX = btExpandPos.x + btExpand.width / 2;
            verify(Math.abs(btChevronCenterX - btExpandCenterX) <= 1,
                   "BT expand chevron not centered in expand zone: chevronCenter=" + btChevronCenterX + " expandCenter=" + btExpandCenterX);

            // Outer bounds stay inside the 3px inset hairline.
            verify(wifiPos.x >= 3,
                   "Left icon crosses 3px inset hairline: wifiX=" + wifiPos.x);
            verify(btExpandPos.x + btExpand.width <= connMod.width - 3,
                   "Right expand zone crosses 3px inset hairline: right=" + (btExpandPos.x + btExpand.width) + " limit=" + (connMod.width - 3));

            // Non-overlapping expand zones (28px tablet / 24px desktop).
            const expectedExpandW = Profile.isTablet ? 28 : 24;
            compare(wifiExpand.width, expectedExpandW);
            compare(btExpand.width, expectedExpandW);
            compare(vpnExpand.width, expectedExpandW);
            verify(wifiPos.x + wifiIcon.width <= wifiExpandPos.x,
                   "Wi-Fi icon overlaps expand zone: iconRight=" + (wifiPos.x + wifiIcon.width) + " expandX=" + wifiExpandPos.x);
            verify(btPos.x + btIcon.width <= btExpandPos.x,
                   "BT icon overlaps expand zone: iconRight=" + (btPos.x + btIcon.width) + " expandX=" + btExpandPos.x);
            verify(vpnPos.x + vpnIcon.width <= vpnExpandPos.x,
                   "VPN icon overlaps expand zone: iconRight=" + (vpnPos.x + vpnIcon.width) + " expandX=" + vpnExpandPos.x);
        }
    }
}
