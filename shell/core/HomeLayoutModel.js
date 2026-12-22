.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later

// Pure layout & paging/folder model for Tablet HomeScreen.
// Matches specs/pale-flint/mock/pale-flint-v2.html proportions and guarantees
// zero overlap with the 52px 3-button navigation bar or Dock.

var DEFAULT_WIDGETS = ["clock", "calendar", "mpris"];
var SPOTLIGHT_PULL_MIN_DY = 48;
var SPOTLIGHT_PULL_RATIO = 1.25;

// Return true when a downward pull on the Home Screen should open Spotlight.
function shouldTriggerSpotlightPull(dx, dy) {
    var adx = Math.abs(Number(dx) || 0);
    var ndy = Number(dy) || 0;
    return ndy >= SPOTLIGHT_PULL_MIN_DY && ndy > adx * SPOTLIGHT_PULL_RATIO;
}

function _toList(val) {
    if (!val || typeof val === "string" || typeof val.length !== "number") return [];
    var out = [];
    for (var i = 0; i < val.length; i++) {
        out.push(val[i]);
    }
    return out;
}

function layoutMetrics(viewportWidth, viewportHeight, isPortrait, navBarHeight, gridOptions) {
    var w = Math.max(320, Number(viewportWidth) || (isPortrait ? 1068 : 1600));
    var h = Math.max(320, Number(viewportHeight) || (isPortrait ? 1600 : 1068));
    var portrait = !!isPortrait;
    var navH = Math.max(0, Number(navBarHeight) || 0);
    var grid = (gridOptions && typeof gridOptions === "object") ? gridOptions : {};
    var colsLand = (typeof grid.columnsLandscape === "number" && grid.columnsLandscape >= 2)
        ? Math.min(12, Math.round(grid.columnsLandscape))
        : 6;
    var colsPort = (typeof grid.columnsPortrait === "number" && grid.columnsPortrait >= 2)
        ? Math.min(10, Math.round(grid.columnsPortrait))
        : 4;
    var appCols = portrait ? colsPort : colsLand;

    var topMargin = 56;
    var bottomMargin = (portrait ? 114 : 108) + navH;
    var sideMargin = portrait ? 28 : 44;
    var sectionGap = portrait ? 22 : 26;

    var contentWidth = Math.max(0, w - (sideMargin * 2));
    var contentHeight = Math.max(0, h - topMargin - bottomMargin);

    return {
        isPortrait: portrait,
        viewportWidth: w,
        viewportHeight: h,
        navBarHeight: navH,
        topMargin: topMargin,
        bottomMargin: bottomMargin,
        sideMargin: sideMargin,
        sectionGap: sectionGap,
        contentWidth: contentWidth,
        contentHeight: contentHeight,
        widgetColumns: portrait ? 2 : 3,
        widgetGap: 18,
        appColumns: appCols,
        appRowHeight: portrait ? 118 : 112,
        appColGap: 20,
        appRowGap: 14,
        appsPerPage: appCols * (portrait ? 4 : 3)
    };
}

