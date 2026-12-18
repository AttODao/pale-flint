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
}
