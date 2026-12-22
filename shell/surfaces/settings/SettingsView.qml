pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/SettingsModel.js" as SettingsModel
import "../../core/Strings.js" as Strings
import "../../components"

// Decoupled, responsive Settings UI hostable inside FloatingWindow, OverlayPanelWindow,
// or standalone test harnesses without window-layer coupling.
Rectangle {
    id: root

    property var ctx: ({})
    property string activeCategory: SettingsModel.DEFAULT_CATEGORY
    property string highlightItemId: ""
    property string searchQuery: ""
    property bool onlyOverridden: false
    property bool drilldownShowingDetail: false
    property bool _confirmPageReset: false

    Timer {
        id: confirmPageResetTimer
        interval: 4000
        repeat: false
        onTriggered: root._confirmPageReset = false
    }

    onActiveCategoryOverrideCountChanged: {
        if (activeCategoryOverrideCount <= 0) {
            root._confirmPageReset = false;
            confirmPageResetTimer.stop();
        }
    }

    signal categorySelected(string categoryId)
    signal highlightCleared()
    signal closeRequested()

    color: Theme.flintBase
    focus: true

    property int _cfgRev: 0

    Connections {
        target: Config
        function onReloaded() {
            root._cfgRev++;
        }
    }

    readonly property bool isTabletContext: Profile.isTablet || Profile.isTabletDevice
    readonly property string paneMode: SettingsModel.resolvePaneMode(root.width)
    readonly property var categories: SettingsModel.visibleCategories(root.isTabletContext, Config.locale)
    readonly property var _overrideList: {
        void root._cfgRev;
        return Config.listSettingOverrides();
    }
    readonly property int totalOverrideCount: {
        void root._cfgRev;
        return Config.settingOverrideCount;
    }
    readonly property var _overrideKeySet: SettingsModel.buildOverrideKeySet(root._overrideList)
    readonly property int activeCategoryOverrideCount: SettingsModel.countCategoryOverrides(
        root._overrideList,
        root.activeCategory
    )
    readonly property var activeCategoryMeta: SettingsModel.getCategory(root.activeCategory, Config.locale)
    readonly property bool showSearchResults: root.searchQuery.trim().length > 0 || root.onlyOverridden
    readonly property var searchResults: SettingsModel.filterItems(
        root.searchQuery,
        root.onlyOverridden,
        root._overrideKeySet,
        root.isTabletContext,
        { isMineral: Theme.isMineral, locale: Config.locale }
    )
    readonly property bool _showSidebar: root.paneMode === "sidebar"
    readonly property bool _showRail: root.paneMode === "rail"
    readonly property bool _isDrilldown: root.paneMode === "drilldown"
    readonly property bool _showNavPane: root._showSidebar || root._showRail || (root._isDrilldown && !root.drilldownShowingDetail)
    readonly property bool _showDetailPane: root._showSidebar || root._showRail || (root._isDrilldown && root.drilldownShowingDetail)

    readonly property var _oskService: (root.ctx && root.ctx.oskAutoService) ? root.ctx.oskAutoService : null

    function _syncSearchOskFocus() {
        if (root._oskService) {
            const focused = !!(searchInput.activeFocus && root.visible);
            root._oskService.setShellInputFocused(focused, "settings-search", focused ? searchInput : null);
        }
    }

    function _selectCategory(catId, fromUser) {
        const normalized = SettingsModel.isValidCategory(catId) ? String(catId).trim().toLowerCase() : SettingsModel.DEFAULT_CATEGORY;
        root.activeCategory = normalized;
        root.drilldownShowingDetail = true;
        if (fromUser) {
            root.searchQuery = "";
            searchInput.text = "";
            root.onlyOverridden = false;
            root.highlightItemId = "";
            root.highlightCleared();
            root.categorySelected(normalized);
        }
        detailFlick.contentY = 0;
    }

    function _jumpToResult(item) {
        if (!item) return;
        detailFlick.contentY = 0;
        root.searchQuery = "";
        searchInput.text = "";
        root.onlyOverridden = false;
        root.activeCategory = item.categoryId;
        root.highlightItemId = item.id;
        root.drilldownShowingDetail = true;
        root.categorySelected(item.categoryId);
    }

    function _resetActiveCategory() {
        root._confirmPageReset = false;
        confirmPageResetTimer.stop();
        const overrides = Config.listSettingOverrides();
        const arr = ListUtil.isListLike(overrides) ? ListUtil.toArray(overrides) : [];
        for (let i = 0; i < arr.length; i++) {
            const entry = arr[i];
            if (!entry || !entry.key) continue;
            if (SettingsModel.keyBelongsToCategory(entry.key, root.activeCategory)) {
                Config.clearStateValue(String(entry.key));
            }
        }
    }

    function _requestPageReset() {
        if (root.activeCategoryOverrideCount <= 0) return;
        if (root._confirmPageReset) {
            root._resetActiveCategory();
        } else {
            root._confirmPageReset = true;
            confirmPageResetTimer.restart();
        }
    }

    function focusSearch() {
        if (root._isDrilldown && root.drilldownShowingDetail) {
            // Search input stays visible in top toolbar across all modes.
        }
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    onVisibleChanged: {
        if (!visible) {
            root._confirmPageReset = false;
            confirmPageResetTimer.stop();
            root._syncSearchOskFocus();
        }
    }

    onActiveCategoryChanged: {
        root._confirmPageReset = false;
        confirmPageResetTimer.stop();
        if (root._isDrilldown) {
            root.drilldownShowingDetail = true;
        }
    }

    Keys.onPressed: function(event) {
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
            root.focusSearch();
            event.accepted = true;
        } else if (event.key === Qt.Key_Slash && !searchInput.activeFocus) {
            root.focusSearch();
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            if (searchInput.text.length > 0 || root.onlyOverridden) {
                searchInput.text = "";
                root.searchQuery = "";
                root.onlyOverridden = false;
                event.accepted = true;
            } else if (root._isDrilldown && root.drilldownShowingDetail) {
                root.drilldownShowingDetail = false;
                event.accepted = true;
            } else {
                root.closeRequested();
                event.accepted = true;
            }
        }
    }

    // ==================== TOP TOOLBAR ====================
    Rectangle {
        id: topBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: toolbarCol.implicitHeight + 16
        color: Theme.flintWell
        radius: 0

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.hairlineOuter
        }

        Column {
            id: toolbarCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 8

            // Primary header + search input row
            Row {
                width: parent.width
                spacing: 8

                Item {
                    id: backBtnWrap
                    objectName: "settingsBackBtn"
                    visible: root._isDrilldown && root.drilldownShowingDetail && !root.showSearchResults
                    width: visible ? Math.max(Profile.isTablet ? 76 : 64, backLabel.implicitWidth + 20) : 0
                    height: Profile.isTablet ? 48 : 34
                    activeFocusOnTab: backBtnWrap.visible
                    Accessible.role: Accessible.Button
                    Accessible.name: Strings.t("settingsBackAria", Config.locale)

                    Keys.onReturnPressed: function(event) {
                        root.drilldownShowingDetail = false;
                        root.highlightItemId = "";
                        root.highlightCleared();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root.drilldownShowingDetail = false;
                        root.highlightItemId = "";
                        root.highlightCleared();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root.drilldownShowingDetail = false;
                        root.highlightItemId = "";
                        root.highlightCleared();
                        event.accepted = true;
                    }

                    ChamferSurface {
                        anchors.fill: parent
                        chamferTL: false
                        chamferTR: true
                        chamferBL: false
                        chamferBR: false
                        chamferSize: Theme.chamferSm
                        fillColor: backTap.pressed
                            ? Theme.surfacePress
                            : ((!Profile.isTablet && backHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                        borderColor: backBtnWrap.activeFocus ? Theme.sparkAmber : Theme.hairlineOuter
                        borderWidth: backBtnWrap.activeFocus ? 2 : Theme.borderWidth

                        Text {
                            id: backLabel
                            anchors.centerIn: parent
                            text: Strings.t("settingsBackShort", Config.locale)
                            color: Theme.chalkText
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(13)
                            font.weight: Font.DemiBold
                        }
                    }

                    HoverHandler {
                        id: backHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: backTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            root.drilldownShowingDetail = false;
                            root.highlightItemId = "";
                            root.highlightCleared();
                        }
                    }
                }

                // Search input well (Ctrl+F or / to focus)
                RecessedWell {
                    id: searchWell
                    width: Math.max(120, parent.width - (backBtnWrap.visible ? (backBtnWrap.width + 8) : 0))
                    height: Profile.isTablet ? 48 : 34
                    fillColor: Theme.flintBase
                    topBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellBorder
                    bottomBorderColor: searchInput.activeFocus ? Theme.sparkAmber : Theme.wellCatchlight

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        color: searchInput.activeFocus ? Theme.sparkAmber : Theme.flintTextMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 15
                    }

                    TextInput {
                        id: searchInput
                        objectName: "settingsSearchInput"
                        anchors.left: parent.left
                        anchors.leftMargin: 32
                        anchors.right: clearSearchBtn.visible ? clearSearchBtn.left : parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.chalkText
                        selectionColor: Theme.sparkAmber
                        selectedTextColor: Theme.inkOnChalk
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.px(13)
                        clip: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: Strings.t("settingsSearchAria", Config.locale)
                        onTextChanged: root.searchQuery = text
                        onActiveFocusChanged: root._syncSearchOskFocus()

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: root._isDrilldown ? Strings.t("settingsSearchPlaceholderShort", Config.locale) : Strings.t("settingsSearchPlaceholder", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(12)
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        id: clearSearchBtn
                        visible: searchInput.text.length > 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Profile.isTablet ? 48 : 30
                        height: parent.height
                        activeFocusOnTab: clearSearchBtn.visible
                        Accessible.role: Accessible.Button
                        Accessible.name: Strings.t("settingsClearSearchAria", Config.locale)

                        Keys.onReturnPressed: function(event) {
                            searchInput.text = "";
                            root.searchQuery = "";
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: function(event) {
                            searchInput.text = "";
                            root.searchQuery = "";
                            event.accepted = true;
                        }
                        Keys.onSpacePressed: function(event) {
                            searchInput.text = "";
                            root.searchQuery = "";
                            event.accepted = true;
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: clearSearchBtn.activeFocus
                            color: "transparent"
                            border.width: 2
                            border.color: Theme.sparkAmber
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            color: (!Profile.isTablet && clearSearchHover.hovered) ? Theme.chalkText : Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                        }

                        HoverHandler {
                            id: clearSearchHover
                            enabled: !Profile.isTablet
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                searchInput.text = "";
                                root.searchQuery = "";
                            }
                        }
                    }
                }
            }

            // Secondary filter & per-page reset toolbar
            Flow {
                width: parent.width
                spacing: 8

                Item {
                    id: overrideFilterWrap
                    objectName: "settingsOverrideFilterBtn"
                    implicitWidth: overrideFilterBadge.implicitWidth
                    implicitHeight: Math.max(Profile.isTablet ? 48 : 28, overrideFilterBadge.implicitHeight)
                    width: implicitWidth
                    height: implicitHeight
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.checkable: true
                    Accessible.checked: root.onlyOverridden
                    Accessible.name: Strings.t("settingsOverridesOnlyAria", Config.locale)

                    Keys.onReturnPressed: function(event) {
                        root.onlyOverridden = !root.onlyOverridden;
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root.onlyOverridden = !root.onlyOverridden;
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root.onlyOverridden = !root.onlyOverridden;
                        event.accepted = true;
                    }

                    InlayBadge {
                        id: overrideFilterBadge
                        anchors.centerIn: parent
                        maxWidth: Math.max(80, toolbarCol.width)
                        text: Strings.t("settingsOverridesOnlyLabel", Config.locale, { count: root.totalOverrideCount })
                        uppercase: false
                        active: root.onlyOverridden
                        showCornerNotch: root.onlyOverridden
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 10
                        verticalPadding: Profile.isTablet ? 10 : 4
                        inactiveFillColor: (!Profile.isTablet && overrideFilterHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate
                        inactiveTextColor: root.totalOverrideCount > 0 ? Theme.sparkAmber : Theme.flintTextMuted
                        activeFillColor: Theme.chalkSurface
                        activeTextColor: Theme.inkOnChalk
                        borderColor: overrideFilterWrap.activeFocus
                            ? Theme.sparkAmber
                            : (root.onlyOverridden
                                ? Theme.chalkSurface
                                : (root.totalOverrideCount > 0 ? Theme.sparkDim : Theme.hairlineOuter))
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: overrideFilterWrap.activeFocus
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.sparkAmber
                        z: 2
                    }

                    HoverHandler {
                        id: overrideFilterHover
                        enabled: !Profile.isTablet
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.onlyOverridden = !root.onlyOverridden
                    }
                }

                Item {
                    id: pageResetWrap
                    objectName: "settingsPageResetBtn"
                    visible: !root.showSearchResults && (!root._isDrilldown || root.drilldownShowingDetail)
                    implicitWidth: pageResetBadge.implicitWidth
                    implicitHeight: Math.max(Profile.isTablet ? 48 : 28, pageResetBadge.implicitHeight)
                    width: implicitWidth
                    height: implicitHeight
                    opacity: root.activeCategoryOverrideCount > 0 ? 1.0 : 0.45
                    activeFocusOnTab: pageResetWrap.visible && root.activeCategoryOverrideCount > 0
                    Accessible.role: Accessible.Button
                    Accessible.name: root._confirmPageReset ? Strings.t("settingsResetPageConfirmAria", Config.locale) : Strings.t("settingsResetPageAria", Config.locale)

                    Keys.onReturnPressed: function(event) {
                        if (root.activeCategoryOverrideCount > 0) {
                            root._requestPageReset();
                            event.accepted = true;
                        }
                    }
                    Keys.onEnterPressed: function(event) {
                        if (root.activeCategoryOverrideCount > 0) {
                            root._requestPageReset();
                            event.accepted = true;
                        }
                    }
                    Keys.onSpacePressed: function(event) {
                        if (root.activeCategoryOverrideCount > 0) {
                            root._requestPageReset();
                            event.accepted = true;
                        }
                    }

                    InlayBadge {
                        id: pageResetBadge
                        anchors.centerIn: parent
                        maxWidth: Math.max(80, toolbarCol.width)
                        text: root._confirmPageReset
                            ? Strings.t("settingsResetPageConfirm", Config.locale)
                            : (root.activeCategoryOverrideCount > 0
                                ? Strings.t("settingsResetPageLabelCount", Config.locale, { count: root.activeCategoryOverrideCount })
                                : Strings.t("settingsResetPageLabel", Config.locale))
                        uppercase: false
                        active: false
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 10
                        verticalPadding: Profile.isTablet ? 10 : 4
                        inactiveFillColor: root._confirmPageReset
                            ? Theme.dangerFill
                            : (pageResetTap.pressed
                                ? Theme.surfacePress
                                : ((!Profile.isTablet && pageResetHover.hovered && root.activeCategoryOverrideCount > 0) ? Theme.surfaceHigh : Theme.flintPlate))
                        inactiveTextColor: root._confirmPageReset
                            ? Theme.dangerFg
                            : (root.activeCategoryOverrideCount > 0 ? Theme.sparkAmber : Theme.flintTextMuted)
                        borderColor: pageResetWrap.activeFocus
                            ? Theme.focusRing
                            : (root._confirmPageReset
                                ? Theme.dangerOxide
                                : (root.activeCategoryOverrideCount > 0 ? Theme.sparkDim : Theme.controlBorder))
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: pageResetWrap.activeFocus
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.focusRing
                        z: 2
                    }

                    HoverHandler {
                        id: pageResetHover
                        enabled: !Profile.isTablet
                        cursorShape: root.activeCategoryOverrideCount > 0 ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                    }

                    TapHandler {
                        id: pageResetTap
                        enabled: root.activeCategoryOverrideCount > 0
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root._requestPageReset()
                    }
                }

                Item {
                    id: pageResetCancelWrap
                    objectName: "settingsPageResetCancelBtn"
                    visible: pageResetWrap.visible && root._confirmPageReset
                    implicitWidth: pageResetCancelBadge.implicitWidth
                    implicitHeight: Math.max(Profile.isTablet ? 48 : 28, pageResetCancelBadge.implicitHeight)
                    width: implicitWidth
                    height: implicitHeight
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: Strings.t("settingsCancelResetAria", Config.locale)

                    Keys.onReturnPressed: function(event) {
                        root._confirmPageReset = false;
                        confirmPageResetTimer.stop();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: function(event) {
                        root._confirmPageReset = false;
                        confirmPageResetTimer.stop();
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: function(event) {
                        root._confirmPageReset = false;
                        confirmPageResetTimer.stop();
                        event.accepted = true;
                    }

                    InlayBadge {
                        id: pageResetCancelBadge
                        anchors.centerIn: parent
                        text: Strings.t("cancel", Config.locale)
                        uppercase: false
                        active: false
                        showCornerNotch: false
                        chamferSize: Theme.chamferSm
                        fontPixelSize: Theme.px(11)
                        horizontalPadding: 10
                        verticalPadding: Profile.isTablet ? 10 : 4
                        inactiveFillColor: Theme.flintPlate
                        inactiveTextColor: Theme.chalkText
                        borderColor: pageResetCancelWrap.activeFocus ? Theme.focusRing : Theme.controlBorder
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            root._confirmPageReset = false;
                            confirmPageResetTimer.stop();
                        }
                    }
                }

                // Language selector (AUTO / EN / JA)
                Row {
                    id: localeSelectorRow
                    objectName: "settingsLocaleSelector"
                    spacing: 4
                    Accessible.role: Accessible.Grouping
                    Accessible.name: Strings.t("settingsLocaleAria", Config.locale)

                    readonly property string configuredLocale: (Config.shell && Config.shell.locale)
                        ? String(Config.shell.locale).trim().toLowerCase()
                        : "auto"

                    Repeater {
                        model: [
                            { value: "auto", labelKey: "settingsLocaleAuto" },
                            { value: "en", label: "EN" },
                            { value: "ja", label: "日本語" }
                        ]

                        delegate: Item {
                            id: locChoice
                            required property var modelData
                            readonly property bool selected: localeSelectorRow.configuredLocale === locChoice.modelData.value
                            readonly property string choiceText: locChoice.modelData.labelKey
                                ? Strings.t(locChoice.modelData.labelKey, Config.locale)
                                : String(locChoice.modelData.label || "")

                            objectName: "settingsLocaleBtn_" + locChoice.modelData.value
                            implicitWidth: locBadge.implicitWidth
                            implicitHeight: Math.max(Profile.isTablet ? 48 : 28, locBadge.implicitHeight)
                            width: implicitWidth
                            height: implicitHeight
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: locChoice.selected
                            Accessible.name: locChoice.choiceText

                            Keys.onReturnPressed: function(event) {
                                Config.setStateValue("shell.locale", locChoice.modelData.value);
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: function(event) {
                                Config.setStateValue("shell.locale", locChoice.modelData.value);
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: function(event) {
                                Config.setStateValue("shell.locale", locChoice.modelData.value);
                                event.accepted = true;
                            }

                            InlayBadge {
                                id: locBadge
                                anchors.centerIn: parent
                                text: locChoice.choiceText
                                uppercase: false
                                active: locChoice.selected
                                showCornerNotch: locChoice.selected
                                chamferSize: Theme.chamferSm
                                fontPixelSize: Theme.px(11)
                                horizontalPadding: 8
                                verticalPadding: Profile.isTablet ? 10 : 4
                                inactiveFillColor: (!Profile.isTablet && locHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate
                                inactiveTextColor: Theme.chalkText
                                activeFillColor: Theme.chalkSurface
                                activeTextColor: Theme.inkOnChalk
                                borderColor: locChoice.activeFocus
                                    ? Theme.sparkAmber
                                    : (locChoice.selected ? Theme.chalkSurface : Theme.hairlineOuter)
                            }

                            HoverHandler {
                                id: locHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: Config.setStateValue("shell.locale", locChoice.modelData.value)
                            }
                        }
                    }
                }
            }

            // Config parse error warning banner (P1-4)
            ChamferSurface {
                id: configParseErrorBanner
                objectName: "configParseErrorBanner"
                visible: {
                    void root._cfgRev;
                    return Config.configParseError.length > 0;
                }
                width: parent.width
                implicitHeight: configErrCol.implicitHeight + 16
                height: visible ? implicitHeight : 0
                chamferTL: false
                chamferTR: true
                chamferBL: false
                chamferBR: false
                chamferSize: Theme.chamferSm
                fillColor: Theme.dangerBg
                borderColor: Theme.dangerOxide
                borderWidth: Theme.borderWidth
                cornerNotch: true
                sparkColor: Theme.dangerOxide

                Column {
                    id: configErrCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 2

                    Text {
                        width: parent.width
                        text: "⚠ " + Strings.t("configParseErrorTitle", Config.locale)
                        color: Theme.dangerOxide
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(11)
                        font.weight: Font.Bold
                        wrapMode: Text.Wrap
                    }

                    Text {
                        width: parent.width
                        text: {
                            void root._cfgRev;
                            return Config.configParseError;
                        }
                        color: Theme.chalkText
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.px(10)
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
        }
    }

    // ==================== BODY AREA ====================
    Item {
        id: bodyArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: parent.bottom

        // Navigation pane: 210px sidebar (>=720), 56px icon rail (520-719), or full-width drill-down (<520)
        RecessedWell {
            id: navPane
            objectName: "settingsNavPane"
            visible: root._showNavPane && !root.showSearchResults
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root._showSidebar ? 210 : (root._showRail ? 56 : parent.width)
            fillColor: Theme.flintWell
            topBorderColor: Theme.wellBorder
            bottomBorderColor: Theme.wellBorder

            Rectangle {
                visible: root._showSidebar || root._showRail
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: Theme.hairlineOuter
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: root._showRail ? 4 : 8
                contentHeight: navCol.implicitHeight
                clip: true
                boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
                boundsMovement: Flickable.FollowBoundsBehavior
                flickDeceleration: Theme.flickDeceleration
                maximumFlickVelocity: Theme.flickMaxVelocity
                rebound: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.elasticReboundMs
                        easing.type: Easing.OutQuint
                    }
                }

                Column {
                    id: navCol
                    width: parent.width
                    spacing: root._showRail ? 4 : 6

                    Repeater {
                        model: root.categories

                        delegate: ChamferSurface {
                            id: catItem
                            required property var modelData
                            readonly property bool selected: !root._isDrilldown && root.activeCategory === modelData.id
                            readonly property int ovCount: SettingsModel.countCategoryOverrides(root._overrideList, modelData.id)

                            objectName: "settingsNavItem_" + modelData.id
                            width: navCol.width
                            height: root._isDrilldown
                                ? (Profile.isTablet ? 64 : 56)
                                : (Profile.isTablet ? 48 : 42)
                            chamferTL: false
                            chamferTR: true
                            chamferBL: false
                            chamferBR: false
                            chamferSize: Theme.chamferSm
                            fillColor: catItem.selected
                                ? Theme.chalkSurface
                                : (catTap.pressed
                                    ? Theme.surfacePress
                                    : ((!Profile.isTablet && catHover.hovered)
                                        ? Theme.surfaceHigh
                                        : (root._isDrilldown ? Theme.flintPlate : "transparent")))
                            borderColor: catItem.activeFocus
                                ? Theme.sparkAmber
                                : (catItem.selected
                                    ? Theme.chalkSurface
                                    : (root._isDrilldown ? Theme.hairlineOuter : "transparent"))
                            borderWidth: catItem.activeFocus ? 2 : Theme.borderWidth
                            cornerNotch: catItem.selected
                            sparkColor: Theme.sparkAmber
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: String(catItem.modelData.title || catItem.modelData.shortTitle || catItem.modelData.id)

                            Keys.onReturnPressed: function(event) {
                                root._selectCategory(catItem.modelData.id, true);
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: function(event) {
                                root._selectCategory(catItem.modelData.id, true);
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: function(event) {
                                root._selectCategory(catItem.modelData.id, true);
                                event.accepted = true;
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: root._showRail ? 0 : 12
                                anchors.right: parent.right
                                anchors.rightMargin: root._showRail ? 0 : 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root._showRail ? parent.width : 20
                                    horizontalAlignment: Text.AlignHCenter
                                    text: String(catItem.modelData.icon || "")
                                    color: catItem.selected ? Theme.inkOnChalk : Theme.chalkText
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                }

                                Column {
                                    visible: !root._showRail
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - 30 - (catItem.ovCount > 0 ? 28 : 0) - (root._isDrilldown ? 18 : 0))
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: String(catItem.modelData.shortTitle || catItem.modelData.title)
                                        color: catItem.selected ? Theme.inkOnChalk : Theme.chalkText
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(13)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: root._isDrilldown
                                        width: parent.width
                                        text: String(catItem.modelData.subtitle || "")
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    visible: !root._showRail && catItem.ovCount > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 0
                                    color: catItem.selected ? Theme.inkOnChalk : Theme.sparkAmber
                                }

                                Text {
                                    visible: root._isDrilldown
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 18
                                }
                            }

                            Rectangle {
                                visible: root._showRail && catItem.ovCount > 0
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 5
                                width: 6
                                height: 6
                                radius: 0
                                color: catItem.selected ? Theme.inkOnChalk : Theme.sparkAmber
                            }

                            HoverHandler {
                                id: catHover
                                enabled: !Profile.isTablet
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: catTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root._selectCategory(catItem.modelData.id, true)
                            }
                        }
                    }
                }
            }
        }

        // Detail pane (category pages or live search/override results)
        Flickable {
            id: detailFlick
            objectName: "settingsDetailFlick"
            visible: root._showDetailPane || root.showSearchResults
            anchors.left: (root.showSearchResults || root._isDrilldown) ? parent.left : navPane.right
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: detailWrapper.implicitHeight
            clip: true
            boundsBehavior: Theme.reducedMotion ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
            boundsMovement: Flickable.FollowBoundsBehavior
            flickDeceleration: Theme.flickDeceleration
            maximumFlickVelocity: Theme.flickMaxVelocity
            rebound: Transition {
                NumberAnimation {
                    properties: "x,y"
                    duration: Theme.elasticReboundMs
                    easing.type: Easing.OutQuint
                }
            }

            Item {
                id: detailWrapper
                width: detailFlick.width
                implicitHeight: detailInner.implicitHeight + 32
                height: implicitHeight

                Column {
                    id: detailInner
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(Math.max(0, detailFlick.width - 28), 640)
                    y: 16
                    spacing: 14

                    // Search / Override filter results list
                    Column {
                        visible: root.showSearchResults
                        width: parent.width
                        spacing: 8

                        Text {
                            width: parent.width
                            text: root.onlyOverridden && root.searchQuery.trim().length === 0
                                ? Strings.t("settingsOverridesHeader", Config.locale, { count: root.searchResults.length })
                                : Strings.t("settingsSearchResultsHeader", Config.locale, { count: root.searchResults.length })
                            color: Theme.flintTextMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.px(10)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                        }

                        Text {
                            visible: root.searchResults.length === 0
                            width: parent.width
                            text: root.onlyOverridden
                                ? Strings.t("settingsNoOverrides", Config.locale)
                                : Strings.t("settingsNoSearchMatches", Config.locale)
                            color: Theme.flintTextMuted
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.px(13)
                            wrapMode: Text.Wrap
                        }

                        Repeater {
                            model: root.showSearchResults ? root.searchResults : []

                            delegate: ChamferSurface {
                                id: resultRow
                                required property var modelData
                                width: detailInner.width
                                implicitHeight: Math.max(Profile.isTablet ? 56 : 48, resCol.implicitHeight + 16)
                                height: implicitHeight
                                clip: true
                                chamferTL: false
                                chamferTR: true
                                chamferBL: false
                                chamferBR: false
                                chamferSize: Theme.chamferSm
                                fillColor: resTap.pressed
                                    ? Theme.surfacePress
                                    : ((!Profile.isTablet && resHover.hovered) ? Theme.surfaceHigh : Theme.flintPlate)
                                borderColor: resultRow.activeFocus
                                    ? Theme.sparkAmber
                                    : (resultRow.modelData.overridden ? Theme.sparkDim : Theme.hairlineOuter)
                                borderWidth: resultRow.activeFocus ? 2 : Theme.borderWidth
                                cornerNotch: resultRow.modelData.overridden
                                sparkColor: Theme.sparkAmber
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: String(resultRow.modelData.label || "")

                                Keys.onReturnPressed: function(event) {
                                    root._jumpToResult(resultRow.modelData);
                                    event.accepted = true;
                                }
                                Keys.onEnterPressed: function(event) {
                                    root._jumpToResult(resultRow.modelData);
                                    event.accepted = true;
                                }
                                Keys.onSpacePressed: function(event) {
                                    root._jumpToResult(resultRow.modelData);
                                    event.accepted = true;
                                }

                                Column {
                                    id: resCol
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: resChevron.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2

                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            width: Math.min(implicitWidth, parent.width)
                                            elide: Text.ElideRight
                                            text: String(resultRow.modelData.label || "")
                                            color: Theme.chalkText
                                            font.family: Theme.fontSans
                                            font.pixelSize: Theme.px(13)
                                            font.weight: Font.DemiBold
                                        }

                                        InlayBadge {
                                            maxWidth: parent.width
                                            text: String(resultRow.modelData.categoryTitle || "")
                                            uppercase: false
                                            chamferSize: Theme.chamferSm
                                            fontPixelSize: Theme.px(9)
                                            horizontalPadding: 6
                                            verticalPadding: 1
                                            inactiveFillColor: Theme.flintWell
                                            inactiveTextColor: Theme.flintTextMuted
                                            borderColor: Theme.hairlineInner
                                        }

                                        InlayBadge {
                                            maxWidth: parent.width
                                            visible: !!resultRow.modelData.overridden
                                            text: "OVERRIDE"
                                            active: true
                                            showCornerNotch: false
                                            chamferSize: Theme.chamferSm
                                            fontPixelSize: Theme.px(9)
                                            horizontalPadding: 6
                                            verticalPadding: 1
                                            activeFillColor: Theme.flintWell
                                            activeTextColor: Theme.sparkAmber
                                            borderColor: Theme.sparkAmber
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        text: String(resultRow.modelData.description || "")
                                        color: Theme.flintTextMuted
                                        font.family: Theme.fontSans
                                        font.pixelSize: Theme.px(11)
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    id: resChevron
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: Theme.flintTextMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 18
                                }

                                HoverHandler {
                                    id: resHover
                                    enabled: !Profile.isTablet
                                    cursorShape: Qt.PointingHandCursor
                                }

                                TapHandler {
                                    id: resTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: root._jumpToResult(resultRow.modelData)
                                }
                            }
                        }
                    }

                    // Active page header & content
                    Column {
                        visible: !root.showSearchResults
                        width: parent.width
                        spacing: 14

                        Column {
                            width: parent.width
                            spacing: 4

                            Row {
                                width: parent.width
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    horizontalAlignment: Text.AlignHCenter
                                    text: String(root.activeCategoryMeta.icon || "")
                                    color: Theme.sparkAmber
                                    font.family: Theme.fontMono
                                    font.pixelSize: 18
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(40, parent.width - 26)
                                    text: String(root.activeCategoryMeta.title || "")
                                    color: Theme.chalkText
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.px(18)
                                    font.weight: Font.Bold
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text {
                                width: parent.width
                                text: String(root.activeCategoryMeta.subtitle || "")
                                color: Theme.flintTextMuted
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.px(12)
                                wrapMode: Text.Wrap
                            }
                        }

                        Loader {
                            id: pageLoader
                            width: parent.width
                            sourceComponent: {
                                switch (root.activeCategory) {
                                case "display": return displayPageComp;
                                case "audio": return audioPageComp;
                                case "network": return networkPageComp;
                                case "appearance": return appearancePageComp;
                                case "shell": return shellPageComp;
                                case "tablet": return tabletPageComp;
                                case "system": return systemPageComp;
                                default: return displayPageComp;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: displayPageComp
        DisplayPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: audioPageComp
        AudioNotificationsPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: networkPageComp
        NetworkPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: appearancePageComp
        AppearancePage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: shellPageComp
        ShellLayoutPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: tabletPageComp
        TabletWindowingPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }

    Component {
        id: systemPageComp
        SystemPowerPage {
            ctx: root.ctx
            highlightItemId: root.highlightItemId
        }
    }
}
