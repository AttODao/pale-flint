import QtQuick
import QtTest
import "../../shell/core/NotificationGroupModel.js" as NotificationGroupModel

TestCase {
    name: "NotificationGroupModelTests"

    function test_formatRelativeTime_thresholds() {
        const now = 1000000000;
        compare(NotificationGroupModel.formatRelativeTime(now, now), "たった今");
        compare(NotificationGroupModel.formatRelativeTime(now - 59 * 1000, now), "たった今");
        compare(NotificationGroupModel.formatRelativeTime(now - 60 * 1000, now), "1分前");
        compare(NotificationGroupModel.formatRelativeTime(now - 59 * 60 * 1000, now), "59分前");
        compare(NotificationGroupModel.formatRelativeTime(now - 3600 * 1000, now), "1時間前");
        compare(NotificationGroupModel.formatRelativeTime(now - 23 * 3600 * 1000, now), "23時間前");
        compare(NotificationGroupModel.formatRelativeTime(now - 86400 * 1000, now), "1日前");
        compare(NotificationGroupModel.formatRelativeTime(now - 3 * 86400 * 1000, now), "3日前");
        // Future timestamp clamps safely to "たった今"
        compare(NotificationGroupModel.formatRelativeTime(now + 10000, now), "たった今");
    }

    function test_groupNotifications_singleAndMultiApp() {
        const history = [
            { id: 4, appName: "Slack", desktopEntry: "slack", summary: "New DM", timestampMs: 4000 },
            { id: 3, appName: "Thunderbird", desktopEntry: "thunderbird", summary: "Invoice", timestampMs: 3000 },
            { id: 2, appName: "Slack", desktopEntry: "Slack", summary: "Mention", timestampMs: 2000 },
            { id: 1, appName: "Slack", desktopEntry: "slack", summary: "Thread", timestampMs: 1000 }
        ];

        // Collapsed by default
        const collapsed = NotificationGroupModel.groupNotifications(history, {});
        compare(collapsed.length, 2);

        compare(collapsed[0].grouped, true);
        compare(collapsed[0].appKey, "slack");
        compare(collapsed[0].appName, "Slack");
        compare(collapsed[0].count, 3);
        compare(collapsed[0].expanded, false);
        compare(collapsed[0].latest.id, 4);
        compare(collapsed[0].items.length, 3);

        compare(collapsed[1].grouped, false);
        compare(collapsed[1].appKey, "thunderbird");
        compare(collapsed[1].count, 1);
        compare(collapsed[1].expanded, true);
        compare(collapsed[1].latest.id, 3);
        compare(collapsed[1].items.length, 1);

        // Expanded when appKey is marked true in expandedAppsMap
        const expanded = NotificationGroupModel.groupNotifications(history, { slack: true });
        compare(expanded[0].grouped, true);
        compare(expanded[0].expanded, true);
        compare(expanded[0].items[0].id, 4);
        compare(expanded[0].items[1].id, 2);
        compare(expanded[0].items[2].id, 1);
    }

    function test_groupNotifications_emptyInput() {
        compare(NotificationGroupModel.groupNotifications([], {}).length, 0);
        compare(NotificationGroupModel.groupNotifications(null, null).length, 0);
    }
}
