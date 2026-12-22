// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import Quickshell.Services.UPower
import "../../shell/core"
import "../../shell/services"

Item {
    id: root
    width: 200
    height: 200

    PowerService {
        id: powerService
    }

    TestCase {
        name: "PowerServicePersistenceTests"

        function _resetState() {
            PowerProfiles.hasPerformanceProfile = true;
            PowerProfiles.profile = PowerProfile.Balanced;
            powerService._lastAppliedPersistedKey = "";
            powerService._writingPersistedKey = false;
            powerService._hadPersistedOverride = false;
            Config.resetToDefaults();
        }

        function init() {
            _resetState();
        }

        function cleanup() {
            _resetState();
        }

        function test_set_and_cycle_persist_to_state() {
            powerService.setPowerProfile(PowerProfile.PowerSaver);
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
            compare(Config.stateData.tablet.power.powerProfile, "saver");
            compare(powerService.persistedProfileKey, "saver");

            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.Balanced);
            compare(Config.stateData.tablet.power.powerProfile, "balanced");

            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.Performance);
            compare(Config.stateData.tablet.power.powerProfile, "performance");

            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
            compare(Config.stateData.tablet.power.powerProfile, "saver");
        }

        function test_performance_fallback_without_hardware_support() {
            PowerProfiles.hasPerformanceProfile = false;
            powerService.setPowerProfileByKey("performance");
            compare(PowerProfiles.profile, PowerProfile.Balanced);
            compare(Config.stateData.tablet.power.powerProfile, "balanced");

            // Startup restore of persisted "performance" falls back to Balanced without rewriting state.
            Config.stateData = { tablet: { power: { powerProfile: "performance" } } };
            powerService._lastAppliedPersistedKey = "";
            powerService._hadPersistedOverride = false;
            PowerProfiles.profile = PowerProfile.PowerSaver;
            Config.loadConfigObject({});
            compare(PowerProfiles.profile, PowerProfile.Balanced);
            compare(Config.stateData.tablet.power.powerProfile, "performance");

            // Cycle skips performance when unsupported.
            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
            compare(Config.stateData.tablet.power.powerProfile, "saver");
            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.Balanced);
            compare(Config.stateData.tablet.power.powerProfile, "balanced");
            powerService.cyclePowerProfile();
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
        }

        function test_startup_restore_and_nix_reset() {
            // Persisted state restores profile on config load.
            PowerProfiles.profile = PowerProfile.Balanced;
            Config.stateData = { tablet: { power: { powerProfile: "saver" } } };
            Config.loadConfigObject({});
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
            compare(powerService.persistedProfileKey, "saver");

            // Clearing override with null Nix default restores balanced.
            verify(Config.clearStateValue("tablet.power.powerProfile"));
            compare(powerService.persistedProfileKey, "");
            compare(PowerProfiles.profile, PowerProfile.Balanced);

            // Clearing override with explicit Nix base restores Nix base value.
            Config.loadConfigObject({
                tablet: { power: { powerProfile: "saver" } }
            });
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
            powerService.setPowerProfileByKey("performance");
            compare(Config.stateData.tablet.power.powerProfile, "performance");
            compare(PowerProfiles.profile, PowerProfile.Performance);

            verify(Config.clearStateValue("tablet.power.powerProfile"));
            compare(powerService.persistedProfileKey, "saver");
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
        }

        function test_clear_all_without_power_override_leaves_profile_untouched() {
            PowerProfiles.profile = PowerProfile.PowerSaver;
            Config.setStateValue("theme.fontScale", 1.2);
            verify(Config.clearAllSettingOverrides());
            compare(PowerProfiles.profile, PowerProfile.PowerSaver);
        }

        function test_settings_pages_wire_config_keys() {
            const readRel = function(relPath) {
                const xhr = new XMLHttpRequest();
                xhr.open("GET", Qt.resolvedUrl(relPath), false);
                xhr.send();
                return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
            };

            const displayPage = readRel("../../shell/surfaces/settings/DisplayPage.qml");
            verify(displayPage.indexOf("configKey: \"tablet.display.refreshRate\"") >= 0);
            verify(displayPage.indexOf("既定 (自動)") >= 0);

            const systemPage = readRel("../../shell/surfaces/settings/SystemPowerPage.qml");
            verify(systemPage.indexOf("configKey: \"tablet.power.powerProfile\"") >= 0);
            verify(systemPage.indexOf("既定 (システム)") >= 0);
        }
    }
}
