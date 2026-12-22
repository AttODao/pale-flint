// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/NightlightModel.js" as NightlightModel

TestCase {
    name: "NightlightTests"

    function _readRel(relPath) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(relPath), false);
        xhr.send();
        return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
    }

    function _atTime(hour, minute) {
        return new Date(2026, 5, 15, hour, minute, 0, 0);
    }

    function test_constants_and_clamp_snap() {
        compare(NightlightModel.MIN_TEMP, 2500);
        compare(NightlightModel.MAX_TEMP, 6500);
        compare(NightlightModel.STEP_TEMP, 100);
        compare(NightlightModel.DEFAULT_DAY_TEMP, 6500);
        compare(NightlightModel.DEFAULT_NIGHT_TEMP, 4500);
        compare(NightlightModel.DEFAULT_NIGHT_START, "18:00");
        compare(NightlightModel.DEFAULT_NIGHT_END, "06:00");
        compare(NightlightModel.TRANSITION_MINUTES, 30);

        compare(NightlightModel.clampTemp(1200, 4500), 2500);
        compare(NightlightModel.clampTemp(9000, 4500), 6500);
        compare(NightlightModel.clampTemp(4321.7, 4500), 4322);
        compare(NightlightModel.clampTemp(NaN, 4800), 4800);
        compare(NightlightModel.clampTemp(undefined, 6500), 6500);
        compare(NightlightModel.clampTemp(null, 5200), 5200);
        compare(NightlightModel.clampTemp("", 5100), 5100);
        compare(NightlightModel.clampTemp(false, 4500), 4500);
        compare(NightlightModel.clampTemp(true, 4500), 4500);

        compare(NightlightModel.snapTemp(2500, 4500), 2500);
        compare(NightlightModel.snapTemp(2549, 4500), 2500);
        compare(NightlightModel.snapTemp(2550, 4500), 2600);
        compare(NightlightModel.snapTemp(4440, 4500), 4400);
        compare(NightlightModel.snapTemp(4460, 4500), 4500);
        compare(NightlightModel.snapTemp(6499, 6500), 6500);
        compare(NightlightModel.snapTemp(100, 4500), 2500);
        compare(NightlightModel.snapTemp(9999, 6500), 6500);
        compare(NightlightModel.snapTemp(NaN, 4230), 4200);
    }

    function test_time_parse_and_format() {
        compare(NightlightModel.parseTimeMinutes("00:00", 123), 0);
        compare(NightlightModel.parseTimeMinutes("06:00", 123), 360);
        compare(NightlightModel.parseTimeMinutes("18:30", 123), 1110);
        compare(NightlightModel.parseTimeMinutes("23:59", 123), 1439);
        compare(NightlightModel.parseTimeMinutes(" 7:05 ", 123), 425);
        compare(NightlightModel.parseTimeMinutes("24:00", 360), 360);
        compare(NightlightModel.parseTimeMinutes("12:60", 360), 360);
        compare(NightlightModel.parseTimeMinutes("bad", 1080), 1080);
        compare(NightlightModel.parseTimeMinutes(null, 1080), 1080);

        compare(NightlightModel.formatTimeMinutes(0), "00:00");
        compare(NightlightModel.formatTimeMinutes(360), "06:00");
        compare(NightlightModel.formatTimeMinutes(1110), "18:30");
        compare(NightlightModel.formatTimeMinutes(1439), "23:59");
        compare(NightlightModel.formatTimeMinutes(1440), "00:00");
        compare(NightlightModel.formatTimeMinutes(-1), "23:59");
    }

    function test_resolve_disabled_and_forced() {
        const off = NightlightModel.resolveSchedule(
            { enabled: false, force: true, dayTemp: 5500, nightTemp: 3200 },
            _atTime(22, 0)
        );
        compare(off.enabled, false);
        compare(off.active, false);
        compare(off.force, false);
        compare(off.phase, "off");
        compare(off.targetTemp, 6500);

        const forcedNoon = NightlightModel.resolveSchedule(
            {
                enabled: true,
                force: true,
                dayTemp: 6200,
                nightTemp: 3400,
                nightStart: "18:00",
                nightEnd: "06:00"
            },
            _atTime(12, 0)
        );
        compare(forcedNoon.enabled, true);
        compare(forcedNoon.active, true);
        compare(forcedNoon.force, true);
        compare(forcedNoon.phase, "forced");
        compare(forcedNoon.targetTemp, 3400);

        const forcedNight = NightlightModel.resolveSchedule(
            { enabled: true, force: true, dayTemp: 5000, nightTemp: 2800 },
            _atTime(2, 30)
        );
        compare(forcedNight.phase, "forced");
        compare(forcedNight.targetTemp, 2800);
    }

    function test_resolve_overnight_schedule_and_transitions() {
        const cfg = {
            enabled: true,
            force: false,
            dayTemp: 6500,
            nightTemp: 4500,
            nightStart: "18:00",
            nightEnd: "06:00"
        };

        const noon = NightlightModel.resolveSchedule(cfg, _atTime(12, 0));
        compare(noon.phase, "day");
        compare(noon.targetTemp, 6500);

        const beforeRamp = NightlightModel.resolveSchedule(cfg, _atTime(17, 30));
        compare(beforeRamp.phase, "day");
        compare(beforeRamp.targetTemp, 6500);

        const eveningMid = NightlightModel.resolveSchedule(cfg, _atTime(17, 45));
        compare(eveningMid.phase, "transition");
        compare(eveningMid.targetTemp, 5500);

        const nightStart = NightlightModel.resolveSchedule(cfg, _atTime(18, 0));
        compare(nightStart.phase, "night");
        compare(nightStart.targetTemp, 4500);

        const midnight = NightlightModel.resolveSchedule(cfg, _atTime(0, 0));
        compare(midnight.phase, "night");
        compare(midnight.targetTemp, 4500);

        const beforeMorning = NightlightModel.resolveSchedule(cfg, _atTime(5, 59));
        compare(beforeMorning.phase, "night");
        compare(beforeMorning.targetTemp, 4500);

        const morningStart = NightlightModel.resolveSchedule(cfg, _atTime(6, 0));
        compare(morningStart.phase, "transition");
        compare(morningStart.targetTemp, 4500);

        const morningMid = NightlightModel.resolveSchedule(cfg, _atTime(6, 15));
        compare(morningMid.phase, "transition");
        compare(morningMid.targetTemp, 5500);

        const morningEnd = NightlightModel.resolveSchedule(cfg, _atTime(6, 30));
        compare(morningEnd.phase, "day");
        compare(morningEnd.targetTemp, 6500);
    }

    function test_resolve_same_day_and_edge_schedules() {
        const sameDayCfg = {
            enabled: true,
            force: false,
            dayTemp: 6000,
            nightTemp: 3600,
            nightStart: "10:00",
            nightEnd: "16:00"
        };

        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(8, 0)).phase, "day");
        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(8, 0)).targetTemp, 6000);

        const rampIn = NightlightModel.resolveSchedule(sameDayCfg, _atTime(9, 45));
        compare(rampIn.phase, "transition");
        compare(rampIn.targetTemp, 4800);

        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(12, 0)).phase, "night");
        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(12, 0)).targetTemp, 3600);

        const rampOut = NightlightModel.resolveSchedule(sameDayCfg, _atTime(16, 15));
        compare(rampOut.phase, "transition");
        compare(rampOut.targetTemp, 4800);

        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(20, 0)).phase, "day");
        compare(NightlightModel.resolveSchedule(sameDayCfg, _atTime(20, 0)).targetTemp, 6000);

        // Equal dayTemp === nightTemp avoids transition states.
        const flatCfg = {
            enabled: true,
            force: false,
            dayTemp: 4200,
            nightTemp: 4200,
            nightStart: "18:00",
            nightEnd: "06:00"
        };
        const flatEvening = NightlightModel.resolveSchedule(flatCfg, _atTime(17, 45));
        compare(flatEvening.phase, "day");
        compare(flatEvening.targetTemp, 4200);
        const flatNight = NightlightModel.resolveSchedule(flatCfg, _atTime(21, 0));
        compare(flatNight.phase, "night");
        compare(flatNight.targetTemp, 4200);

        // Midnight wrap-around transition (start at 00:15, test at 00:00).
        const wrapCfg = {
            enabled: true,
            force: false,
            dayTemp: 6000,
            nightTemp: 4000,
            nightStart: "00:15",
            nightEnd: "06:00"
        };
        const wrapMid = NightlightModel.resolveSchedule(wrapCfg, _atTime(0, 0));
        compare(wrapMid.phase, "transition");
        compare(wrapMid.targetTemp, 5000);

        // Equal start/end treated as continuous night.
        const eqBounds = NightlightModel.resolveSchedule(
            { enabled: true, force: false, dayTemp: 6500, nightTemp: 3900, nightStart: "12:00", nightEnd: "12:00" },
            _atTime(3, 0)
        );
        compare(eqBounds.phase, "night");
        compare(eqBounds.targetTemp, 3900);

        // Inverted temps (dayTemp < nightTemp) interpolate cleanly too.
        const inverted = NightlightModel.resolveSchedule(
            { enabled: true, force: false, dayTemp: 3500, nightTemp: 4500, nightStart: "18:00", nightEnd: "06:00" },
            _atTime(17, 45)
        );
        compare(inverted.phase, "transition");
        compare(inverted.targetTemp, 4000);
    }

    function test_backend_commands_and_wlsunset_safety() {
        const inactive = { enabled: false, active: false, force: false, targetTemp: 6500, phase: "off" };
        compare(NightlightModel.buildBackendCommand("hyprsunset", inactive, {}).length, 0);
        compare(NightlightModel.buildBackendCommand("wlsunset", inactive, {}).length, 0);

        const cfgNormal = {
            enabled: true,
            force: false,
            dayTemp: 6000,
            nightTemp: 4000,
            nightStart: "19:30",
            nightEnd: "06:45"
        };
        const resNormal = NightlightModel.resolveSchedule(cfgNormal, _atTime(12, 0));
        compare(NightlightModel.buildBackendCommand("hyprsunset", resNormal, cfgNormal),
            ["hyprsunset", "-t", "6000"]);
        compare(NightlightModel.buildBackendCommand("wlsunset", resNormal, cfgNormal),
            ["wlsunset", "-T", "6000", "-t", "4000", "-S", "06:45", "-s", "19:30"]);
        compare(NightlightModel.buildBackendCommand("unknown", resNormal, cfgNormal), []);

        // force=true always uses -T > -t with constant schedule on wlsunset.
        const cfgForced = {
            enabled: true,
            force: true,
            dayTemp: 6500,
            nightTemp: 3500,
            nightStart: "18:00",
            nightEnd: "06:00"
        };
        const resForced = NightlightModel.resolveSchedule(cfgForced, _atTime(12, 0));
        compare(NightlightModel.buildBackendCommand("hyprsunset", resForced, cfgForced),
            ["hyprsunset", "-t", "3500"]);
        compare(NightlightModel.buildBackendCommand("wlsunset", resForced, cfgForced),
            ["wlsunset", "-T", "3501", "-t", "3500", "-S", "00:00", "-s", "00:01"]);

        // dayTemp <= nightTemp strictly maintains -T > -t on wlsunset.
        const cfgEqual = {
            enabled: true,
            force: false,
            dayTemp: 4500,
            nightTemp: 4500,
            nightStart: "18:00",
            nightEnd: "06:00"
        };
        const resEqual = NightlightModel.resolveSchedule(cfgEqual, _atTime(21, 0));
        const cmdEqual = NightlightModel.buildBackendCommand("wlsunset", resEqual, cfgEqual);
        compare(cmdEqual, ["wlsunset", "-T", "4501", "-t", "4500", "-S", "00:00", "-s", "00:01"]);
        verify(Number(cmdEqual[2]) > Number(cmdEqual[4]));

        const cfgMax = {
            enabled: true,
            force: false,
            dayTemp: 6500,
            nightTemp: 6500,
            nightStart: "18:00",
            nightEnd: "06:00"
        };
        const resMax = NightlightModel.resolveSchedule(cfgMax, _atTime(21, 0));
        const cmdMax = NightlightModel.buildBackendCommand("wlsunset", resMax, cfgMax);
        compare(cmdMax, ["wlsunset", "-T", "6500", "-t", "6499", "-S", "00:00", "-s", "00:01"]);
        verify(Number(cmdMax[2]) > Number(cmdMax[4]));

        const cfgInverted = {
            enabled: true,
            force: false,
            dayTemp: 3200,
            nightTemp: 4600,
            nightStart: "18:00",
            nightEnd: "06:00"
        };
        const resInvDay = NightlightModel.resolveSchedule(cfgInverted, _atTime(12, 0));
        const cmdInvDay = NightlightModel.buildBackendCommand("wlsunset", resInvDay, cfgInverted);
        compare(cmdInvDay, ["wlsunset", "-T", "3201", "-t", "3200", "-S", "00:00", "-s", "00:01"]);
        verify(Number(cmdInvDay[2]) > Number(cmdInvDay[4]));
    }

    function test_needs_periodic_schedule_tick() {
        const inactive = { enabled: false, active: false, force: false, targetTemp: 6500, phase: "off" };
        const activeSched = { enabled: true, active: true, force: false, targetTemp: 6500, phase: "day" };
        const activeForced = { enabled: true, active: true, force: true, targetTemp: 4500, phase: "forced" };

        compare(NightlightModel.needsPeriodicScheduleTick("hyprsunset", inactive, {}), false);
        compare(NightlightModel.needsPeriodicScheduleTick("hyprsunset", activeForced, {}), false);
        compare(NightlightModel.needsPeriodicScheduleTick("hyprsunset", activeSched, { dayTemp: 6500, nightTemp: 4500 }), true);

        compare(NightlightModel.needsPeriodicScheduleTick("wlsunset", activeForced, { dayTemp: 6500, nightTemp: 4500 }), false);
        compare(NightlightModel.needsPeriodicScheduleTick("wlsunset", activeSched, { dayTemp: 6500, nightTemp: 4500 }), false);
        compare(NightlightModel.needsPeriodicScheduleTick("wlsunset", activeSched, { dayTemp: 4500, nightTemp: 4500 }), true);
        compare(NightlightModel.needsPeriodicScheduleTick("wlsunset", activeSched, { dayTemp: 3500, nightTemp: 4500 }), true);
        compare(NightlightModel.needsPeriodicScheduleTick("unknown", activeSched, { dayTemp: 6500, nightTemp: 4500 }), false);
    }

    function test_config_defaults_and_wiring() {
        Config.resetToDefaults();
        compare(Config.nightlight.enabled, false);
        compare(Config.nightlight.force, false);
        compare(Config.nightlight.dayTemp, 6500);
        compare(Config.nightlight.nightTemp, 4500);
        compare(Config.nightlight.nightStart, "18:00");
        compare(Config.nightlight.nightEnd, "06:00");

        const modelSrc = _readRel("../../shell/core/NightlightModel.js");
        verify(modelSrc.length > 0);
        verify(modelSrc.indexOf("import Quickshell") < 0);
        verify(modelSrc.indexOf("QtQuick") < 0);

        const svcSrc = _readRel("../../shell/services/NightlightService.qml");
        verify(svcSrc.length > 0);
        verify(svcSrc.indexOf("function setForce(") >= 0);
        verify(svcSrc.indexOf("function setDayTemp(") >= 0);
        verify(svcSrc.indexOf("function setNightTemp(") >= 0);
        verify(svcSrc.indexOf("interval: 120") >= 0);
        verify(svcSrc.indexOf("interval: 60000") >= 0);
        verify(svcSrc.indexOf("NightlightModel.resolveSchedule") >= 0);
        verify(svcSrc.indexOf("NightlightModel.buildBackendCommand") >= 0);
        verify(svcSrc.indexOf("NightlightModel.needsPeriodicScheduleTick") >= 0);

        const displaySrc = _readRel("../../shell/surfaces/settings/DisplayPage.qml");
        verify(displaySrc.length > 0);
        verify(displaySrc.indexOf("configKey: \"nightlight.force\"") >= 0);
        verify(displaySrc.indexOf("configKey: \"nightlight.nightTemp\"") >= 0);
        verify(displaySrc.indexOf("configKey: \"nightlight.dayTemp\"") >= 0);
        verify(displaySrc.indexOf("from: NightlightModel.MIN_TEMP") >= 0);
        verify(displaySrc.indexOf("to: NightlightModel.MAX_TEMP") >= 0);
        const dayIdx = displaySrc.indexOf("configKey: \"nightlight.dayTemp\"");
        const hdrIdx = displaySrc.indexOf("id: hdrRow");
        verify(dayIdx >= 0 && hdrIdx > dayIdx);
        const dayBlock = displaySrc.slice(dayIdx, hdrIdx);
        verify(dayBlock.indexOf("ChannelSlider {") >= 0);
        verify(dayBlock.indexOf("SegmentedChoiceRow {") < 0);

        const qsGridSrc = _readRel("../../shell/components/QuickSettingsTileGrid.qml");
        verify(qsGridSrc.indexOf("常時 ") >= 0);
    }
}
