import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"
import "../../shell/services"
import "../../shell/surfaces/settings"

Item {
    id: root
    width: 1200
    height: 900

    AppRegistry {
        id: appRegistry
    }

    QtObject {
        id: mockBrightness
        property bool available: true
        property real brightness: 0.65
        function setBrightness(v) { brightness = v; }
    }

    QtObject {
        id: mockExtraDim
        property bool dimEnabled: true
        property real dimIntensity: 0.35
        function setEnabled(v) { dimEnabled = !!v; }
        function setIntensity(v) { dimIntensity = v; }
    }

    QtObject {
        id: mockNightlight
        property bool hdrDetected: true
        property bool skippedForHdr: true
        property int effectiveTemp: 3600
        function setEnabled(v) {}
        function setForce(v) {}
        function setDayTemp(v) {}
        function setNightTemp(v) {}
    }

    QtObject {
        id: mockDisplayMode
        property bool enabled: true
        property bool available: true
        property string monitorName: "eDP-1-VERY-LONG-DISPLAY-OUTPUT-NAME"
        property int currentHz: 120
        property var availableRates: [60, 90, 120, 144]
        function setRefreshRate(hz) { currentHz = hz; }
    }

    QtObject {
        id: mockCompositor
        property var monitors: [
            { name: "DP-1-ultrawide-external-studio-display-output", width: 5120, height: 2160, refreshRate: 120, scale: 1.5 },
            { name: "eDP-1", width: 2560, height: 1600, refreshRate: 144, scale: 1.75 }
        ]
    }

    QtObject {
        id: mockSink0
        property string nickname: "Built-in Audio Analog Stereo 超長スピーカーデバイス名"
        property string description: "Speaker"
        property string name: "sink0"
    }

    QtObject {
        id: mockSink1
        property string nickname: "WH-1000XM5 Bluetooth High-Definition Headset"
        property string description: "Headphones"
        property string name: "sink1"
    }

    QtObject {
        id: mockSource0
        property string nickname: "USB Condenser Microphone 超指向性マイク入力デバイス"
        property string description: "Mic"
        property string name: "src0"
    }

    QtObject {
        id: mockAudio
        property real maxVolume: 1.5
        property real volume: 0.85
        property bool muted: false
        property real sourceVolume: 0.72
        property bool sourceMuted: false
        property var defaultSink: mockSink0
        property var defaultSource: mockSource0
        property var sinks: [mockSink0, mockSink1]
        property var sources: [mockSource0]
        property var appStreams: [
            { title: "Firefox — 非常に長いアプリケーションストリームタイトル名テスト", muted: false, volume: 0.65, percentText: "65%", node: null },
            { title: "mpv", muted: true, volume: 0.4, percentText: "40%", node: null }
        ]
        function toggleMute() { muted = !muted; }
        function setVolume(v) { volume = v; }
        function toggleMicMute() { sourceMuted = !sourceMuted; }
        function setSourceVolume(v) { sourceVolume = v; }
        function setDefaultSink(n) { defaultSink = n; }
        function setDefaultSource(n) { defaultSource = n; }
        function toggleStreamMute(n) {}
        function setStreamVolume(n, v) {}
    }

    QtObject {
        id: mockNotif
        property bool dnd: false
        function setDnd(v) { dnd = !!v; }
    }

    QtObject {
        id: mockNet
        signal authRequired(string ssid)
        property bool hasWifi: true
        property bool wifiEnabled: true
        property bool scanning: false
        property string subtitle: "接続済み: Super-Long-Office-Enterprise-WiFi-SSID-5GHz"
        property string connectingSsid: ""
        property string lastError: ""
        property var wifiEntries: [
            { ssid: "Super-Long-Office-Enterprise-WiFi-SSID-5GHz-Mesh", name: "ActiveNet", security: "WPA3", secured: true, signal: 92, active: true, connected: true, saved: true },
            { ssid: "SavedBackupNetworkWithVeryLongJapanese名前テスト", name: "SavedNet", security: "WPA2", secured: true, signal: 68, active: false, connected: false, saved: true },
            { ssid: "GuestOpenNetwork", name: "Guest", security: "WPA2", secured: true, signal: 41, active: false, connected: false, saved: false }
        ]
        function setWifiEnabled(v) { wifiEnabled = !!v; }
        function scan() {}
        function connectWithPassword(ssid, pw) {}
        function disconnectWifi(ssid) {}
        function forgetNetwork(ssid) {}
    }

    QtObject {
        id: mockBt
        property bool available: true
        property bool enabled: true
        property bool discovering: false
        property bool showUnnamedDevices: false
        property int hiddenUnnamedCount: 4
        property string busyAddress: ""
        property string lastError: ""
        property string subtitle: "接続済み: Noise-Cancelling-Headphones-Pro-Ultra-Edition"
        property var devices: [
            { name: "Noise-Cancelling-Headphones-Pro-Ultra-Edition-長いデバイス名", address: "AA:BB:CC:11:22:33", connected: true, paired: true, icon: "audio-headphones" },
            { name: "HHKB Studio Bluetooth Mechanical Keyboard JP", address: "AA:BB:CC:11:22:44", connected: false, paired: true, icon: "input-keyboard" },
            { name: "Unknown Peripheral", address: "AA:BB:CC:11:22:55", connected: false, paired: false, icon: "" }
        ]
        function setEnabled(v) { enabled = !!v; }
        function startDiscovery() {}
        function stopDiscovery() {}
        function pairAndConnect(d) {}
        function connectDevice(d) {}
        function disconnectDevice(d) {}
        function forgetDevice(d) {}
    }

    QtObject {
        id: mockTailscale
        property bool available: true
        property bool connected: true
        property string activeExitNodeName: "exit-node-tokyo-very-long-hostname.tailnet-example.ts.net"
        property var peers: [
            { name: "exit-node-tokyo-very-long-hostname.tailnet-example.ts.net", ip: "100.100.100.101", online: true, exitNodeActive: true, exitNodeOption: true },
            { name: "home-storage-server-osaka-rack-01", ip: "fd7a:115c:a1e0::1234:5678", online: true, exitNodeActive: false, exitNodeOption: true },
            { name: "laptop-field-unit", ip: "100.64.0.42", online: false, exitNodeActive: false, exitNodeOption: false }
        ]
        function toggleUp() { connected = !connected; }
        function clearExitNode() { activeExitNodeName = ""; }
        function setExitNode(v) { activeExitNodeName = String(v); }
    }

    QtObject {
        id: mockPower
        property bool hasBattery: true
        property bool isCharging: true
        property bool isFullyCharged: false
        property int percentage: 78
        property int timeToFull: 1900
        property int timeToEmpty: 0
        property bool hasPerformanceProfile: true
        property int powerProfile: 1
        property string powerProfileKey: "balanced"
        property bool hasPeripheralBatteries: true
        property var peripheralBatteries: [
            { name: "HHKB Studio Keyboard Long Name", iconText: "󰌌", percentage: 82, charging: true, low: false },
            { name: "Stylus Pen", iconText: "󰏪", percentage: 12, charging: false, low: true }
        ]
        function setPowerProfile(idx) { powerProfile = idx; }
        function setPowerProfileByKey(k) { powerProfileKey = String(k); }
    }

    QtObject {
        id: mockChargeLimit
        property bool supported: true
        property bool writable: true
        property bool enabled: true
        property int targetLimit: 80
        property string tileSubtitle: "上限 80%"
        property string backend: "sysfs:charge_control_end_threshold"
        property string lastError: ""
        function setEnabled(v) { enabled = !!v; }
        function setLimit(v) { targetLimit = v; }
    }

    QtObject {
        id: mockIdle
        property bool inhibited: true
        function setInhibited(v) { inhibited = !!v; }
        function toggleInhibit() { inhibited = !inhibited; }
    }

    QtObject {
        id: mockCaldav
        property bool refreshing: false
        property string lastSyncSummary: "2026-12-21 20:00 同期済み (12件)"
        function refresh() {}
    }

    QtObject {
        id: mockOsk
        function setShellInputFocused(focused, source) {}
    }

    QtObject {
        id: mockWallpaper
        property string mode: "external"
        property string currentPath: "/home/alice/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png"
        property string currentSourceUrl: "file:///home/alice/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png"
        property string nixDefaultPath: "/nix/store/00000000000000000000000000000000-attopad-wallpaper-everforest.png"
        property bool scanning: false
        property bool picking: false
        property string lastError: ""
        property var galleryItems: [
            {
                path: "/nix/store/00000000000000000000000000000000-attopad-wallpaper-everforest.png",
                sourceUrl: "file:///nix/store/00000000000000000000000000000000-attopad-wallpaper-everforest.png",
                name: "00000000000000000000000000000000-attopad-wallpaper-everforest.png",
                shortPath: "/nix/store/00000000000000000000000000000000-attopad-wallpaper-everforest.png",
                isNixDefault: true,
                isCurrent: false
            },
            {
                path: "/home/alice/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png",
                sourceUrl: "file:///home/alice/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png",
                name: "very-long-mineral-wallpaper-filename-001.png",
                shortPath: "~/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png",
                isNixDefault: false,
                isCurrent: true
            },
            {
                path: "/home/alice/Pictures/Wallpapers/壁紙 テスト #1 100%.png",
                sourceUrl: "file:///home/alice/Pictures/Wallpapers/%E5%A3%81%E7%B4%99%20%E3%83%86%E3%82%B9%E3%83%88%20%231%20100%25.png",
                name: "壁紙 テスト #1 100%.png",
                shortPath: "~/Pictures/Wallpapers/壁紙 テスト #1 100%.png",
                isNixDefault: false,
                isCurrent: false
            }
        ]
        function scanGallery() {}
        function pickFile() {}
        function setWallpaper(p) { Config.setStateValue("wallpaper.path", p); }
        function clearWallpaper() { Config.setStateValue("wallpaper.path", ""); }
        function setMode(m) { Config.setStateValue("wallpaper.mode", m); }
    }

    SettingsView {
        id: settingsView
        x: 0
        y: 0
        width: 860
        height: 900
        ctx: ({
            brightnessService: mockBrightness,
            extraDimOverlay: mockExtraDim,
            nightlightService: mockNightlight,
            wallpaperService: mockWallpaper,
            displayModeService: mockDisplayMode,
            compositorAdapter: mockCompositor,
            audioService: mockAudio,
            notificationService: mockNotif,
            networkService: mockNet,
            bluetoothService: mockBt,
            tailscaleService: mockTailscale,
            powerService: mockPower,
            chargeLimitService: mockChargeLimit,
            idleService: mockIdle,
            caldavService: mockCaldav,
            oskAutoService: mockOsk
        })
    }

    TestCase {
        name: "SettingsLayoutBoundsTests"
        when: windowShown

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _typeTag(item) {
            const s = String(item);
            const m = s.match(/^([A-Za-z0-9_]+?)(?:_QMLTYPE_|_QML_|\()/);
            return m ? m[1] : s;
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

        function _boundsIn(item, ancestor) {
            const tl = item.mapToItem(ancestor, 0, 0);
            const br = item.mapToItem(ancestor, item.width, item.height);
            return {
                x: tl.x,
                y: tl.y,
                right: br.x,
                bottom: br.y,
                w: br.x - tl.x,
                h: br.y - tl.y
            };
        }

        function _checkWithin(violations, label, child, parentBox, tol) {
            if (!child || !parentBox || !child.visible) return;
            if (child.width <= 0 && child.height <= 0) return;
            const r = _boundsIn(child, parentBox);
            if (r.x < -tol || r.right > parentBox.width + tol || r.y < -tol || r.bottom > parentBox.height + tol) {
                violations.push(
                    label
                    + " [" + Math.round(r.x) + "," + Math.round(r.y)
                    + " -> " + Math.round(r.right) + "," + Math.round(r.bottom) + "]"
                    + " exceeds " + _typeTag(parentBox)
                    + " (" + Math.round(parentBox.width) + "x" + Math.round(parentBox.height) + ")"
                );
            }
        }

        function _findSectionCard(sectionItem) {
            const kids = sectionItem.children || [];
            let best = null;
            for (let i = 0; i < kids.length; i++) {
                const k = kids[i];
                if (!k || !k.visible) continue;
                if (_typeTag(k) === "ChamferSurface") {
                    best = k;
                }
            }
            return best;
        }

        function _findDirectChildByObjectName(item, name) {
            if (!item) return null;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && kids[i].objectName === name) return kids[i];
            }
            return null;
        }

        function _hasVisibleChild(item) {
            if (!item) return false;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                if (kids[i] && kids[i].visible) return true;
            }
            return false;
        }

        function _auditSettingRowLayout(violations, stats, ctxLabel, row) {
            const rowLabel = ctxLabel + " > SettingRow(" + row.label + ")";
            const labelCol = _findDirectChildByObjectName(row, "settingRowLabelCol");
            const controlSlot = _findDirectChildByObjectName(row, "settingRowControlSlot");
            if (!labelCol || !controlSlot) {
                violations.push(rowLabel + " missing settingRowLabelCol or settingRowControlSlot");
                return;
            }
            const hasCtrl = _hasVisibleChild(controlSlot);
            if (row._useStacked) {
                stats.stackedRows++;
                if (labelCol.y < -1 || labelCol.y + labelCol.height > row.height + 1) {
                    violations.push(
                        rowLabel + " stacked labelCol clipped vertically: y=" + Math.round(labelCol.y)
                        + " h=" + Math.round(labelCol.height) + " rowH=" + Math.round(row.height)
                    );
                }
                if (hasCtrl) {
                    if (controlSlot.width <= 0 || controlSlot.height <= 0) {
                        violations.push(rowLabel + " stacked controlSlot collapsed: " + controlSlot.width + "x" + controlSlot.height);
                    }
                    if (labelCol.y + labelCol.height > controlSlot.y + 1) {
                        violations.push(
                            rowLabel + " stacked vertical overlap: labelBottom=" + Math.round(labelCol.y + labelCol.height)
                            + " controlY=" + Math.round(controlSlot.y)
                        );
                    }
                    if (controlSlot.y < 0 || controlSlot.y + controlSlot.height > row.height + 1) {
                        violations.push(
                            rowLabel + " stacked controlSlot clipped vertically: y=" + Math.round(controlSlot.y)
                            + " h=" + Math.round(controlSlot.height) + " rowH=" + Math.round(row.height)
                        );
                    }
                }
            } else {
                stats.nonStackedRows++;
                stats.nonStackedLabels.push(String(row.label));
                if (settingsView.width >= 560 && labelCol.width < 200) {
                    violations.push(
                        rowLabel + " wide non-stacked labelCol collapsed: width=" + Math.round(labelCol.width)
                        + " (rowW=" + Math.round(row.width) + ")"
                    );
                }
                if (labelCol.y < 0 || labelCol.y + labelCol.height > row.height + 1) {
                    violations.push(
                        rowLabel + " non-stacked labelCol clipped vertically: y=" + Math.round(labelCol.y)
                        + " h=" + Math.round(labelCol.height) + " rowH=" + Math.round(row.height)
                    );
                }
                if (hasCtrl) {
                    if (controlSlot.width <= 0 || controlSlot.height <= 0) {
                        violations.push(rowLabel + " non-stacked controlSlot collapsed: " + controlSlot.width + "x" + controlSlot.height);
                    }
                    if (settingsView.width >= 560 && labelCol.x + labelCol.width > controlSlot.x - 8) {
                        violations.push(
                            rowLabel + " non-stacked horizontal overlap: labelRight=" + Math.round(labelCol.x + labelCol.width)
                            + " controlX=" + Math.round(controlSlot.x) + " (rowW=" + Math.round(row.width) + ")"
                        );
                    }
                    if (settingsView.width >= 560 && controlSlot.x < row.width * 0.5) {
                        violations.push(
                            rowLabel + " non-stacked controlSlot not right-aligned: controlX=" + Math.round(controlSlot.x)
                            + " rowW=" + Math.round(row.width)
                        );
                    }
                    if (controlSlot.y < 0 || controlSlot.y + controlSlot.height > row.height + 1) {
                        violations.push(
                            rowLabel + " non-stacked controlSlot clipped vertically: y=" + Math.round(controlSlot.y)
                            + " h=" + Math.round(controlSlot.height) + " rowH=" + Math.round(row.height)
                        );
                    }
                }
            }
        }

        function _auditOverrideRowLayout(violations, stats, ctxLabel, ovRow) {
            const key = String(ovRow.keyText || "");
            const ovLabel = ctxLabel + " > " + ovRow.objectName;
            const infoCol = _findDirectChildByObjectName(ovRow, "overrideInspectorInfoCol_" + key);
            const resetWrap = _findDirectChildByObjectName(ovRow, "overrideInspectorReset_" + key);
            if (!infoCol || !resetWrap) {
                violations.push(ovLabel + " missing overrideInspectorInfoCol or overrideInspectorReset");
                return;
            }
            stats.overrideRows++;
            if (ovRow.isStacked) {
                stats.stackedOverrideRows++;
                if (infoCol.y + infoCol.height > resetWrap.y + 1) {
                    violations.push(
                        ovLabel + " stacked vertical overlap: infoBottom=" + Math.round(infoCol.y + infoCol.height)
                        + " resetY=" + Math.round(resetWrap.y)
                    );
                }
                if (resetWrap.y < 0 || resetWrap.y + resetWrap.height > ovRow.height + 1) {
                    violations.push(
                        ovLabel + " stacked resetWrap clipped vertically: y=" + Math.round(resetWrap.y)
                        + " h=" + Math.round(resetWrap.height) + " rowH=" + Math.round(ovRow.height)
                    );
                }
            } else {
                stats.nonStackedOverrideRows++;
                if (settingsView.width >= 560 && infoCol.width < 200) {
                    violations.push(
                        ovLabel + " wide non-stacked ovInfoCol collapsed: width=" + Math.round(infoCol.width)
                        + " (rowW=" + Math.round(ovRow.width) + ")"
                    );
                }
                if (resetWrap.width <= 0 || resetWrap.height <= 0) {
                    violations.push(ovLabel + " non-stacked ovResetWrap collapsed: " + resetWrap.width + "x" + resetWrap.height);
                }
                if (settingsView.width >= 560 && infoCol.x + infoCol.width > resetWrap.x - 7) {
                    violations.push(
                        ovLabel + " non-stacked horizontal overlap: infoRight=" + Math.round(infoCol.x + infoCol.width)
                        + " resetX=" + Math.round(resetWrap.x) + " (rowW=" + Math.round(ovRow.width) + ")"
                    );
                }
                if (settingsView.width >= 560 && resetWrap.x < ovRow.width * 0.5) {
                    violations.push(
                        ovLabel + " non-stacked ovResetWrap not right-aligned: resetX=" + Math.round(resetWrap.x)
                        + " rowW=" + Math.round(ovRow.width)
                    );
                }
                if (infoCol.y < 0 || infoCol.y + infoCol.height > ovRow.height + 1) {
                    violations.push(
                        ovLabel + " non-stacked ovInfoCol clipped vertically: y=" + Math.round(infoCol.y)
                        + " h=" + Math.round(infoCol.height) + " rowH=" + Math.round(ovRow.height)
                    );
                }
                if (resetWrap.y < 0 || resetWrap.y + resetWrap.height > ovRow.height + 1) {
                    violations.push(
                        ovLabel + " non-stacked ovResetWrap clipped vertically: y=" + Math.round(resetWrap.y)
                        + " h=" + Math.round(resetWrap.height) + " rowH=" + Math.round(ovRow.height)
                    );
                }
            }
        }

        function _auditSubtreeInsideContainer(violations, ctxLabel, node, container, tol) {
            if (!node || !node.visible) return;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                const k = kids[i];
                if (!k || !k.visible) continue;
                const tag = _typeTag(k);
                if (tag === "QQuickRepeater" || tag === "QQuickShape") continue;
                if (k.objectName === "chamferSurfaceShape") continue;

                const isCheckedLeaf = (
                    k.objectName === "segmentedChoiceTray"
                    || k.objectName === "inlayBadgeText"
                    || tag === "SegmentedChoiceRow"
                    || tag === "ChannelSlider"
                    || tag === "InlayBadge"
                    || tag === "SettingToggle"
                    || tag === "QQuickText"
                    || tag === "ChamferSurface"
                    || tag === "RecessedWell"
                );
                if (isCheckedLeaf && k.width > 0 && k.height > 0) {
                    _checkWithin(violations, ctxLabel + " > " + (k.objectName || tag), k, container, tol);
                }
                _auditSubtreeInsideContainer(violations, ctxLabel + " > " + (k.objectName || tag), k, container, tol);
            }
        }

        function _auditTree(violations, stats, ctxLabel, node, tol) {
            if (!node || !node.visible) return;
            const tag = _typeTag(node);

            if (tag === "InlayBadge") {
                stats.badges++;
                const badgeKids = node.children || [];
                for (let b = 0; b < badgeKids.length; b++) {
                    const plate = badgeKids[b];
                    if (!plate || !plate.visible || _typeTag(plate) !== "ChamferSurface") continue;
                    const txt = _findByObjectName(plate, "inlayBadgeText");
                    if (txt && txt.visible && plate.width > 0) {
                        if (txt.width > plate.width + tol) {
                            violations.push(
                                ctxLabel + " InlayBadge text width " + Math.round(txt.width)
                                + " > plate width " + Math.round(plate.width)
                                + " text=\"" + txt.text + "\""
                            );
                        }
                        _checkWithin(violations, ctxLabel + " InlayBadge text", txt, plate, tol);
                    }
                }
            }

            if (tag === "SegmentedChoiceRow") {
                stats.choices++;
                const tray = _findByObjectName(node, "segmentedChoiceTray");
                if (tray && tray.visible) {
                    _checkWithin(violations, ctxLabel + " SegmentedChoiceRow tray", tray, node, tol);
                    const expectedMinH = node._effectiveRows * node._resolvedRowHeight;
                    if (tray.height + tol < expectedMinH) {
                        violations.push(
                            ctxLabel + " SegmentedChoiceRow tray height " + Math.round(tray.height)
                            + " < expected " + expectedMinH + " (" + node._effectiveRows + " rows)"
                        );
                    }
                    const grid = _findByObjectName(tray, "segmentedChoiceGrid");
                    if (grid && grid.visible) {
                        _checkWithin(violations, ctxLabel + " SegmentedChoiceRow grid", grid, tray, tol);
                    }
                }
            }

            if (tag === "SettingSection") {
                stats.sections++;
                const card = _findSectionCard(node);
                if (card) {
                    // Check direct headerRow children stay within headerRow / section
                    const secKids = node.children || [];
                    for (let s = 0; s < secKids.length; s++) {
                        const sk = secKids[s];
                        if (!sk || !sk.visible || sk === card) continue;
                        _checkWithin(violations, ctxLabel + " SectionHeader", sk, node, tol);
                        _auditSubtreeInsideContainer(violations, ctxLabel + " SectionHeader", sk, sk, tol);
                    }
                    // Check every descendant SettingRow and drawer stays inside card
                    const cardKids = card.children || [];
                    for (let c = 0; c < cardKids.length; c++) {
                        const ck = cardKids[c];
                        if (!ck || !ck.visible) continue;
                        if (ck.objectName === "chamferSurfaceShape") continue;
                        const colKids = ck.children || [];
                        for (let r = 0; r < colKids.length; r++) {
                            const row = colKids[r];
                            if (!row || !row.visible) continue;
                            const rTag = _typeTag(row);
                            if (rTag === "QQuickRepeater") continue;
                            if (rTag === "SettingRow") {
                                _checkWithin(violations, ctxLabel + " > SettingRow(" + row.label + ")", row, card, tol);
                            } else if (rTag === "WifiDrawer" || rTag === "BluetoothDrawer" || rTag === "TailscaleDrawer" || rTag === "PeripheralBatteryStrip") {
                                _checkWithin(violations, ctxLabel + " > " + rTag, row, card, tol);
                            } else if (row.objectName && row.objectName.indexOf("overrideInspectorRow_") === 0) {
                                _checkWithin(violations, ctxLabel + " > " + row.objectName, row, card, tol);
                            }
                        }
                    }
                }
            }

            if (tag === "SettingRow") {
                stats.rows++;
                _auditSettingRowLayout(violations, stats, ctxLabel, node);
                _auditSubtreeInsideContainer(violations, ctxLabel + " > SettingRow(" + node.label + ")", node, node, tol);
            }

            if (node.objectName && node.objectName.indexOf("qsActiveTileRow_") === 0) {
                _auditSubtreeInsideContainer(violations, ctxLabel + " > " + node.objectName, node, node, tol);
            }
            if (node.objectName && node.objectName.indexOf("qsHiddenTileWrap_") === 0) {
                _auditSubtreeInsideContainer(violations, ctxLabel + " > " + node.objectName, node, node, tol);
            }
            if (node.objectName && node.objectName.indexOf("overrideInspectorRow_") === 0) {
                _auditOverrideRowLayout(violations, stats, ctxLabel, node);
                _auditSubtreeInsideContainer(violations, ctxLabel + " > " + node.objectName, node, node, tol);
            }

            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                const k = kids[i];
                if (!k || !k.visible) continue;
                if (_typeTag(k) === "QQuickRepeater") continue;
                _auditTree(violations, stats, ctxLabel, k, tol);
            }
        }

        function _seedOverrides() {
            Config.resetToDefaults();
            Config.loadConfigObject({
                profile: "tablet",
                configPath: "/home/alice/.config/pale-flint/very/long/nix/store/path/config.json",
                statePath: "/home/alice/.local/state/pale-flint/very/long/runtime/state/path/state.json",
                theme: { preset: "architectural-mineral", fontScale: 1.0, reducedMotion: false },
                display: { extraDim: { enable: false, intensity: 0.2 } },
                nightlight: {
                    enabled: false,
                    force: false,
                    nightTemp: 4500,
                    dayTemp: 6500,
                    nightStart: "18:00",
                    nightEnd: "06:00",
                    disableOnHdr: true
                },
                audio: { overdrive: false },
                bar: { position: "top", clockFormat: "HH:mm" },
                dock: {
                    enabled: true,
                    autoHide: false,
                    smartAutoHide: false,
                    pinned: ["footclient", "floorp", "org.gnome.Nautilus", "dev.zed.Zed", "cc.attodao.ExtraLongAppIdOne"]
                },
                quickSettings: {
                    layout: "auto",
                    tiles: ["wifi", "bluetooth", "audio", "dnd"],
                    hiddenTiles: ["tailscale", "caffeine", "powerProfile", "nightlight"]
                },
                idle: { lockAfterSec: 600, screenOffAfterSec: 660, suspendAfterSec: 0, suspendOnAc: true },
                integrations: {
                    caldav: { enabled: true, sources: [{ name: "Main" }] },
                    recorder: { source: "focused" },
                    screenshot: { previewToast: true }
                },
                wallpaper: {
                    mode: "external",
                    path: "/home/alice/Pictures/Wallpapers/very-long-mineral-wallpaper-filename-001.png"
                }
            });
            // Active overrides including long array & string overrides
            Config.setStateValue("display.extraDim.enable", true);
            Config.setStateValue("nightlight.enabled", true);
            Config.setStateValue("nightlight.force", true);
            Config.setStateValue("nightlight.nightTemp", 3600);
            Config.setStateValue("nightlight.dayTemp", 5800);
            Config.setStateValue("audio.overdrive", true);
            Config.setStateValue("theme.fontScale", 1.1);
            Config.setStateValue("bar.clockFormat", "M月d日(ddd) HH:mm");
            Config.setStateValue("dock.smartAutoHide", true);
            Config.setStateValue("dock.pinned", [
                "footclient", "floorp", "org.gnome.Nautilus", "dev.zed.Zed",
                "org.mozilla.thunderbird", "com.obsproject.Studio", "cc.attodao.PaleFlint.Settings"
            ]);
            Config.setStateValue("quickSettings.tiles", ["wifi", "bluetooth", "tailscale", "dnd", "caffeine"]);
            Config.setStateValue("quickSettings.hiddenTiles", ["powerProfile", "nightlight"]);
            Config.setStateValue("idle.lockAfterSec", 120);
            Config.setStateValue("idle.screenOffAfterSec", 300);
            Config.setStateValue("idle.suspendAfterSec", 900);
            Config.setStateValue("tablet.muteHiddenApps", false);
        }

        function _auditCurrentView(label, expectCategory) {
            wait(25);
            waitForItemPolished(settingsView);
            wait(10);
            waitForItemPolished(settingsView);
            const violations = [];
            const stats = {
                sections: 0,
                rows: 0,
                badges: 0,
                choices: 0,
                stackedRows: 0,
                nonStackedRows: 0,
                nonStackedLabels: [],
                overrideRows: 0,
                stackedOverrideRows: 0,
                nonStackedOverrideRows: 0
            };
            const filterBtn = _findByObjectName(settingsView, "settingsOverrideFilterBtn");
            const resetBtn = _findByObjectName(settingsView, "settingsPageResetBtn");
            if (filterBtn && filterBtn.visible) {
                _checkWithin(violations, label + " overrideFilterBtn", filterBtn, settingsView, 1.5);
            }
            if (resetBtn && resetBtn.visible) {
                _checkWithin(violations, label + " pageResetBtn", resetBtn, settingsView, 1.5);
            }
            _auditTree(violations, stats, label, settingsView, 1.5);
            if (expectCategory) {
                verify(stats.sections > 0 && stats.rows > 0 && stats.badges > 0,
                       label + " expected non-empty audit traversal, got " + JSON.stringify(stats));
            }
            verify(violations.length === 0, label + " layout overflows:\n" + violations.join("\n"));
            return stats;
        }

        function test_settings_icon_asset_and_registry_fallback() {
            const svgSrc = _readRelativeFile("../../shell/assets/icons/cc.attodao.PaleFlint.Settings.svg");
            verify(svgSrc.length > 0, "Settings SVG icon must exist");
            verify(svgSrc.indexOf("viewBox=\"0 0 128 128\"") >= 0, "SVG must use 128x128 viewBox");
            verify(svgSrc.indexOf("#1E2125") >= 0, "SVG must use flintBase #1E2125");
            verify(svgSrc.indexOf("#E6E5E0") >= 0, "SVG must use chalkSurface #E6E5E0");
            verify(svgSrc.indexOf("#E0A35C") >= 0, "SVG must use sparkAmber #E0A35C");

            const pkgSrc = _readRelativeFile("../../nix/package.nix");
            verify(pkgSrc.indexOf("share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Settings.svg") >= 0,
                   "package.nix must install Settings SVG into hicolor scalable apps");
            verify(pkgSrc.indexOf("Icon=cc.attodao.PaleFlint.Settings") >= 0,
                   "package.nix desktop entry must set Icon=cc.attodao.PaleFlint.Settings");

            const resolvedEmpty = appRegistry._resolveIconSource("cc.attodao.PaleFlint.Settings", "");
            verify(resolvedEmpty.length > 0, "Fallback iconSource must be non-empty");
            verify(resolvedEmpty.indexOf("cc.attodao.PaleFlint.Settings.svg") >= 0,
                   "Fallback iconSource must resolve to bundled Settings SVG, got: " + resolvedEmpty);

            const resolvedDesktop = appRegistry._resolveIconSource("cc.attodao.PaleFlint.Settings.desktop", "");
            verify(resolvedDesktop.indexOf("cc.attodao.PaleFlint.Settings.svg") >= 0);

            appRegistry.extraApps = [
                {
                    id: "cc.attodao.PaleFlint.Settings",
                    name: "設定",
                    icon: "",
                    execString: "pale-flint-ctl settings open"
                }
            ];
            wait(10);
            const entry = appRegistry.byId("cc.attodao.PaleFlint.Settings");
            verify(entry !== null,
                   "AppRegistry must resolve cc.attodao.PaleFlint.Settings (extraApps="
                   + appRegistry.extraApps.length + ", apps=" + appRegistry.apps.length + ")");
            verify(String(entry.iconSource || "").indexOf("cc.attodao.PaleFlint.Settings.svg") >= 0,
                   "AppRegistry entry iconSource must fall back to bundled Settings SVG");
        }

        function test_all_categories_and_widths_zero_overflow_tablet() {
            _seedOverrides();
            Profile.hardwareInputAttached = false;
            verify(Profile.isTablet);

            const widths = [340, 560, 640, 860, 1200];
            const cats = ["display", "audio", "network", "appearance", "shell", "tablet", "system"];

            for (let wi = 0; wi < widths.length; wi++) {
                const w = widths[wi];
                settingsView.width = w;
                settingsView.searchQuery = "";
                settingsView.onlyOverridden = false;

                if (w === 340) {
                    settingsView.drilldownShowingDetail = false;
                    _auditCurrentView("tablet@" + w + "/drilldown-nav");
                }

                for (let ci = 0; ci < cats.length; ci++) {
                    const cat = cats[ci];
                    settingsView.activeCategory = cat;
                    settingsView.drilldownShowingDetail = true;
                    const st = _auditCurrentView("tablet@" + w + "/" + cat, true);
                    if (cat !== "network") {
                        verify(st.choices > 0, "Expected SegmentedChoiceRow audited in tablet@" + w + "/" + cat);
                    }

                    if (cat === "network") {
                        mockNet.authRequired("SavedBackupNetworkWithVeryLongJapanese名前テスト");
                        _auditCurrentView("tablet@" + w + "/network-wpa-prompt");
                        const cancelPwBtn = _findByObjectName(settingsView, "wifiCancelPwBtn");
                        verify(cancelPwBtn !== null && cancelPwBtn.visible);
                        mouseClick(cancelPwBtn);
                    }

                    if (cat === "system") {
                        const detailFlick = _findByObjectName(settingsView, "settingsDetailFlick");
                        const resetAllBtn = _findByObjectName(settingsView, "systemResetAllOverridesBtn");
                        verify(detailFlick !== null && resetAllBtn !== null);
                        const pt = resetAllBtn.mapToItem(detailFlick.contentItem, 0, 0);
                        detailFlick.contentY = Math.max(0, Math.min(detailFlick.contentHeight - detailFlick.height, pt.y - 120));
                        wait(20);
                        waitForItemPolished(settingsView);
                        mouseClick(resetAllBtn);
                        const cancelBtn = _findByObjectName(settingsView, "systemResetAllCancelBtn");
                        verify(cancelBtn !== null && cancelBtn.visible, "Expected confirm-reset state after tapping resetAllBtn at width " + w);
                        _auditCurrentView("tablet@" + w + "/system-confirm-reset");
                        mouseClick(cancelBtn);
                        detailFlick.contentY = 0;
                    }
                }

                // Search / Overrides view
                settingsView.onlyOverridden = true;
                _auditCurrentView("tablet@" + w + "/overrides");
                settingsView.onlyOverridden = false;
                settingsView.searchQuery = "設定";
                _auditCurrentView("tablet@" + w + "/search-ja");
                settingsView.searchQuery = "";
            }
        }

        function test_dynamic_resize_setting_rows_and_overrides_no_overlap() {
            const settingRowSrc = _readRelativeFile("../../shell/surfaces/settings/SettingRow.qml");
            verify(settingRowSrc.length > 0, "SettingRow.qml must be readable");
            verify(settingRowSrc.indexOf("controlSlot.childrenRect") < 0,
                   "SettingRow.qml must not read controlSlot.childrenRect");
            verify(settingRowSrc.indexOf("anchors.right: root._useStacked") < 0
                   && settingRowSrc.indexOf("anchors.left: root._useStacked") < 0
                   && settingRowSrc.indexOf("anchors.top: root._useStacked") < 0
                   && settingRowSrc.indexOf("anchors.verticalCenter: root._useStacked") < 0,
                   "SettingRow.qml must not use conditional anchors on labelCol/controlSlot");

            const sysPowerSrc = _readRelativeFile("../../shell/surfaces/settings/SystemPowerPage.qml");
            verify(sysPowerSrc.length > 0, "SystemPowerPage.qml must be readable");
            verify(sysPowerSrc.indexOf("anchors.right: ovRow.isStacked") < 0
                   && sysPowerSrc.indexOf("anchors.left: ovRow.isStacked") < 0
                   && sysPowerSrc.indexOf("anchors.top: ovRow.isStacked") < 0
                   && sysPowerSrc.indexOf("anchors.verticalCenter: ovRow.isStacked") < 0,
                   "SystemPowerPage.qml ovRow must not use conditional anchors on ovInfoCol/ovResetWrap");

            _seedOverrides();
            Profile.hardwareInputAttached = false;
            verify(Profile.isTablet);

            const resizeSequence = [340, 860, 340, 1200];
            const cats = ["display", "audio", "network", "appearance", "shell", "tablet", "system"];
            const requiredDisplayLabels = [
                "Extra Dim (極低輝度)",
                "夜間照明 (Nightlight)",
                "常時適用 (時間帯を無視)",
                "HDR 保護"
            ];

            for (let ci = 0; ci < cats.length; ci++) {
                const cat = cats[ci];
                settingsView.searchQuery = "";
                settingsView.onlyOverridden = false;
                settingsView.width = 340;
                settingsView.activeCategory = cat;
                settingsView.drilldownShowingDetail = true;

                for (let ri = 0; ri < resizeSequence.length; ri++) {
                    const w = resizeSequence[ri];
                    settingsView.width = w;
                    const st = _auditCurrentView("resize@" + cat + "#" + ri + "(" + w + ")", true);

                    if (w === 340) {
                        verify(st.stackedRows > 0 && st.nonStackedRows === 0,
                               "Expected all rows stacked at 340px in " + cat + ", got " + JSON.stringify(st));
                        if (cat === "system") {
                            verify(st.overrideRows > 0 && st.stackedOverrideRows === st.overrideRows,
                                   "Expected all ovRows stacked at 340px, got " + JSON.stringify(st));
                        }
                    } else if (w === 860 || w === 1200) {
                        if (cat === "display") {
                            for (let li = 0; li < requiredDisplayLabels.length; li++) {
                                const target = requiredDisplayLabels[li];
                                verify(st.nonStackedLabels.indexOf(target) >= 0,
                                       "Expected DisplayPage row '" + target + "' non-stacked after resize to "
                                       + w + "px (step " + ri + "), got " + JSON.stringify(st.nonStackedLabels));
                            }
                        }
                        if (cat === "system") {
                            verify(st.nonStackedLabels.indexOf("バッテリー状態") >= 0,
                                   "Expected battery row non-stacked after resize to " + w + "px");
                            verify(st.nonStackedLabels.indexOf("Caffeine (スリープ抑止)") >= 0,
                                   "Expected Caffeine row non-stacked after resize to " + w + "px");
                            verify(st.overrideRows > 0 && st.nonStackedOverrideRows === st.overrideRows,
                                   "Expected all ovRows non-stacked after resize to " + w + "px, got " + JSON.stringify(st));
                        }
                    }
                }
            }
        }

        function test_desktop_widths_and_legacy_appearance_zero_overflow() {
            _seedOverrides();
            Config.setStateValue("convergence.override", "desktop");
            Config.setStateValue("theme.preset", "everforest");
            Profile.hardwareInputAttached = true;
            verify(!Profile.isTablet);

            const widths = [860, 1200];
            const cats = ["display", "audio", "network", "appearance", "shell", "system"];

            for (let wi = 0; wi < widths.length; wi++) {
                const w = widths[wi];
                settingsView.width = w;
                settingsView.searchQuery = "";
                settingsView.onlyOverridden = false;
                for (let ci = 0; ci < cats.length; ci++) {
                    const cat = cats[ci];
                    settingsView.activeCategory = cat;
                    settingsView.drilldownShowingDetail = true;
                    _auditCurrentView("desktop@" + w + "/" + cat, true);
                }
            }
            Profile.hardwareInputAttached = false;
        }
    }
}
