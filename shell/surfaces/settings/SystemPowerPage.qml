pragma ComponentBehavior: Bound

import QtQuick

// Category 7 stub: System, Power, Idle & Nix Override Inspector (populated in Wave S4).
Column {
    id: root

    property var ctx: ({})

    spacing: 16

    SettingSection {
        width: parent.width
        title: "SYSTEM // POWER // NIX"
        badgeText: "WAVE S4"

        SettingRow {
            label: "電源・アイドル・Nix オーバーライド一覧"
            description: "電源プロファイル・アイドル時間・充電上限・state.json オーバーライド検査は Wave S4 で追加されます。"
            nixReadOnly: false
        }
    }
}
