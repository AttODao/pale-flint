pragma ComponentBehavior: Bound

import QtQuick

// Category 6 stub: Tablet & Windowing settings (populated in Wave S4).
Column {
    id: root

    property var ctx: ({})

    spacing: 16

    SettingSection {
        width: parent.width
        title: "TABLET // WINDOWING"
        badgeText: "WAVE S4"

        SettingRow {
            label: "タブレット表示モード・OSK・Slide Over"
            description: "ウィンドウモード・ジェスチャー・OSK 自動表示・非表示アプリ消音は Wave S4 で追加されます。"
            nixReadOnly: false
        }
    }
}
