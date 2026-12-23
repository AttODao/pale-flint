// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

var MAX_DEPTH = 32;
var MAX_ITEMS = 4000;
var TEXT_PREVIEW_LIMIT = 40;

function round1(val) {
    var n = Number(val);
    if (!isFinite(n)) return 0;
    return Math.round(n * 10) / 10;
}

function shortTypeName(obj) {
    if (!obj) return "";
    var raw = "";
    try {
        raw = String(obj);
    } catch (e) {
        return "";
    }
    var paren = raw.indexOf("(");
    if (paren > 0) raw = raw.slice(0, paren);
    var qmlIdx = raw.indexOf("_QMLTYPE_");
    if (qmlIdx > 0) raw = raw.slice(0, qmlIdx);
    var qmlBaseIdx = raw.indexOf("_QML_");
    if (qmlBaseIdx > 0) raw = raw.slice(0, qmlBaseIdx);
    if (raw.indexOf("QQuick") === 0 && raw.length > 6) {
        raw = raw.slice(6);
    }
    return raw.trim();
}

function truncatePreview(str) {
    if (str === undefined || str === null) return "";
    var s = String(str).replace(/[\r\n\t]+/g, " ").trim();
    if (s.length <= TEXT_PREVIEW_LIMIT) return s;
    return s.slice(0, TEXT_PREVIEW_LIMIT);
}

function isInteractiveType(typeName) {
    return typeName === "MouseArea"
        || typeName === "TapHandler"
        || typeName === "Button"
        || typeName === "AbstractButton"
        || typeName === "ToolButton"
        || typeName === "CheckBox"
        || typeName === "Switch"
        || typeName === "RadioButton"
        || typeName === "Slider"
        || typeName === "TextField"
        || typeName === "TextInput"
        || typeName === "TextEdit"
        || typeName === "TextArea"
        || typeName === "ComboBox"
        || typeName === "SpinBox"
        || typeName === "Dial";
}

function isTextType(typeName, item) {
    if (typeName === "Text" || typeName === "Label" || typeName === "TextInput" || typeName === "TextEdit" || typeName === "TextField" || typeName === "TextArea") {
        return true;
    }
    try {
        if (item && typeof item.text === "string" && item.font !== undefined) {
            return true;
        }
    } catch (e) {
        return false;
    }
    return false;
}

function pointerHandlerKinds(item) {
    var res = { hasTap: false, hasDrag: false, hasPoint: false };
    if (!item) return res;
    var data = null;
    try {
        data = item.data;
    } catch (e) {
        return res;
    }
    if (!data || typeof data.length !== "number") return res;
    for (var i = 0; i < data.length; i++) {
        var d = data[i];
        if (!d) continue;
        var t = shortTypeName(d);
        if (t !== "TapHandler" && t !== "DragHandler" && t !== "PointHandler") continue;
        var enabled = true;
        try {
            if (d.enabled === false) enabled = false;
        } catch (e2) {
            enabled = true;
        }
        if (!enabled) continue;
        if (t === "TapHandler") res.hasTap = true;
        else if (t === "DragHandler") res.hasDrag = true;
        else if (t === "PointHandler") res.hasPoint = true;
    }
    return res;
}

function hasPointerHandler(item) {
    var kinds = pointerHandlerKinds(item);
    return kinds.hasTap || kinds.hasDrag || kinds.hasPoint;
}

function isDragOnlyContainer(typeName, item) {
    if (isInteractiveType(typeName)) return false;
    var kinds = pointerHandlerKinds(item);
    return kinds.hasDrag && !kinds.hasTap && !kinds.hasPoint;
}

function isVisualItem(obj) {
    if (!obj) return false;
    try {
        return typeof obj.width === "number"
            && typeof obj.height === "number"
            && typeof obj.visible === "boolean"
            && typeof obj.opacity === "number";
    } catch (e) {
        return false;
    }
}

function mapPosition(item, rootItem) {
    var x = 0;
    var y = 0;
    try {
        if (rootItem && typeof item.mapToItem === "function") {
            var pt = item.mapToItem(rootItem, 0, 0);
            if (pt && isFinite(pt.x) && isFinite(pt.y)) {
                return { x: pt.x, y: pt.y };
            }
        }
    } catch (e) {
        // Fallback below
    }
    try {
        x = Number(item.x || 0);
        y = Number(item.y || 0);
    } catch (e2) {
        x = 0;
        y = 0;
    }
    return { x: x, y: y };
}

