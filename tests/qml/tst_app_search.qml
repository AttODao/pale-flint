import QtQuick
import QtTest
import "../../shell/core/AppSearch.js" as AppSearch

TestCase {
    name: "AppSearchTests"

    function test_parseQuery_prefixes() {
        const pApps = AppSearch.parseQuery("zed", "apps");
        compare(pApps.mode, "apps");
        compare(pApps.term, "zed");

        const pEmo = AppSearch.parseQuery("/emo rocket", "apps");
        compare(pEmo.mode, "emoji");
        compare(pEmo.term, "rocket");

        const pSvc = AppSearch.parseQuery("/svc pipewire", "apps");
        compare(pSvc.mode, "svc");
        compare(pSvc.term, "pipewire");

        const pCalc = AppSearch.parseQuery("= (2 + 3) * 4", "apps");
        compare(pCalc.mode, "calc");
        compare(pCalc.term, "(2 + 3) * 4");
    }

    function test_fuzzyScore_and_rankApps() {
        const apps = [
            { id: "dev.zed.Zed", name: "Zed", genericName: "Code Editor", comment: "Fast editor", pinned: true },
            { id: "floorp", name: "Floorp", genericName: "Web Browser", comment: "Firefox fork" },
            { id: "hidden.app", name: "Hidden", noDisplay: true },
            { id: "footclient", name: "Foot", genericName: "Terminal", comment: "Wayland terminal" }
        ];

        const ranked = AppSearch.rankApps(apps, "zed", {});
        compare(ranked.length, 1);
        compare(ranked[0].id, "dev.zed.Zed");

        const subseq = AppSearch.rankApps(apps, "flp", {});
        compare(subseq.length, 1);
        compare(subseq[0].id, "floorp");

        const usageBoosted = AppSearch.rankApps(apps, "", { "footclient": 10 });
        compare(usageBoosted.length, 3);
        compare(usageBoosted[0].id, "footclient");
    }

    function test_searchEmojis_and_units() {
        const emojis = [
            { char: "🚀", name: "rocket", keywords: ["launch", "deploy"], category: "objects" },
            { char: "❄️", name: "snowflake", keywords: ["nix"], category: "nature" }
        ];
        const eRes = AppSearch.searchEmojis(emojis, "nix", 10);
        compare(eRes.length, 1);
        compare(eRes[0].char, "❄️");

        const units = [
            { name: "pipewire.service", description: "PipeWire Multimedia Service", scope: "user", activeState: "active" },
            { name: "tailscaled.service", description: "Tailscale node agent", scope: "system", activeState: "active" }
        ];
        const uRes = AppSearch.searchUnits(units, "tail", 10);
        compare(uRes.length, 1);
        compare(uRes[0].name, "tailscaled.service");
    }

    function test_evaluateCalc_arithmetic() {
        const r1 = AppSearch.evaluateCalc("2 + 3 * 4");
        verify(r1.ok);
        compare(r1.value, 14);
        compare(r1.formatted, "14");

        const r2 = AppSearch.evaluateCalc("(2 + 3) * 4 - 6 / 2");
        verify(r2.ok);
        compare(r2.value, 17);

        const r3 = AppSearch.evaluateCalc("2 ^ 3 ^ 2");
        verify(r3.ok);
        compare(r3.value, 512);

        const r4 = AppSearch.evaluateCalc("0.1 + 0.2");
        verify(r4.ok);
        compare(r4.formatted, "0.3");

        const r5 = AppSearch.evaluateCalc("sqrt(81) + max(2, 5)");
        verify(r5.ok);
        compare(r5.value, 14);

        const r6 = AppSearch.evaluateCalc("-5 + +2");
        verify(r6.ok);
        compare(r6.value, -3);
    }

    function test_evaluateCalc_rejects_injection_and_errors() {
        const badInputs = [
            "Qt.quit()",
            "process.exit(1)",
            "this.constructor.constructor('return 1')()",
            "1; 2",
            "alert(1)",
            "1 / 0",
            "(2 + 3",
            "2 + * 3",
            "\"hello\""
        ];
        for (let i = 0; i < badInputs.length; i++) {
            const res = AppSearch.evaluateCalc(badInputs[i]);
            verify(!res.ok, "Expected rejection for: " + badInputs[i]);
        }
    }

    function test_looksLikeImplicitMath_positives_and_negatives() {
        const positives = [
            "2 + 3",
            "10 * 4 - 2",
            "(2 + 3) * 4",
            "2^10",
            "100 / 4",
            "17 % 5",
            "sqrt(81)",
            "pi * 2",
            "floor(3.9) + ceil(1.1)"
        ];
        for (let i = 0; i < positives.length; i++) {
            verify(AppSearch.looksLikeImplicitMath(positives[i]), "Expected implicit math for: " + positives[i]);
        }

        const negatives = [
            "",
            "firefox",
            "foot-client",
            "1password",
            "42",
            "-5",
            "/usr/bin",
            "/emo",
            "= 2 + 2",
            "e-mail",
            "pi",
            "foo(1)",
            "()"
        ];
        for (let j = 0; j < negatives.length; j++) {
            verify(!AppSearch.looksLikeImplicitMath(negatives[j]), "Expected NOT implicit math for: " + negatives[j]);
        }
    }
}
