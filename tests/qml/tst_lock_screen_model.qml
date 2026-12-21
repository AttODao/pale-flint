import QtQuick
import QtTest
import "../../shell/core/LockScreenModel.js" as LockScreenModel

TestCase {
    id: testCase
    name: "LockScreenModelTests"

    function test_emptyAndInvalidHistory() {
        const r1 = LockScreenModel.summarizeNotifications([], {});
        compare(r1.totalCount, 0);
        compare(r1.overflowCount, 0);
        compare(r1.items.length, 0);

        const r2 = LockScreenModel.summarizeNotifications(null, { hideContent: false });
        compare(r2.totalCount, 0);
        compare(r2.items.length, 0);
    }

    function test_privacyMaskDefaultHideContent() {
        const history = [
            {
                id: 10,
                appName: "Signal",
                summary: "Alice",
                body: "Secret OTP code 123456",
                isAndroid: true,
                timestampMs: 1700000000000
            },
            {
                id: 11,
                appName: "Thunderbird",
                summary: "Invoice #99",
                body: "Confidential billing details",
                isAndroid: false,
                timestampMs: 1700000060000
            }
        ];

        // Default hideContent is true: must never leak summary or body.
        const masked = LockScreenModel.summarizeNotifications(history);
        compare(masked.totalCount, 2);
        compare(masked.overflowCount, 0);
        compare(masked.items.length, 2);

        compare(masked.items[0].id, 10);
        compare(masked.items[0].appName, "Signal");
        compare(masked.items[0].summary, "Notification");
        compare(masked.items[0].body, "");
        compare(masked.items[0].isAndroid, true);
        verify(masked.items[0].timestampText.length === 5);

        compare(masked.items[1].appName, "Thunderbird");
        compare(masked.items[1].summary, "Notification");
        compare(masked.items[1].body, "");
        compare(masked.items[1].isAndroid, false);
    }

    function test_showContentAndSingleLineTruncation() {
        const longBody = "Line one\nLine two\twith extra   spaces " +
            "abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz";
        const history = [
            {
                id: 21,
                appName: "Matrix",
                summary: "Build\nSucceeded",
                body: longBody,
                isAndroid: false,
                timestampMs: 0
            }
        ];

        const shown = LockScreenModel.summarizeNotifications(history, { hideContent: false });
        compare(shown.totalCount, 1);
        compare(shown.items.length, 1);
        compare(shown.items[0].summary, "Build Succeeded");
        verify(shown.items[0].body.indexOf("\n") === -1);
        verify(shown.items[0].body.indexOf("\t") === -1);
        verify(shown.items[0].body.length <= 96);
        verify(shown.items[0].body.endsWith("…"));
        compare(shown.items[0].timestampText, "");
    }

    function test_maxItemsTruncationAndOverflow() {
        const history = [
            { id: 1, appName: "App1", summary: "S1", body: "B1", isAndroid: false },
            { id: 2, appName: "App2", summary: "S2", body: "B2", isAndroid: true },
            { id: 3, appName: "App3", summary: "S3", body: "B3", isAndroid: false },
            { id: 4, appName: "App4", summary: "S4", body: "B4", isAndroid: false },
            { id: 5, appName: "App5", summary: "S5", body: "B5", isAndroid: false }
        ];

        const res = LockScreenModel.summarizeNotifications(history, { maxItems: 3, hideContent: false });
        compare(res.totalCount, 5);
        compare(res.overflowCount, 2);
        compare(res.items.length, 3);
        compare(res.items[0].appName, "App1");
        compare(res.items[1].isAndroid, true);
        compare(res.items[2].appName, "App3");
    }

    function test_twoStageHelpersPreserveDefaults() {
        compare(LockScreenModel.initialStage(true, true), "cover");
        compare(LockScreenModel.initialStage(true, false), "auth");
        compare(LockScreenModel.initialStage(false, true), "auth");
        compare(LockScreenModel.nextStageOnEvent("cover", "swipe-up", true, true), "auth");
        compare(LockScreenModel.nextStageOnEvent("auth", "cancel", true, true), "cover");
    }
}
