import QtQuick
import QtTest
import "../../shell/core/LauncherCustomModel.js" as LauncherCustom

TestCase {
    name: "LauncherCustomModel"

    function test_parse_custom_prefix_matches_and_extracts_arg() {
        const cmds = {
            web: { label: "Web Search", icon: "󰖟", mode: "url", urlTemplate: "https://example.com/?q={query}" },
            ssh: { label: "SSH Host", icon: "󰣀", mode: "exec", command: "footclient ssh {query}" },
            sshtunnel: { label: "SSH Tunnel", icon: "󰣀", mode: "exec", command: "ssh -N {query}" }
        };

        const m1 = LauncherCustom.parseCustomPrefix("/web nixos flakes", cmds);
        verify(m1.matched);
        compare(m1.prefix, "web");
        compare(m1.arg, "nixos flakes");
        compare(m1.commandDef.mode, "url");

        const m2 = LauncherCustom.parseCustomPrefix("  /sshtunnel attofort", cmds);
        verify(m2.matched);
        compare(m2.prefix, "sshtunnel");
        compare(m2.arg, "attofort");

        const m3 = LauncherCustom.parseCustomPrefix("/unknown foo", cmds);
        verify(!m3.matched);
        compare(m3.prefix, "");
    }

    function test_build_custom_exec_url_copy_safety() {
        const execOut = LauncherCustom.buildCustomExec(
            { mode: "exec", command: "footclient ssh {query}" },
            "user@host; rm -rf /"
        );
        compare(execOut.kind, "exec");
        compare(execOut.payload, "footclient ssh 'user@host; rm -rf /'");

        const quoteOut = LauncherCustom.buildCustomExec(
            { mode: "exec", command: "echo {query}" },
            "it's safe"
        );
        compare(quoteOut.payload, "echo 'it'\\''s safe'");

        const urlOut = LauncherCustom.buildCustomExec(
            { mode: "url", urlTemplate: "https://search.nixos.org/packages?query={query}" },
            "pale flint & friends"
        );
        compare(urlOut.kind, "url");
        compare(urlOut.payload, "https://search.nixos.org/packages?query=pale%20flint%20%26%20friends");

        const copyOut = LauncherCustom.buildCustomExec(
            { mode: "copy", command: "mailto:{query}" },
            "erumaru@attodao.cc"
        );
        compare(copyOut.kind, "copy");
        compare(copyOut.payload, "mailto:erumaru@attodao.cc");
    }

    function test_search_snippets_fuzzy_ranking() {
        const snippets = [
            { name: "Work Email", text: "erumaru@attodao.cc", tags: ["mail", "contact"] },
            { name: "Shrug", text: "¯\\_(ツ)_/¯", tags: ["kaomoji", "fun"] },
            { name: "Nix Flake Check", text: "nix flake check --no-build", tags: ["nix", "dev"] }
        ];

        const all = LauncherCustom.searchSnippets(snippets, "", 10);
        compare(all.length, 3);
        verify(all[0]._isSnippet);

        const byTag = LauncherCustom.searchSnippets(snippets, "kaomoji", 10);
        compare(byTag.length, 1);
        compare(byTag[0].name, "Shrug");
        compare(byTag[0].text, "¯\\_(ツ)_/¯");

        const byName = LauncherCustom.searchSnippets(snippets, "email", 10);
        compare(byName.length, 1);
        compare(byName[0].name, "Work Email");
    }

    function test_list_slash_commands_filtering_and_opts() {
        const cmds = {
            web: { label: "Web Search", icon: "󰖟", mode: "url", urlTemplate: "https://example.com/?q={query}" },
            ssh: { label: "SSH Host", icon: "󰣀", mode: "exec", command: "footclient ssh {query}" }
        };

        // Non-slash or already-spaced queries return empty
        compare(LauncherCustom.listSlashCommands("firefox", cmds, {}).length, 0);
        compare(LauncherCustom.listSlashCommands("/web nixos", cmds, {}).length, 0);

        // Bare "/" lists built-ins + custom commands
        const all = LauncherCustom.listSlashCommands("/", cmds, { systemdUnitsEnabled: true, hasSnippets: true });
        compare(all.length, 5);
        verify(all[0]._isSlashHint);
        compare(all[0].prefix, "emo");
        compare(all[1].prefix, "svc");
        compare(all[2].prefix, "snip");
        compare(all[3].prefix, "web");
        compare(all[4].prefix, "ssh");

        // Respects disabled systemdUnits and missing snippets
        const minimal = LauncherCustom.listSlashCommands("/", cmds, { systemdUnitsEnabled: false, hasSnippets: false });
        compare(minimal.length, 3);
        compare(minimal[0].prefix, "emo");
        compare(minimal[1].prefix, "web");
        compare(minimal[2].prefix, "ssh");

        // Partial prefix filtering
        const sFiltered = LauncherCustom.listSlashCommands("/s", cmds, { systemdUnitsEnabled: true, hasSnippets: true });
        verify(sFiltered.length >= 3);
        const prefixes = sFiltered.map(function(x) { return x.prefix; });
        verify(prefixes.indexOf("svc") >= 0);
        verify(prefixes.indexOf("snip") >= 0);
        verify(prefixes.indexOf("ssh") >= 0);

        const eFiltered = LauncherCustom.listSlashCommands("/e", cmds, { systemdUnitsEnabled: true, hasSnippets: false });
        compare(eFiltered.length, 1);
        compare(eFiltered[0].prefix, "emo");
    }
}
