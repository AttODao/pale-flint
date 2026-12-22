import QtQuick
import QtTest
import "../../shell/core/AttosJobsModel.js" as AttosJobsModel

TestCase {
    name: "AttosJobsTests"

    function test_parse_real_status_json() {
        const raw = JSON.stringify({
            hostname: "attodesk",
            preparingForShutdown: true,
            paused: false,
            shutdownCountdownSec: 102,
            items: [
                {
                    id: "heavy-42",
                    title: "nix build .#pale-flint",
                    kind: "heavy",
                    owner: "hermes@attofort",
                    elapsedSec: 125,
                    memBytes: 3650722201,
                    stoppable: true
                },
                {
                    id: "ssh-9",
                    title: "hermes SSH session",
                    kind: "session",
                    owner: "hermes@attofort",
                    elapsedSec: 840
                }
            ]
        });

        const parsed = AttosJobsModel.parseStatusJson(raw);
        verify(parsed.valid);
        compare(parsed.host, "attodesk");
        compare(parsed.preparingForShutdown, true);
        compare(parsed.paused, false);
        compare(parsed.shutdownCountdownSec, 102);
        compare(parsed.items.length, 2);
        compare(parsed.items[0].id, "heavy-42");
        compare(parsed.items[0].title, "nix build .#pale-flint");
        compare(parsed.items[0].elapsedText, "2:05");
        compare(parsed.items[0].memoryText, "3.4GiB");
        compare(parsed.items[1].id, "ssh-9");
        compare(parsed.items[1].stoppable, true);
    }

    function test_login_grace_and_single_auto_open_latch() {
        const t0 = 1000000;
        let grace = AttosJobsModel.createGraceState(t0, 20);
        const holdStatus = AttosJobsModel.parseStatusJson(JSON.stringify({
            preparingForShutdown: true,
            items: [{ id: "j1", title: "nix build" }]
        }));
        const clearStatus = AttosJobsModel.parseStatusJson(JSON.stringify({
            preparingForShutdown: false,
            items: [{ id: "j1", title: "nix build" }]
        }));

        // Within 20s login grace: suppressed!
        let r1 = AttosJobsModel.evaluateAutoOpen(grace, holdStatus, t0 + 5000);
        compare(r1.shouldOpen, false);
        grace = r1.state;

        let r2 = AttosJobsModel.evaluateAutoOpen(grace, holdStatus, t0 + 19999);
        compare(r2.shouldOpen, false);
        grace = r2.state;

        // At 20s+: triggers ONCE!
        let r3 = AttosJobsModel.evaluateAutoOpen(grace, holdStatus, t0 + 20000);
        compare(r3.shouldOpen, true);
        grace = r3.state;

        // Subsequent polls during the same hold do NOT re-open.
        let r4 = AttosJobsModel.evaluateAutoOpen(grace, holdStatus, t0 + 25000);
        compare(r4.shouldOpen, false);
        grace = r4.state;

        // When preparingForShutdown clears, latch resets.
        let r5 = AttosJobsModel.evaluateAutoOpen(grace, clearStatus, t0 + 30000);
        compare(r5.shouldOpen, false);
        grace = r5.state;

        // A new shutdown-hold triggers auto-open again!
        let r6 = AttosJobsModel.evaluateAutoOpen(grace, holdStatus, t0 + 35000);
        compare(r6.shouldOpen, true);
    }

    function test_empty_items_never_auto_opens() {
        const t0 = 500000;
        const grace = AttosJobsModel.createGraceState(t0, 20);
        const emptyHold = AttosJobsModel.parseStatusJson(JSON.stringify({
            preparingForShutdown: true,
            items: []
        }));
        const r = AttosJobsModel.evaluateAutoOpen(grace, emptyHold, t0 + 60000);
        compare(r.shouldOpen, false);
    }

    function test_parse_logind_inhibitors_busctl_and_flat_formats() {
        const busctlJson = JSON.stringify({
            type: "a(ssssuu)",
            data: [[
                ["shutdown:sleep", "backup-daemon", "Snapshot running", "delay", 1000, 4242],
                ["idle", "mpv", "Video playback", "block", 1000, 5000],
                ["shutdown", "fwupd", "Updating firmware", "block", 0, 777]
            ]]
        });
        const parsedBusctl = AttosJobsModel.parseInhibitorsJson(busctlJson, true);
        verify(parsedBusctl.valid);
        compare(parsedBusctl.host, "systemd-logind");
        compare(parsedBusctl.preparingForShutdown, true);
        compare(parsedBusctl.items.length, 2);
        compare(parsedBusctl.items[0].kind, "delay");
        compare(parsedBusctl.items[0].stoppable, false);
        verify(parsedBusctl.items[0].title.indexOf("backup-daemon") >= 0);
        compare(parsedBusctl.items[1].pid, 777);

        const flatJson = JSON.stringify([
            { what: "shutdown", who: "nix-daemon", why: "System build", mode: "delay", uid: 0, pid: 123 }
        ]);
        const parsedFlat = AttosJobsModel.parseInhibitorsJson(flatJson, false);
        verify(parsedFlat.valid);
        compare(parsedFlat.preparingForShutdown, false);
        compare(parsedFlat.items.length, 1);
        compare(parsedFlat.items[0].stoppable, false);

        verify(AttosJobsModel.parsePreparingForShutdownJson('{"type":"b","data":true}'));
        verify(!AttosJobsModel.parsePreparingForShutdownJson('{"type":"b","data":false}'));
    }
}
