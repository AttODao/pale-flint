pragma ComponentBehavior: Bound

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
    readonly property int padH: 12
    readonly property int padV: 12
    readonly property int maxBoardWidth: 760
    readonly property real contentWidth: Math.max(200, width - padH * 2)
    readonly property real unitKeyWidth: (contentWidth - 9 * keyGap) / 10.0

    signal keyPressed(string ch)
    signal backspacePressed()
    signal submitPressed()

    implicitWidth: maxBoardWidth
    implicitHeight: padV * 2 + keyHeight * 4 + rowGap * 3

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
        anchors.fill: parent
        radius: Theme.radiusLg
        elevation: "panel"

        Column {
            anchors.fill: parent
            anchors.leftMargin: root.padH
            anchors.rightMargin: root.padH
            anchors.topMargin: root.padV
            anchors.bottomMargin: root.padV
            spacing: root.rowGap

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
                    readonly property real availableWidth: Math.max(0, root.contentWidth - Math.max(0, keys.length - 1) * root.keyGap)

                    width: root.contentWidth
                    height: root.keyHeight

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: root.keyGap
                        height: root.keyHeight

                        Repeater {
                            model: rowWrap.keys

                            delegate: Rectangle {
                                id: keyCap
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
                                    ? Math.floor(root.unitKeyWidth * keyWeight)
                                    : (rowWrap.availableWidth * (keyWeight / rowWrap.weightSum))
                                height: root.keyHeight
                                radius: Theme.radiusSm
                                color: {
                                    if (isSubmit) return keyTap.pressed ? Theme.accentHover : Theme.accent;
                                    if (isShiftActive) return keyTap.pressed ? Theme.accentHover : Theme.accent;
                                    if (keyTap.pressed) return Theme.surfacePress;
                                    if (!Profile.isTablet && keyHover.hovered) return isSpecial ? Theme.surfaceHigh : Theme.surfacePress;
                                    return isSpecial ? Theme.surfaceTonal : Theme.surfaceHigh;
                                }
                                border.width: 1
                                border.color: (isSubmit || isShiftActive) ? "transparent" : Theme.hairline
                                opacity: root.busy ? 0.55 : 1.0
                                scale: keyTap.pressed ? 0.96 : 1.0

                                Behavior on color {
                                    ColorAnimation { duration: Theme.motionFast }
                                }

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: String((keyCap.keySpec && keyCap.keySpec.label !== undefined) ? keyCap.keySpec.label : "")
                                    color: {
                                        if (keyCap.isSubmit || keyCap.isShiftActive) return Theme.accentFg;
                                        if (keyCap.isSpace) return Theme.inkMuted;
                                        if (keyCap.isSpecial) return Theme.ink;
                                        return Theme.inkHi;
                                    }
                                    font.family: Theme.fontSans
                                    font.pixelSize: {
                                        if (keyCap.kind === "symbols" || keyCap.kind === "alpha" || keyCap.kind === "symPage" || keyCap.isSpace) return 13;
                                        if (keyCap.kind === "shift" || keyCap.kind === "backspace" || keyCap.isSubmit) return 18;
                                        return 17;
                                    }
                                    font.weight: (keyCap.isSubmit || keyCap.isShiftActive || keyCap.isSpecial)
                                        ? Font.Medium
                                        : Font.Normal
                                }

                                HoverHandler {
                                    id: keyHover
                                    enabled: !Profile.isTablet
                                }

                                TapHandler {
                                    id: keyTap
                                    enabled: !root.busy
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: root.pressKey(keyCap.keySpec)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