function walkItem(surfaceName, rootItem, item, depth, parentId, clippedAncestor, parentOpacity, state) {
    if (!item || depth > MAX_DEPTH || state.items.length >= MAX_ITEMS) return;
    if (!isVisualItem(item)) return;

    var vis = false;
    var op = 1.0;
    var clipVal = false;
    try {
        vis = !!item.visible;
        op = Number(item.opacity);
        if (!isFinite(op)) op = 1.0;
        clipVal = !!item.clip;
    } catch (e) {
        return;
    }
    var effOp = parentOpacity * op;
    if (!vis || effOp <= 0.01) return;

    var typeName = shortTypeName(item);
    var objName = "";
    try {
        objName = item.objectName ? String(item.objectName) : "";
    } catch (e2) {
        objName = "";
    }

    var textItem = isTextType(typeName, item);
    var handlerKinds = pointerHandlerKinds(item);
    var clickableType = isInteractiveType(typeName);
    var hasHandler = handlerKinds.hasTap || handlerKinds.hasDrag || handlerKinds.hasPoint;
    var dragOnly = !clickableType && handlerKinds.hasDrag && !handlerKinds.hasTap && !handlerKinds.hasPoint;
    var interactive = clickableType || hasHandler;
    var isImportant = textItem || interactive || objName.length > 0 || depth <= 2;

    var nextParentId = parentId;
    if (isImportant) {
        var myId = state.nextId++;
        nextParentId = myId;
        var pos = mapPosition(item, rootItem);
        var w = 0, h = 0, iw = 0, ih = 0;
        var truncVal = false;
        var fontPx = 0;
        var textPreview = "";
        try {
            w = Number(item.width || 0);
            h = Number(item.height || 0);
            iw = Number(item.implicitWidth || 0);
            ih = Number(item.implicitHeight || 0);
        } catch (e3) {}

        if (textItem) {
            try {
                if (typeof item.truncated === "boolean") truncVal = item.truncated;
            } catch (e4) {}
            try {
                if (item.font && typeof item.font.pixelSize === "number") {
                    fontPx = Math.round(item.font.pixelSize);
                }
            } catch (e5) {}
            try {
                if (typeof item.text === "string") {
                    textPreview = truncatePreview(item.text);
                }
            } catch (e6) {}
        }

        state.items.push({
            id: myId,
            parentId: parentId,
            surface: surfaceName,
            objectName: objName,
            type: typeName,
            x: round1(pos.x + state.offsetX),
            y: round1(pos.y + state.offsetY),
            width: round1(w),
            height: round1(h),
            implicitWidth: round1(iw),
            implicitHeight: round1(ih),
            visible: vis,
            opacity: round1(effOp),
            clip: clipVal,
            clipped: clippedAncestor,
            truncated: truncVal,
            fontPixelSize: fontPx,
            text: textPreview,
            interactive: interactive,
            dragOnly: dragOnly
        });
    }

    var kids = null;
    try {
        kids = item.children;
    } catch (e7) {
        return;
    }
    if (!kids || typeof kids.length !== "number") return;
    var childClipped = clippedAncestor || clipVal;
    for (var i = 0; i < kids.length; i++) {
        if (state.items.length >= MAX_ITEMS) break;
        walkItem(surfaceName, rootItem, kids[i], depth + 1, nextParentId, childClipped, effOp, state);
    }
}

function collectSurface(surfaceName, winObj, shouldBeVisible, surfacesOut, itemsOut, idCounter) {
    if (!winObj) return;
    var winVis = false;
    var winOp = 1.0;
    var winW = 0;
    var winH = 0;
    var winX = 0;
    var winY = 0;
    var screenName = "";
    var content = null;
    try {
        if (typeof winObj.visible === "boolean") winVis = winObj.visible;
        if (typeof winObj.opacity === "number") winOp = winObj.opacity;
        if (typeof winObj.width === "number") winW = winObj.width;
        if (typeof winObj.height === "number") winH = winObj.height;
        if (typeof winObj.x === "number") winX = winObj.x;
        if (typeof winObj.y === "number") winY = winObj.y;
        if (winObj.screen && winObj.screen.name) screenName = String(winObj.screen.name);
        if (winObj.contentItem) content = winObj.contentItem;
        else if (isVisualItem(winObj)) content = winObj;
    } catch (e) {
        return;
    }

    if (!winVis && !shouldBeVisible) return;

    var contentOpacity = winOp;
    if (content) {
        try {
            if (typeof content.opacity === "number") contentOpacity = content.opacity;
        } catch (e2) {}
    }

    surfacesOut.push({
        name: surfaceName,
        screen: screenName,
        visible: winVis,
        shouldBeVisible: !!shouldBeVisible,
        opacity: round1(contentOpacity),
        x: round1(winX),
        y: round1(winY),
        width: round1(winW),
        height: round1(winH)
    });

    if (!winVis || !content) return;

    var state = {
        items: itemsOut,
        nextId: idCounter.next,
        offsetX: 0,
        offsetY: 0
    };
    walkItem(surfaceName, content, content, 0, -1, false, 1.0, state);
    idCounter.next = state.nextId;
}
