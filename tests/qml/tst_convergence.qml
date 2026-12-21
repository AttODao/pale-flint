import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/ConvergenceModel.js" as ConvergenceModel

TestCase {
    id: tc
    name: "Convergence"

    function init() {
        Config.resetToDefaults();
        Config.loadConfigObject({
            profile: "tablet",
            convergence: {
                autoSwitch: true,
                override: "auto",
                keepTabletGestures: true
            }
        });
        Profile.hardwareInputAttached = false;
    }

    function test_ignores_futaba_virtual_keyboard_and_buttons() {
        const devices = {
            keyboards: [
                { name: "futaba-virtual-keyboard" },
                { name: "futaba" },
                { name: "gpio-keys" },
                { name: "pmic_pon" },
                { name: "Power Button" }
            ],
            mice: [
                { name: "goodix-ts-touchscreen" },
                { name: "virtual-pointer" }
            ]
        };
        const info = ConvergenceModel.classifyDevices(devices);
        compare(info.physicalKeyboardCount, 0);
        compare(info.physicalPointerCount, 0);
        compare(info.hardwareInputAttached, false);

        Profile.hardwareInputAttached = info.hardwareInputAttached;
        compare(Profile.activeProfile, "tablet");
        compare(Profile.isTablet, true);
        compare(Profile.keepTabletGestures, true);
    }

    function test_ignores_attopad_hardware_button_keyboards() {
        const devices = {
            keyboards: [
                { name: "futaba" },
                { name: "gpio-keys" },
                { name: "pmic_pwrkey" },
                { name: "pmic_resin" },
                { name: "yupei-lid-sleep" }
            ],
            mice: []
        };
        const info = ConvergenceModel.classifyDevices(devices);
        compare(info.physicalKeyboardCount, 0);
        compare(info.physicalPointerCount, 0);
        compare(info.hardwareInputAttached, false);

        const resolved = ConvergenceModel.resolveEffectiveProfile(
            "tablet", true, "auto", info.hardwareInputAttached, true
        );
        compare(resolved.effectiveProfile, "tablet");
        compare(resolved.convergedToLaptop, false);

        Profile.hardwareInputAttached = info.hardwareInputAttached;
        compare(Profile.activeProfile, "tablet");
        compare(Profile.isTablet, true);
    }

    function test_ignores_bluez_mcs_mcp_and_avrcp_virtual_keyboards() {
        const devices = {
            keyboards: [
                { name: "attopad-(mcs)", main: true },
                { name: "attopad (MCS)" },
                { name: "Nothing Headphone (AVRCP)" },
                { name: "Audio Device (MCP)" },
                { name: "Bluetooth Media Control" }
            ],
            mice: []
        };
        const info = ConvergenceModel.classifyDevices(devices);
        compare(info.physicalKeyboardCount, 0);
        compare(info.physicalPointerCount, 0);
        compare(info.hardwareInputAttached, false);

        Profile.hardwareInputAttached = info.hardwareInputAttached;
        compare(Profile.activeProfile, "tablet");
        compare(Profile.isTablet, true);
    }

    function test_switches_on_physical_keyboard_attach_keeping_tablet_gestures() {
        const devices = {
            keyboards: [
                { name: "futaba-virtual-keyboard" },
                { name: "Keychron K3 Bluetooth Keyboard" }
            ],
            mice: []
        };
        const info = ConvergenceModel.classifyDevices(devices);
        compare(info.physicalKeyboardCount, 1);
        compare(info.hardwareInputAttached, true);

        // Default Owner #1A target mode is "windowed": keeps activeProfile = "tablet".
        Profile.hardwareInputAttached = info.hardwareInputAttached;
        compare(Profile.activeProfile, "tablet");
        compare(Profile.isTablet, true);
        compare(Profile.isTabletWindowed, true);
        compare(Profile.isConverged, true);
        compare(Profile.isTabletDevice, true);
        compare(Profile.keepTabletGestures, true);

        // Explicit opt-in tabletTargetMode = "laptop" switches to laptop density.
        Config.setStateValue("convergence.tabletTargetMode", "laptop");
        compare(Profile.activeProfile, "laptop");
        compare(Profile.isLaptop, true);
        compare(Profile.isTabletDevice, true);
        compare(Profile.keepTabletGestures, true);
    }

    function test_respects_manual_override_and_auto_switch_disabled() {
        Config.setStateValue("convergence.tabletTargetMode", "laptop");
        Profile.hardwareInputAttached = true;
        compare(Profile.activeProfile, "laptop");

        // Manual override to tablet wins over attached physical keyboard
        Profile.setConvergenceOverride("tablet");
        compare(Profile.activeProfile, "tablet");
        compare(Profile.isTablet, true);

        // Return to auto -> back to laptop while keyboard is attached
        Profile.setConvergenceOverride("auto");
        compare(Profile.activeProfile, "laptop");

        // Disable autoSwitch -> stays tablet even with keyboard attached
        Config.setStateValue("convergence.autoSwitch", false);
        compare(Profile.activeProfile, "tablet");
    }

    function test_pure_resolver() {
        const rDefault = ConvergenceModel.resolveEffectiveProfile("tablet", true, "auto", true, true);
        compare(rDefault.effectiveProfile, "tablet");
        compare(rDefault.isConverged, true);
        compare(rDefault.convergedToWindowed, true);
        compare(rDefault.convergedToLaptop, false);
        compare(rDefault.keepTabletGestures, true);

        const rLaptop = ConvergenceModel.resolveEffectiveProfile("tablet", true, "auto", true, true, "laptop");
        compare(rLaptop.effectiveProfile, "laptop");
        compare(rLaptop.isConverged, true);
        compare(rLaptop.convergedToLaptop, true);
        compare(rLaptop.convergedToWindowed, false);
        compare(rLaptop.keepTabletGestures, true);

        const r2 = ConvergenceModel.resolveEffectiveProfile("tablet", true, "tablet", true, true, "laptop");
        compare(r2.effectiveProfile, "tablet");
        compare(r2.isConverged, false);
        compare(r2.convergedToLaptop, false);
    }
}