// Compute explicit widget card rectangles for landscape (3-col: 1.15fr 1fr 1fr)
// vs portrait (2-col top row + full-width compact 3rd card spanning 2 columns).
function widgetLayout(widgets, contentWidth, isPortrait, fontScale) {
    var rawWidgets = _toList(widgets);
    var list = rawWidgets.length > 0 ? rawWidgets : DEFAULT_WIDGETS;
    var w = Math.max(240, Number(contentWidth) || 960);
    var fs = Math.max(1.0, Number(fontScale) || 1.0);
    var gap = 18;
    var items = [];

    if (!isPortrait) {
        // Landscape: 3-column grid (1.15fr, 1fr, 1fr when 3+ widgets)
        var cols = Math.min(3, Math.max(1, list.length));
        var totalGap = gap * (cols - 1);
        var avail = Math.max(0, w - totalGap);
        var weights = [];
        var weightSum = 0;
        for (var c = 0; c < cols; c++) {
            var wt = (cols === 3 && c === 0) ? 1.15 : 1.0;
            weights.push(wt);
            weightSum += wt;
        }
        var rowHeight = Math.round(160 * fs);
        for (var i = 0; i < list.length; i++) {
            var col = i % cols;
            var row = Math.floor(i / cols);
            var x = 0;
            for (var k = 0; k < col; k++) {
                x += Math.round((avail * weights[k]) / weightSum) + gap;
            }
            var cardW = Math.round((avail * weights[col]) / weightSum);
            items.push({
                id: String(list[i]),
                x: x,
                y: row * (rowHeight + gap),
                width: cardW,
                height: rowHeight,
                columnSpan: 1,
                compactHorizontal: false
            });
        }
        var rows = Math.ceil(list.length / cols);
        return {
            items: items,
            totalHeight: rows > 0 ? (rows * rowHeight + (rows - 1) * gap) : 0
        };
    }

    // Portrait: 2-column top row (cards 0, 1) + full-width compact horizontal card (card 2, columnSpan: 2),
    // any additional cards (e.g. attos-jobs) also span full width below.
    var halfW = Math.floor((w - gap) / 2);
    var topHeight = Math.round(160 * fs);
    var compactHeight = Math.round(96 * fs);
    var cursorY = 0;

    for (var j = 0; j < list.length; j++) {
        var wid = String(list[j]);
        if (j === 0) {
            items.push({
                id: wid,
                x: 0,
                y: 0,
                width: halfW,
                height: topHeight,
                columnSpan: 1,
                compactHorizontal: false
            });
            cursorY = topHeight;
        } else if (j === 1) {
            items.push({
                id: wid,
                x: halfW + gap,
                y: 0,
                width: w - (halfW + gap),
                height: topHeight,
                columnSpan: 1,
                compactHorizontal: false
            });
            cursorY = topHeight;
        } else {
            var yPos = cursorY + gap;
            items.push({
                id: wid,
                x: 0,
                y: yPos,
                width: w,
                height: compactHeight,
                columnSpan: 2,
                compactHorizontal: true
            });
            cursorY = yPos + compactHeight;
        }
    }

    return {
        items: items,
        totalHeight: cursorY
    };
}

// Build unified HomeScreen entries combining standalone apps and folder tiles.
// folders: [{ id, name, appIds: [...] }]
function buildHomeEntries(apps, folders) {
    var appList = _toList(apps);
    var folderList = _toList(folders);
    var byId = {};
    for (var i = 0; i < appList.length; i++) {
        var a = appList[i];
        if (a && a.id) {
            byId[String(a.id)] = a;
        }
    }

    var inFolder = {};
    var folderEntries = [];
    for (var f = 0; f < folderList.length; f++) {
        var fld = folderList[f];
        if (!fld || !fld.id) continue;
        var members = [];
        var rawIds = _toList(fld.appIds);
        for (var m = 0; m < rawIds.length; m++) {
            var aid = String(rawIds[m]);
            if (byId[aid]) {
                members.push(byId[aid]);
                inFolder[aid] = true;
            }
        }
        if (members.length > 0 || rawIds.length > 0) {
            folderEntries.push({
                isFolder: true,
                id: String(fld.id),
                name: String(fld.name || "Folder"),
                appIds: rawIds.slice(),
                apps: members
            });
        }
    }

    var entries = [];
    for (var j = 0; j < appList.length; j++) {
        var app = appList[j];
        if (!app || !app.id) continue;
        if (inFolder[String(app.id)]) continue;
        entries.push({
            isFolder: false,
            id: String(app.id),
            name: String(app.name || app.id),
            icon: String(app.icon || ""),
            iconSource: String(app.iconSource || ""),
            isAndroid: !!app.isAndroid,
            app: app
        });
    }

    for (var k = 0; k < folderEntries.length; k++) {
        entries.push(folderEntries[k]);
    }
    return entries;
}

function paginateEntries(entries, perPage) {
    var list = _toList(entries);
    var size = Math.max(1, Number(perPage) || 18);
    if (list.length === 0) return [[]];
    var pages = [];
    for (var i = 0; i < list.length; i += size) {
        pages.push(list.slice(i, i + size));
    }
    return pages;
}

function expandFolder(folderEntry) {
    if (!folderEntry || !folderEntry.isFolder) {
        return { id: "", name: "", apps: [], columns: 3 };
    }
    var apps = _toList(folderEntry.apps);
    var cols = apps.length <= 4 ? 2 : 3;
    return {
        id: String(folderEntry.id || ""),
        name: String(folderEntry.name || "Folder"),
        apps: apps,
        columns: cols
    };
}
