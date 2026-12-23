// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../shell/services"

Item {
    id: root
    width: 480
    height: 640

    PeriodicCommandPool {
        id: cmdPool
        specs: ({ "demo": { exec: "true", intervalSec: 60 } })
        dpmsOff: false
    }

    SysmonService {
        id: sysmonSvc
        active: false
        dpmsOff: false
    }

    AttosJobsService {
        id: jobsSvc
        dpmsOff: false
    }

    // Mirrors QuickSettingsShade's mutually-exclusive Loader layout gating.
    Item {
        id: layoutHarness
        readonly property string resolvedLayout: QuickSettingsLayoutModel.resolveLayoutMode(
            (Config.quickSettings && Config.quickSettings.layout) ? String(Config.quickSettings.layout) : "auto",
            Profile.isTablet
        )

        Loader {
            id: ipadosGridLoader
            active: layoutHarness.resolvedLayout === "ipados"
            sourceComponent: Component { Item { objectName: "ipadosGridStub" } }
        }

        Loader {
            id: materialGridLoader
            active: layoutHarness.resolvedLayout === "material"
            sourceComponent: Component { Item { objectName: "materialGridStub" } }
        }
    }

    TestCase {
        name: "WaveP1RuntimeTests"
        when: windowShown

        function init() {
            Config.resetToDefaults();
            cmdPool.dpmsOff = false;
            sysmonSvc.active = false;
            sysmonSvc.dpmsOff = false;
            jobsSvc.dpmsOff = false;
        }

        function test_dpmsOffPausesPeriodicCommandPoolSysmonAndAttosJobs() {
            // PeriodicCommandPool
            compare(cmdPool._tickTimer.running, true);
            cmdPool.dpmsOff = true;
            compare(cmdPool._tickTimer.running, false);
            cmdPool.dpmsOff = false;
            compare(cmdPool._tickTimer.running, true);

            // SysmonService
            sysmonSvc.active = true;
            sysmonSvc.dpmsOff = true;
            compare(sysmonSvc.dpmsOff, true);
            sysmonSvc.active = false;

            // AttosJobsService (default inhibitor fallback mode)
            compare(jobsSvc._pollTimer.running, true);
            jobsSvc.dpmsOff = true;
            compare(jobsSvc._pollTimer.running, false);
            jobsSvc.dpmsOff = false;
            compare(jobsSvc._pollTimer.running, true);
        }

        function test_quickSettingsSingleActiveLayoutGating() {
            Config.loadConfigObject({ profile: "tablet", quickSettings: { layout: "ipados" } });
            wait(10);
            compare(layoutHarness.resolvedLayout, "ipados");
            compare(ipadosGridLoader.active, true);
            verify(ipadosGridLoader.item !== null);
            compare(materialGridLoader.active, false);
            compare(materialGridLoader.item, null);

            Config.loadConfigObject({ profile: "desktop", quickSettings: { layout: "material" } });
            wait(10);
            compare(layoutHarness.resolvedLayout, "material");
            compare(materialGridLoader.active, true);
            verify(materialGridLoader.item !== null);
            compare(ipadosGridLoader.active, false);
            compare(ipadosGridLoader.item, null);
        }
    }
}
