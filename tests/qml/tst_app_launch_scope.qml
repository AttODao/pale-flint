import QtQuick
import QtTest
import "../../shell/core/AppLaunchModel.js" as AppLaunchModel

TestCase {
    id: testCase
    name: "AppLaunchScopeTests"

    function test_cleanExecCommandStripsFieldCodes() {
        compare(
            AppLaunchModel.cleanExecCommand("firefox --new-window %u %F"),
            "firefox --new-window"
        );
        compare(
            AppLaunchModel.cleanExecCommand("/usr/bin/code %f %U %d %D %n %N %i %c %k %v %m"),
            "/usr/bin/code"
        );
        compare(
            AppLaunchModel.cleanExecCommand("my-app --ratio 50%% %u"),
            "my-app --ratio 50%"
        );
        compare(AppLaunchModel.cleanExecCommand(""), "");
    }

    function test_splitCommandArgvHandlesQuotes() {
        var argv = AppLaunchModel.splitCommandArgv("env FOO=\"bar baz\" /usr/bin/app --title 'Hello World' %U");
        compare(argv.length, 5);
        compare(argv[0], "env");
        compare(argv[1], "FOO=bar baz");
        compare(argv[2], "/usr/bin/app");
        compare(argv[3], "--title");
        compare(argv[4], "Hello World");
    }

    function test_sanitizeUnitHint() {
        compare(AppLaunchModel.sanitizeUnitHint("org.mozilla.Firefox.desktop"), "org.mozilla.firefox");
        compare(AppLaunchModel.sanitizeUnitHint("  My App / Foo!  "), "my-app-foo");
        compare(AppLaunchModel.sanitizeUnitHint(""), "app");
    }

    function test_buildScopedLaunchArgvModes() {
        var cmd = ["firefox", "--new-window"];

        // auto with uwsm prefers uwsm
        var autoUwsm = AppLaunchModel.buildScopedLaunchArgv(
            "auto", cmd, "firefox.desktop", { hasUwsm: true, hasSystemdRun: true }, "42"
        );
        compare(autoUwsm, ["uwsm", "app", "-t", "service", "--", "firefox", "--new-window"]);

        // auto without uwsm falls back to systemd-run
        var autoSystemd = AppLaunchModel.buildScopedLaunchArgv(
            "auto", cmd, "org.mozilla.Firefox.desktop", { hasUwsm: false, hasSystemdRun: true }, "abc123"
        );
        compare(autoSystemd, [
            "systemd-run", "--user", "--scope", "--slice=app.slice",
            "--unit=app-pale-flint-org.mozilla.firefox-abc123",
            "--", "firefox", "--new-window"
        ]);

        // auto with neither falls back directly to commandArgv
        var autoNone = AppLaunchModel.buildScopedLaunchArgv(
            "auto", cmd, "firefox", { hasUwsm: false, hasSystemdRun: false }, "1"
        );
        compare(autoNone, ["firefox", "--new-window"]);

        // explicit uwsm mode
        var explicitUwsm = AppLaunchModel.buildScopedLaunchArgv(
            "uwsm", cmd, "firefox", { hasUwsm: true, hasSystemdRun: false }, "1"
        );
        compare(explicitUwsm, ["uwsm", "app", "-t", "service", "--", "firefox", "--new-window"]);

        // explicit systemd-run mode even when uwsm is present
        var explicitSystemd = AppLaunchModel.buildScopedLaunchArgv(
            "systemd-run", cmd, "My App!", { hasUwsm: true, hasSystemdRun: true }, "99"
        );
        compare(explicitSystemd, [
            "systemd-run", "--user", "--scope", "--slice=app.slice",
            "--unit=app-pale-flint-my-app-99",
            "--", "firefox", "--new-window"
        ]);

        // off mode always returns raw argv
        var offMode = AppLaunchModel.buildScopedLaunchArgv(
            "off", cmd, "firefox", { hasUwsm: true, hasSystemdRun: true }, "1"
        );
        compare(offMode, ["firefox", "--new-window"]);
    }

    function test_findMatchingToplevel() {
        var toplevels = [
            { address: "0xstashed", className: "floorp", workspaceId: -99, workspaceName: "special:pf-stash" },
            { address: "0xfloorp", className: "floorp", workspaceId: 2, workspaceName: "2" },
            { address: "0xfoot", className: "foot", workspaceId: 2, workspaceName: "2" },
            { address: "0xfiles", className: "org.gnome.Nautilus", workspaceId: 2, workspaceName: "2" },
            { address: "0xhermes", className: "hermes", workspaceId: 3, workspaceName: "3" },
            { address: "0xonly-stash", className: "obsidian", workspaceId: -99, workspaceName: "special:pf-stash" }
        ];

        // Prefers non-special workspace window over stashed window appearing earlier in list.
        var floorp = AppLaunchModel.findMatchingToplevel("floorp", toplevels);
        verify(floorp !== null);
        compare(floorp.address, "0xfloorp");

        // Falls back to stashed window when no non-special match exists.
        var obs = AppLaunchModel.findMatchingToplevel("md.obsidian.Obsidian", toplevels);
        verify(obs !== null);
        compare(obs.address, "0xonly-stash");

        // footclient <-> foot alias both directions.
        var footFromClient = AppLaunchModel.findMatchingToplevel("footclient", toplevels);
        verify(footFromClient !== null);
        compare(footFromClient.address, "0xfoot");

        var footClientList = [{ address: "0xfc", className: "footclient", workspaceId: 2 }];
        var clientFromFoot = AppLaunchModel.findMatchingToplevel("foot", footClientList);
        verify(clientFromFoot !== null);
        compare(clientFromFoot.address, "0xfc");

        // startupWMClass matching.
        var filesByWm = AppLaunchModel.findMatchingToplevel(
            { id: "org.gnome.Files.desktop", startupWMClass: "org.gnome.Nautilus", execString: "nautilus" },
            toplevels
        );
        verify(filesByWm !== null);
        compare(filesByWm.address, "0xfiles");

        // org.gnome.Nautilus direct and stem matching.
        var filesDirect = AppLaunchModel.findMatchingToplevel("org.gnome.Nautilus", toplevels);
        verify(filesDirect !== null);
        compare(filesDirect.address, "0xfiles");

        var filesStem = AppLaunchModel.findMatchingToplevel("nautilus", toplevels);
        verify(filesStem !== null);
        compare(filesStem.address, "0xfiles");

        // com.nousresearch.hermes matching running class "hermes".
        var hermes = AppLaunchModel.findMatchingToplevel("com.nousresearch.hermes", toplevels);
        verify(hermes !== null);
        compare(hermes.address, "0xhermes");

        // Array-like Qt6 QVariantList-shaped toplevels.
        var variantList = {
            length: 1,
            0: { address: "0xvar", className: "foot", workspaceId: 2 }
        };
        verify(!Array.isArray(variantList));
        var varMatch = AppLaunchModel.findMatchingToplevel("footclient", variantList);
        verify(varMatch !== null);
        compare(varMatch.address, "0xvar");

        // Returns null when no matching window is open.
        compare(AppLaunchModel.findMatchingToplevel("thunderbird", toplevels), null);
    }
}
