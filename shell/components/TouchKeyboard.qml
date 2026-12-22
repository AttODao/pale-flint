pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../core"

// Built-in touch QWERTY keyboard for tablet password entry in GreeterView and
// LockScreen (where external OSK plugins cannot reliably overlay).
Item {
    id: root

    property string keyboardLayer: "lower" // "lower" | "upper" | "symbols"
    property int symbolPage: 0     // 0 (?123) | 1 (#+=)
    property bool busy: false

    readonly property int keyHeight: Profile.isTablet ? 48 : 42
    readonly property int keyGap: 6
    readonly property int rowGap: 8
    readonly property int padH: 9
    readonly property int padV: 8
    readonly property int rowCellHeight: keyHeight + rowGap
    readonly property int maxBoardWidth: 760
    readonly property real contentWidth: Math.max(200, width - padH * 2)
    readonly property real unitCellWidth: contentWidth / 10.0
    readonly property real unitKeyWidth: Math.max(1, unitCellWidth - keyGap)

    signal keyPressed(string ch)
    signal backspacePressed()
    signal submitPressed()

    implicitWidth: maxBoardWidth
    implicitHeight: padV * 2 + rowCellHeight * 4

    onVisibleChanged: {
        if (!visible) {
            resetLayer();
        }
    }

    function resetLayer() {
        keyboardLayer = "lower";
        symbolPage = 0;
    }

    function _charKey(ch, label, weight) {
        return {
            kind: "char",
            value: ch,
            label: label !== undefined ? label : ch,
            weight: weight !== undefined ? weight : 1.0
        };
    }

    function _mapChars(chars, weight) {
        const out = [];
        const w = weight !== undefined ? weight : 1.0;
        for (let i = 0; i < chars.length; i++) {
            out.push(_charKey(chars[i], chars[i], w));
        }
        return out;
    }

    function _bottomRow(modeKey) {
        return {
            centered: false,
            keys: [
                modeKey,
                _charKey(",", ",", 1.0),
                _charKey(" ", "Space", 4.8),
                _charKey(".", ".", 1.0),
                { kind: "submit", value: "", label: "✓", weight: 1.6 }
            ]
        };
    }

    function rowsFor(activeLayer, activeSymbolPage) {
        if (activeLayer === "symbols") {
            const symModeKey = { kind: "alpha", value: "", label: "ABC", weight: 1.6 };
            if (activeSymbolPage === 1) {
                return [
                    { centered: false, keys: _mapChars(["[", "]", "{", "}", "#", "%", "^", "*", "+", "="], 1.0) },
                    { centered: true, keys: _mapChars(["_", "\\", "|", "~", "<", ">", "`"], 1.0) },
                    {
                        centered: false,
                        keys: [
                            { kind: "symPage", value: "", label: "123", weight: 1.6 }
                        ].concat(_mapChars([".", ",", "?", "!", "'"], 1.36)).concat([
                            { kind: "backspace", value: "", label: "⌫", weight: 1.6 }
                        ])
                    },
                    _bottomRow(symModeKey)
                ];
            }
            return [
                { centered: false, keys: _mapChars(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], 1.0) },
                { centered: false, keys: _mapChars(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""], 1.0) },
                {
                    centered: false,
                    keys: [
                        { kind: "symPage", value: "", label: "#+=", weight: 1.6 }
                    ].concat(_mapChars([".", ",", "?", "!", "'"], 1.36)).concat([
                        { kind: "backspace", value: "", label: "⌫", weight: 1.6 }
                    ])
                },
                _bottomRow(symModeKey)
            ];
        }

        const isUpper = activeLayer === "upper";
        const r0 = isUpper
            ? ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"]
            : ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"];
        const r1 = isUpper
            ? ["A", "S", "D", "F", "G", "H", "J", "K", "L"]
            : ["a", "s", "d", "f", "g", "h", "j", "k", "l"];
        const r2 = isUpper
            ? ["Z", "X", "C", "V", "B", "N", "M"]
            : ["z", "x", "c", "v", "b", "n", "m"];

        return [
            { centered: false, keys: _mapChars(r0, 1.0) },
            { centered: true, keys: _mapChars(r1, 1.0) },
            {
                centered: false,
                keys: [
                    { kind: "shift", value: "", label: "⇧", weight: 1.5 }
                ].concat(_mapChars(r2, 1.0)).concat([
                    { kind: "backspace", value: "", label: "⌫", weight: 1.5 }
                ])
            },
            _bottomRow({ kind: "symbols", value: "", label: "?123", weight: 1.6 })
        ];
    }

    readonly property var currentRows: rowsFor(keyboardLayer, symbolPage)

    function _isLetter(ch) {
        if (!ch || ch.length !== 1) return false;
        return (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z");
    }

    function _weightSum(keys) {
        let total = 0;
        for (let i = 0; i < keys.length; i++) {
            total += Number(keys[i].weight || 1.0);
        }
        return total > 0 ? total : 1;
    }

    function pressKey(spec) {
        if (busy || !spec) return;
        const kind = String(spec.kind || "");
        if (kind === "char") {
            const ch = String(spec.value !== undefined ? spec.value : "");
            if (ch.length > 0) {
                keyPressed(ch);
                if (keyboardLayer === "upper" && _isLetter(ch)) {
                    keyboardLayer = "lower";
                }
            }
        } else if (kind === "shift") {
            keyboardLayer = (keyboardLayer === "upper") ? "lower" : "upper";
        } else if (kind === "backspace") {
            backspacePressed();
        } else if (kind === "submit") {
            submitPressed();
        } else if (kind === "symbols") {
            keyboardLayer = "symbols";
            symbolPage = 0;
        } else if (kind === "alpha") {
            keyboardLayer = "lower";
            symbolPage = 0;
        } else if (kind === "symPage") {
            symbolPage = symbolPage === 0 ? 1 : 0;
        }
    }

    Surface {
        objectName: "kbTray"
        anchors.fill: parent
        radius: Theme.chamferLg
        color: Theme.flintBase
        elevation: "panel"
        showTopHighlight: true

        Column {
            objectName: "kbColumn"
            anchors.fill: parent
            anchors.leftMargin: root.padH
            anchors.rightMargin: root.padH
            anchors.topMargin: root.padV
            anchors.bottomMargin: root.padV
            spacing: 0

            Repeater {
                model: root.currentRows

                delegate: Item {
                    id: rowWrap
                    objectName: "kbRow"
                    required property int index
                    readonly property var rowObj: (index >= 0 && index < root.currentRows.length) ? root.currentRows[index] : null
                    readonly property var keys: (rowObj && rowObj.keys && typeof rowObj.keys.length === "number") ? rowObj.keys : []
                    readonly property bool centered: !!(rowObj && rowObj.centered)
                    readonly property real weightSum: root._weightSum(keys)

                    width: root.contentWidth
                    height: root.rowCellHeight

                    Row {
                        objectName: "kbRowInner"
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 0
                        height: root.rowCellHeight

                        Repeater {
                            model: rowWrap.keys

                            delegate: Item {
                                id: keyCell
                                objectName: "kbKey"
                                required property int index
                                required property var modelData
                                readonly property var keySpec: (index >= 0 && index < rowWrap.keys.length) ? rowWrap.keys[index] : modelData
                                readonly property string kind: String((keySpec && keySpec.kind) ? keySpec.kind : "char")
                                readonly property bool isSubmit: kind === "submit"
                                readonly property bool isShiftActive: kind === "shift" && root.keyboardLayer === "upper"
                                readonly property bool isSpecial: kind !== "char"
                                readonly property bool isSpace: kind === "char" && !!(keySpec && keySpec.value === " ")
                                readonly property real keyWeight: Number((keySpec && keySpec.weight) ? keySpec.weight : 1.0)

                                width: rowWrap.centered
                                    ? Math.floor(root.unitCellWidth * keyWeight)
                                    : (root.contentWidth * (keyWeight / rowWrap.weightSum))
                                height: root.rowCellHeight
                                Accessible.role: Accessible.Button
                                Accessible.name: String((keyCell.keySpec && (keyCell.keySpec.label || keyCell.keySpec.value)) || keyCell.kind)

                                ChamferSurface {
                                    id: keyCap
                                    objectName: "kbKeyCap"
                                    readonly property bool isInverted: keyCell.isSubmit || keyCell.isShiftActive || keyCell.isSpecial || keyTap.pressed
                                    anchors.fill: parent
                                    anchors.leftMargin: Math.floor(root.keyGap / 2)
                                    anchors.rightMargin: Math.ceil(root.keyGap / 2)
                                    anchors.topMargin: Math.floor(root.rowGap / 2)
                                    anchors.bottomMargin: Math.ceil(root.rowGap / 2)
                                    chamferTL: true
                                    chamferTR: true
                                    chamferBL: true
                                    chamferBR: true
                                    chamferSize: Theme.chamferSm
                                    transform: Translate {
                                        y: keyTap.pressed ? 1 : 0
                                    }
                                    fillColor: {
                                        if (keyCell.isSubmit || keyCell.isShiftActive) {
                                            return keyTap.pressed ? Theme.chalkText : Theme.chalkSurface;
                                        }
                                        if (keyCell.isSpecial) {
                                            return keyTap.pressed ? Theme.chalkText : Theme.chalkSurface;
                                        }
                                        if (keyTap.pressed) return Theme.chalkSurface;
                                        if (!Profile.isTablet && keyHover.hovered) return Theme.surfaceHigh;
                                        return Theme.flintPlate;
                                    }
                                    borderColor: {
                                        if (keyTap.pressed) return Theme.sparkAmber;
                                        if (keyCell.isSubmit || keyCell.isShiftActive || keyCell.isSpecial) {
                                            return Theme.chalkSurface;
                                        }
                                        return Theme.hairlineOuter;
                                    }
                                    borderWidth: Theme.borderWidth
                                    cornerNotch: keyCell.isSubmit || keyCell.isShiftActive
                                    sparkColor: Theme.sparkAmber
                                    opacity: root.busy ? 0.55 : 1.0

                                    Behavior on fillColor {
                                        ColorAnimation { duration: Theme.snapFastMs }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: String((keyCell.keySpec && keyCell.keySpec.label !== undefined) ? keyCell.keySpec.label : "")
                                        color: {
                                            if (keyCap.isInverted) return Theme.inkOnChalk;
                                            if (keyCell.isSpace) return Theme.flintTextMuted;
                                            return Theme.chalkText;
                                        }
                                        font.family: Theme.fontMono
                                        font.pixelSize: {
                                            if (keyCell.kind === "symbols" || keyCell.kind === "alpha" || keyCell.kind === "symPage" || keyCell.isSpace) return 13;
                                            if (keyCell.kind === "shift" || keyCell.kind === "backspace" || keyCell.isSubmit) return 18;
                                            return 17;
                                        }
                                        font.weight: (keyCell.isSubmit || keyCell.isShiftActive || keyCell.isSpecial)
                                            ? Font.DemiBold
                                            : Font.Normal
                                    }
                                }

                                HoverHandler {
                                    id: keyHover
                                    enabled: !Profile.isTablet
                                }

                                TapHandler {
                                    id: keyTap
                                    enabled: !root.busy
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: root.pressKey(keyCell.keySpec)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
