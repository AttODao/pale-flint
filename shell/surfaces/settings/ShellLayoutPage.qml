pragma ComponentBehavior: Bound

import QtQuick

// Category 5 stub: Shell, Bar, Dock & Quick Settings tile editor (populated in Wave S4).
Column {
    id: root

    property var ctx: ({})

    spacing: 16

    SettingSection {
        width: parent.width
        title: "SHELL // BAR // DOCK"
        badgeText: "WAVE S4"

        SettingRow {
            label: "ステータスバー・ドック・クイック設定"
            description: "バー配置・時計形式・ドック設定・並び替え可能なタイルエディタは Wave S4 で追加されます。"
            nixReadOnly: false
        }
    }
}
