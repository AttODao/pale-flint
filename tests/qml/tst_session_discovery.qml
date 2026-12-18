import QtQuick
import QtTest
import "../../shell/core/SessionDiscovery.js" as SessionDiscovery

TestCase {
    name: "SessionDiscoveryTests"

    function test_nodisplay_dropped_before_name_dedup() {
        // Higher-priority file with same Name= has NoDisplay=true, while a distinct
        // .desktop file later provides the visible session with the same Name=.
        // NoDisplay=true MUST be dropped BEFORE Name= deduplication!
        const entries = [
            {
                filePath: "/usr/share/wayland-sessions/hyprland-hidden.desktop",
                content: "[Desktop Entry]\nName=Hyprland (pale-flint)\nExec=Hyprland\nNoDisplay=true\nType=Application\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/hyprland-pale-flint.desktop",
                content: "[Desktop Entry]\nName=Hyprland (pale-flint)\nExec=uwsm start -- hyprland-pale-flint.desktop\nDesktopNames=Hyprland\nType=Application\n"
            }
        ];
        const sessions = SessionDiscovery.discoverSessions(entries);
        compare(sessions.length, 1);
        compare(sessions[0].name, "Hyprland (pale-flint)");
        compare(sessions[0].execArgv, ["uwsm", "start", "--", "hyprland-pale-flint.desktop"]);
        compare(sessions[0].desktopNames, ["Hyprland"]);
    }

    function test_hidden_dropped_before_name_dedup() {
        const entries = [
            {
                filePath: "/usr/local/share/wayland-sessions/strata-old.desktop",
                content: "[Desktop Entry]\nName=Strata\nExec=/bin/false\nHidden=true\nType=Application\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/strata.desktop",
                content: "[Desktop Entry]\nName=Strata\nExec=strata-headless-session\nType=Application\n"
            }
        ];
        const sessions = SessionDiscovery.discoverSessions(entries);
        compare(sessions.length, 1);
        compare(sessions[0].name, "Strata");
        compare(sessions[0].execArgv, ["strata-headless-session"]);
    }

    function test_dotfiles_sessions_and_raw_hyprland_shadowed() {
        // Models dotfiles: hyprland-uwsm-only shadows raw hyprland.desktop with NoDisplay=true,
        // while Hyprland (pale-flint), Hyprland (uwsm-managed), and Strata appear cleanly in order.
        const entries = [
            {
                filePath: "/usr/local/share/wayland-sessions/hyprland.desktop",
                content: "[Desktop Entry]\nName=Hyprland\nExec=Hyprland\nNoDisplay=true\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/hyprland.desktop",
                content: "[Desktop Entry]\nName=Hyprland\nExec=Hyprland\nType=Application\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/01-hyprland-pale-flint.desktop",
                content: "[Desktop Entry]\nName=Hyprland (pale-flint)\nExec=uwsm start -- hyprland-pale-flint.desktop\nDesktopNames=Hyprland\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/02-hyprland-uwsm.desktop",
                content: "[Desktop Entry]\nName=Hyprland (uwsm-managed)\nExec=uwsm start -- hyprland-uwsm.desktop\nDesktopNames=Hyprland\n"
            },
            {
                filePath: "/run/current-system/sw/share/wayland-sessions/03-strata.desktop",
                content: "[Desktop Entry]\nName=Strata\nExec=strata-headless-session %U\n"
            },
            {
                filePath: "/usr/share/wayland-sessions/dup-strata.desktop",
                content: "[Desktop Entry]\nName=Strata\nExec=strata-dup\n"
            }
        ];
        const sessions = SessionDiscovery.discoverSessions(entries);
        compare(sessions.length, 3);
        compare(sessions[0].name, "Hyprland (pale-flint)");
        compare(sessions[1].name, "Hyprland (uwsm-managed)");
        compare(sessions[2].name, "Strata");
        // Field code %U stripped from Exec=
        compare(sessions[2].execArgv, ["strata-headless-session"]);

        const def = SessionDiscovery.selectDefaultSession(sessions, "Hyprland (pale-flint)");
        compare(def.name, "Hyprland (pale-flint)");
        const fallback = SessionDiscovery.selectDefaultSession(sessions, "NonExistent");
        compare(fallback.name, "Hyprland (pale-flint)");
    }

    function test_resolve_session_dirs() {
        const dirs = SessionDiscovery.resolveSessionDirs(
            "/run/current-system/sw/share:/etc/profiles/per-user/attodao/share",
            ["/custom/wayland-sessions"]
        );
        compare(dirs[0], "/custom/wayland-sessions");
        verify(dirs.indexOf("/usr/local/share/wayland-sessions") !== -1);
        verify(dirs.indexOf("/run/current-system/sw/share/wayland-sessions") !== -1);
        verify(dirs.indexOf("/etc/profiles/per-user/attodao/share/wayland-sessions") !== -1);
    }
}
