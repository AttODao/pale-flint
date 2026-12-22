import QtQuick
import QtTest
import "../../shell/core/UserDiscovery.js" as UserDiscovery

TestCase {
    name: "UserDiscoveryTests"

    function test_parse_passwd_filters_system_nobody_and_invalid_shells() {
        const passwd = [
            "# comment line",
            "root:x:0:0:System administrator:/root:/run/current-system/sw/bin/bash",
            "bin:x:1:1:bin:/:/sbin/nologin",
            "greeter:x:998:998:greetd user:/var/lib/greetd:/run/current-system/sw/bin/nologin",
            "svc-nologin:x:1005:1005:Service:/var/lib/svc:/usr/sbin/nologin",
            "svc-false:x:1006:1006:Service False:/var/lib/svc:/bin/false",
            "svc-null:x:1007:1007:Service Null:/var/lib/svc:/dev/null",
            "svc-empty:x:1008:1008:Empty Shell:/var/lib/svc:",
            "nobody:x:65534:65534:Unprivileged:/var/empty:/run/current-system/sw/bin/bash",
            "bob:x:1002:100:Bob Builder,Room 2:/home/bob:/run/current-system/sw/bin/zsh",
            "alice:x:1000:100:Alice Example:/home/alice:/run/current-system/sw/bin/bash",
            "alice:x:1000:100:Duplicate Alice:/home/alice:/bin/sh",
            "malformed-line",
            "baduid:x:abc:100:Bad UID:/home/bad:/bin/bash"
        ].join("\n");

        const users = UserDiscovery.parsePasswd(passwd);
        compare(users.length, 2);
        compare(users[0].name, "alice");
        compare(users[0].uid, 1000);
        compare(users[0].displayName, "Alice Example");
        compare(users[1].name, "bob");
        compare(users[1].uid, 1002);
        compare(users[1].displayName, "Bob Builder");
    }

    function test_select_default_user_priority_and_empty_fallback() {
        const users = [
            { name: "alice", uid: 1000 },
            { name: "bob", uid: 1001 }
        ];

        // lastUser wins over defaultUser and discovered list
        compare(UserDiscovery.selectDefaultUser(users, "charlie", "bob"), "charlie");
        // defaultUser wins over discovered list when lastUser is empty
        compare(UserDiscovery.selectDefaultUser(users, "", "bob"), "bob");
        // first discovered human user wins when both lastUser and defaultUser are empty
        compare(UserDiscovery.selectDefaultUser(users, "", ""), "alice");
        compare(UserDiscovery.selectDefaultUser(users, null, null), "alice");
        // empty fallback when no users discovered
        compare(UserDiscovery.selectDefaultUser([], "", ""), "");
        compare(UserDiscovery.selectDefaultUser(null, "  ", ""), "");
    }

    function test_is_login_shell_valid() {
        verify(UserDiscovery.isLoginShellValid("/bin/bash"));
        verify(UserDiscovery.isLoginShellValid("/nix/store/abc-fish/bin/fish"));
        verify(!UserDiscovery.isLoginShellValid("/run/current-system/sw/bin/nologin"));
        verify(!UserDiscovery.isLoginShellValid("/bin/false"));
        verify(!UserDiscovery.isLoginShellValid("/dev/null"));
        verify(!UserDiscovery.isLoginShellValid(""));
    }
}
