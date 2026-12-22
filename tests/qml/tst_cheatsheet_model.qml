// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core/CheatSheetModel.js" as CheatSheetModel

TestCase {
    name: "CheatSheetModelTests"

    function test_sectionsLocalizedAndContainHelpBind() {
        const cfg = {
            tablet: {
                gestures: {
                    swipe3Up: "panel toggle recents",
                    swipe3Down: "none",
                    edgeRight: "slideover edge-swipe right",
                    edgeTop: ""
                }
            },
            bar: {
                hotCorners: {
                    topLeft: "launcher",
                    topRight: "none",
                    bottomLeft: "",
                    bottomRight: "panel toggle control-center",
                    delayMs: 220
                }
            },
            launcher: {
                snippets: [{ name: "Sig", value: "Best," }],
                customCommands: {
                    gh: { label: "Open GitHub" },
                    "notes": "Open notes"
                }
            }
        };

        const en = CheatSheetModel.buildSections(cfg, "en");
        compare(en.keybinds.title, "KEYBINDS");
        compare(en.gestures.title, "TOUCH GESTURES");
        compare(en.hotCorners.title, "HOT CORNERS");
        compare(en.launcher.title, "LAUNCHER PREFIXES");
        compare(en.hotCorners.subtitle, "Trigger delay: 220 ms");

        verify(en.keybinds.items.some(function(item) {
            return item.key === "SUPER + SLASH" && item.detail === "panel toggle help";
        }));

        // Disabled gestures omitted dynamically
        compare(en.gestures.items.length, 2);
        compare(en.gestures.items[0].key, "3-finger swipe up");
        compare(en.gestures.items[0].description, "panel toggle recents");
        compare(en.gestures.items[1].key, "Right edge swipe");
        compare(en.gestures.items[1].description, "slideover edge-swipe right");

        // Disabled hot corners omitted dynamically
        compare(en.hotCorners.items.length, 2);
        compare(en.hotCorners.items[0].key, "Top-left");
        compare(en.hotCorners.items[0].description, "launcher");
        compare(en.hotCorners.items[1].key, "Bottom-right");
        compare(en.hotCorners.items[1].description, "panel toggle control-center");

        // Launcher prefixes include /snip when snippets exist plus customCommands
        verify(en.launcher.items.some(function(item) { return item.key === "/emo"; }));
        verify(en.launcher.items.some(function(item) { return item.key === "/svc"; }));
        verify(en.launcher.items.some(function(item) { return item.key === "/snip"; }));
        verify(en.launcher.items.some(function(item) { return item.key === "=expr"; }));
        verify(en.launcher.items.some(function(item) { return item.key === "/gh" && item.description === "Open GitHub"; }));
        verify(en.launcher.items.some(function(item) { return item.key === "/notes" && item.description === "Open notes"; }));

        // Japanese localization
        const ja = CheatSheetModel.buildSections(cfg, "ja");
        compare(ja.keybinds.title, "キーバインド");
        compare(ja.gestures.title, "タッチジェスチャー");
        compare(ja.gestures.items[0].key, "3本指 上スワイプ");
        compare(ja.hotCorners.subtitle, "発動遅延: 220 ms");
    }

    function test_launcherOmitsSnipWhenEmpty() {
        const sections = CheatSheetModel.buildSections({ launcher: { snippets: [], customCommands: {} } }, "en");
        verify(!sections.launcher.items.some(function(item) { return item.key === "/snip"; }));
        compare(sections.launcher.items.length, 4);
    }
}
