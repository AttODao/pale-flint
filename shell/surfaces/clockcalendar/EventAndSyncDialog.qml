pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import "../../core"
import "../../core/ListUtil.js" as ListUtil
import "../../core/ClockCalendarModel.js" as ClockCal
import "../../components"

// Dual/tabbed Event Editor (RFC 5545 VEVENT, RRULE, recurrence scope, VALARM reminders, writable source selector),
// Two-Way CalDAV Sources + ETag 412 Conflict Resolution + .ics Import Confirmation dialog.
Rectangle {
    id: root

    property var service: null
    property string mode: "event" // "event" | "sync" | "ics"
    property string pendingIcsPath: ""
    property var draftEvent: null
    property string selectedDateKey: ""
    property string prefillStartTime: "14:00"
    property string prefillEndTime: "15:00"

    signal closeRequested()
    signal modeRequested(string nextMode)

    color: "#88101214"
    z: 40
    clip: true

    property string _summary: ""
    property string _location: ""
    property string _notes: ""
    property string _sourceId: ""
    property string _icsTargetSourceId: ""
    property bool _allDay: false
    property string _date: ""
    property string _startTime: "14:00"
    property string _endTime: "15:00"
    property string _tzid: ""
    property string _rrule: ""
    property string _recurrenceId: ""
    property var _exdates: []
    property var _extraValarms: []
    property int _reminderSec: -900
    property string _scope: "all"
    property bool _confirmDelete: false
    property string _validationError: ""
    property string _icsPathDraft: ""

    readonly property bool _compact: root.width < 520
    readonly property bool _isRecurring: !!(root.draftEvent && ((root.draftEvent.rrule && String(root.draftEvent.rrule).length > 0) || (root.draftEvent.recurrenceId && String(root.draftEvent.recurrenceId).length > 0)))
    readonly property var _sources: root.service ? ListUtil.toArray(root.service.sources) : []
    readonly property var _writableSources: {
        let out = [];
        for (let i = 0; i < root._sources.length; i++) {
            const s = root._sources[i];
            if (!s) continue;
            if (s.readOnly || s.kind === "builtin_holidays" || s.kind === "webcal") continue;
            out.push(s);
        }
        return out;
    }
    readonly property var _selectedSourceObj: {
        for (let i = 0; i < root._sources.length; i++) {
            if (root._sources[i] && String(root._sources[i].id) === root._sourceId) return root._sources[i];
        }
        return root._writableSources.length > 0 ? root._writableSources[0] : null;
    }
    readonly property var _conflicts: root.service ? ListUtil.toArray(root.service.conflicts) : []

    onDraftEventChanged: _loadDraft()
    onPendingIcsPathChanged: {
        if (root.pendingIcsPath.length > 0) {
            _icsPathDraft = root.pendingIcsPath;
        }
    }
    onVisibleChanged: {
        if (visible) _loadDraft();
    }

    function _defaultDateKey() {
        if (root.selectedDateKey && root.selectedDateKey.length > 0) return root.selectedDateKey;
        const d = new Date();
        return ClockCal.formatDateKey(d.getFullYear(), d.getMonth() + 1, d.getDate());
    }

    function _defaultTzid() {
        if (root.service && root.service.localTz && String(root.service.localTz).length > 0) {
            return String(root.service.localTz);
        }
        try {
            const z = Intl.DateTimeFormat().resolvedOptions().timeZone;
            if (z) return String(z);
        } catch (e) {
            // Fall through to UTC when Intl lacks timezone support.
        }
        return "Etc/UTC";
    }

    function _firstWritableSourceId() {
        return root._writableSources.length > 0 ? String(root._writableSources[0].id) : "";
    }

    function _loadDraft() {
        const d = root.draftEvent;
        _confirmDelete = false;
        _validationError = "";
        _scope = "all";
        if (!_icsTargetSourceId) _icsTargetSourceId = _firstWritableSourceId();
        if (root.pendingIcsPath.length > 0) _icsPathDraft = root.pendingIcsPath;
        if (d) {
            _summary = String(d.summary || "");
            _location = String(d.location || "");
            _notes = String(d.description || "");
            _sourceId = String(d.sourceId || _firstWritableSourceId());
            _allDay = !!d.allDay;
            _date = String(d.date || _defaultDateKey());
            _startTime = String(d.startTime || root.prefillStartTime || "14:00");
            _endTime = String(d.endTime || root.prefillEndTime || "15:00");
            _tzid = String(d.tzid || _defaultTzid());
            _rrule = String(d.rrule || "");
            _recurrenceId = String(d.recurrenceId || "");
            _exdates = ListUtil.isListLike(d.exdates) ? ListUtil.toArray(d.exdates) : [];
            const va = ListUtil.isListLike(d.valarms) ? ListUtil.toArray(d.valarms) : [];
            if (va.length > 0) {
                _reminderSec = Number(va[0]);
                _extraValarms = va.slice(1);
            } else {
                _reminderSec = 1; // sentinel: no reminder
                _extraValarms = [];
            }
        } else {
            _summary = "";
            _location = "";
            _notes = "";
            _sourceId = _firstWritableSourceId();
            _allDay = false;
            _date = _defaultDateKey();
            _startTime = root.prefillStartTime || "14:00";
            _endTime = root.prefillEndTime || "15:00";
            _tzid = _defaultTzid();
            _rrule = "";
            _recurrenceId = "";
            _exdates = [];
            _extraValarms = [];
            _reminderSec = -900;
        }
    }

    function _parseStrictTime(str) {
        const m = String(str || "").trim().match(/^(\d{2}):(\d{2})$/);
        if (!m) return null;
        const hh = parseInt(m[1], 10);
        const mm = parseInt(m[2], 10);
        if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
        return { hour: hh, minute: mm };
    }

    function _commitEvent() {
        if (!root.service || _summary.trim().length === 0) return;
        const targetSource = _sourceId || _firstWritableSourceId();
        if (!targetSource) {
            _validationError = Strings.t("clockCal.cal.noWritableSource", Config.locale);
            return;
        }
        const p = ClockCal.parseDateKey(_date.trim());
        if (!p) {
            _validationError = Strings.t("clockCal.editor.invalidDateTime", Config.locale);
            return;
        }
        const checkDt = new Date(Date.UTC(p.year, p.month - 1, p.day));
        if (checkDt.getUTCFullYear() !== p.year || (checkDt.getUTCMonth() + 1) !== p.month || checkDt.getUTCDate() !== p.day) {
            _validationError = Strings.t("clockCal.editor.invalidDateTime", Config.locale);
            return;
        }
        let sh = 0, sm = 0, eh = 0, em = 0;
        if (!_allDay) {
            const st = _parseStrictTime(_startTime);
            const en = _parseStrictTime(_endTime);
            if (!st || !en) {
                _validationError = Strings.t("clockCal.editor.invalidDateTime", Config.locale);
                return;
            }
            sh = st.hour; sm = st.minute;
            eh = en.hour; em = en.minute;
        }
        const tz = _tzid.trim() || _defaultTzid();
        const offMin = ClockCal.tzOffsetMinutes(tz, Date.UTC(p.year, p.month - 1, p.day, 12, 0, 0));
        const startUtc = Math.floor((Date.UTC(p.year, p.month - 1, p.day, _allDay ? 0 : sh, _allDay ? 0 : sm, 0) - offMin * 60000) / 1000);
        const endUtc = _allDay
            ? startUtc + 86400
            : Math.floor((Date.UTC(p.year, p.month - 1, p.day, eh, em, 0) - offMin * 60000) / 1000);
        if (!_allDay && endUtc <= startUtc) {
            _validationError = Strings.t("clockCal.editor.endBeforeStart", Config.locale);
            return;
        }
        _validationError = "";

        const nextValarms = [];
        if (_reminderSec <= 0) {
            nextValarms.push(_reminderSec);
            for (let i = 0; i < _extraValarms.length; i++) nextValarms.push(_extraValarms[i]);
        }

        const ev = {
            uid: (root.draftEvent && root.draftEvent.uid) ? String(root.draftEvent.uid) : "",
            recurrenceId: _recurrenceId,
            sourceId: targetSource,
            summary: _summary.trim(),
            location: _location.trim(),
            description: _notes.trim(),
            dtstartUtc: startUtc,
            dtendUtc: endUtc,
            tzid: tz,
            allDay: _allDay,
            rrule: _rrule,
            exdates: _exdates,
            transp: (root.draftEvent && root.draftEvent.transp) ? String(root.draftEvent.transp) : "OPAQUE",
            valarms: nextValarms
        };
        if (typeof root.service.upsertEvent === "function") {
            root.service.upsertEvent(ev, root._isRecurring ? root._scope : "all");
        }
        root.closeRequested();
    }

    function _requestDelete() {
        if (!root.draftEvent) return;
        if (!root._confirmDelete) {
            root._confirmDelete = true;
            return;
        }
        if (root.service && root.service.deleteEvent) {
            root.service.deleteEvent(
                root.draftEvent.sourceId,
                root.draftEvent.uid,
                root.draftEvent.recurrenceId || "",
                root._isRecurring ? root._scope : "all"
            );
        }
        root._confirmDelete = false;
        root.closeRequested();
    }

    function _confirmIcsImport() {
        const p = String(root.pendingIcsPath || root._icsPathDraft || "").trim();
        if (!p) {
            _validationError = Strings.t("clockCal.editor.icsEmptyPath", Config.locale);
            return;
        }
        const target = _icsTargetSourceId || _firstWritableSourceId();
        if (!target) {
            _validationError = Strings.t("clockCal.cal.noWritableSource", Config.locale);
            return;
        }
        _validationError = "";
        if (root.service && root.service.importIcs) {
            root.service.importIcs(p, target);
        }
        root.closeRequested();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    ChamferSurface {
        id: sheet
        width: root._compact ? root.width : Math.min(720, root.width - 32)
        height: root._compact ? Math.min(root.height - 24, 620) : Math.min(root.height - 40, 620)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: root._compact ? undefined : parent.verticalCenter
        anchors.bottom: root._compact ? parent.bottom : undefined
        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true
        chamferSize: 14
        fillColor: Theme.flintPlate
        borderColor: Theme.hairlineOuter
        clip: true

        MouseArea { anchors.fill: parent } // block backdrop click

        Column {
            anchors.fill: parent
            anchors.margins: root._compact ? 12 : 18
            spacing: 12

            // Header tabs: Event Editor | CalDAV Sync & Sources | .ics Confirm
            Item {
                id: dialogHeader
                width: parent.width
                height: (Profile.isTablet || Profile.isTabletDevice) ? 44 : 36

                Row {
                    anchors.left: parent.left
                    anchors.right: dialogCloseBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    MineralButton {
                        visible: root.mode !== "ics"
                        compact: true
                        text: root.draftEvent ? Strings.t("clockCal.editor.titleEdit", Config.locale) : Strings.t("clockCal.editor.titleNew", Config.locale)
                        active: root.mode === "event"
                        onClicked: root.modeRequested("event")
                    }
                    MineralButton {
                        visible: root.mode !== "ics"
                        compact: true
                        text: Strings.t("clockCal.sync.modalTitle", Config.locale)
                        active: root.mode === "sync"
                        onClicked: root.modeRequested("sync")
                    }
                    Text {
                        visible: root.mode === "ics"
                        text: Strings.t("clockCal.editor.icsTitle", Config.locale)
                        color: Theme.chalkText
                        font.pixelSize: Theme.px(14)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MineralButton {
                    id: dialogCloseBtn
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    compact: true
                    glyphName: "close"
                    minHeightPx: 32
                    onClicked: root.closeRequested()
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.hairlineInner }

            // Scrollable body
            Flickable {
                width: parent.width
                height: Math.max(120, parent.height - dialogHeader.height - dialogFooter.height - 37)
                contentWidth: width
                contentHeight: root.mode === "event" ? eventCol.implicitHeight : (root.mode === "ics" ? icsCol.implicitHeight : syncCol.implicitHeight)
                clip: true

                Column {
                    id: eventCol
                    visible: root.mode === "event"
                    width: parent.width
                    spacing: 10

                    Text { text: Strings.t("clockCal.editor.summary", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextField {
                        objectName: "eventEditorSummaryField"
                        width: parent.width
                        height: 38
                        placeholderText: Strings.t("clockCal.editor.summary", Config.locale)
                        placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                        text: root._summary
                        onTextChanged: root._summary = text
                        color: Theme.chalkText
                        font.pixelSize: Theme.px(13)
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Row {
                        width: parent.width
                        spacing: 8
                        Column {
                            width: (parent.width - 8) / 2
                            spacing: 4
                            Text { text: Strings.t("clockCal.editor.start", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                            TextField {
                                objectName: "eventEditorDateField"
                                width: parent.width; height: 34
                                placeholderText: "YYYY-MM-DD"
                                placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                                text: root._date
                                onTextChanged: root._date = text
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                                background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                            }
                        }
                        Column {
                            width: (parent.width - 8) / 2
                            spacing: 4
                            Text { text: Strings.t("clockCal.editor.timezone", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                            TextField {
                                width: parent.width; height: 34
                                placeholderText: "Etc/UTC"
                                placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                                text: root._tzid
                                onTextChanged: root._tzid = text
                                color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                                background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                            }
                        }
                    }

                    Row {
                        visible: !root._allDay
                        width: parent.width
                        spacing: 8
                        TextField {
                            objectName: "eventEditorStartField"
                            width: (parent.width - 8) / 2; height: 34
                            placeholderText: "HH:MM"
                            placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                            text: root._startTime; onTextChanged: root._startTime = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        TextField {
                            objectName: "eventEditorEndField"
                            width: (parent.width - 8) / 2; height: 34
                            placeholderText: "HH:MM"
                            placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                            text: root._endTime; onTextChanged: root._endTime = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(12)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        MineralButton {
                            compact: true
                            text: Strings.t("clockCal.editor.allDay", Config.locale)
                            active: root._allDay
                            onClicked: root._allDay = !root._allDay
                        }
                        Repeater {
                            model: [
                                { k: "", l: Strings.t("clockCal.editor.recNone", Config.locale) },
                                { k: "FREQ=DAILY", l: Strings.t("clockCal.editor.recDaily", Config.locale) },
                                { k: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", l: Strings.t("clockCal.editor.recWeekday", Config.locale) },
                                { k: "FREQ=WEEKLY", l: Strings.t("clockCal.editor.recWeekly", Config.locale) },
                                { k: "FREQ=MONTHLY", l: Strings.t("clockCal.editor.recMonthly", Config.locale) }
                            ]
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: modelData.l
                                active: root._rrule === modelData.k
                                onClicked: root._rrule = modelData.k
                            }
                        }
                    }

                    // Explicit scope selector for recurring event edit / delete
                    Flow {
                        objectName: "eventEditorScopeRow"
                        visible: root._isRecurring
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: [
                                { k: "single", l: Strings.t("clockCal.editor.scopeSingle", Config.locale) },
                                { k: "future", l: Strings.t("clockCal.editor.scopeFuture", Config.locale) },
                                { k: "all", l: Strings.t("clockCal.editor.scopeAll", Config.locale) }
                            ]
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: modelData.l
                                active: root._scope === modelData.k
                                activeFillColor: Theme.sparkAmber
                                activeTextColor: Theme.inkOnChalk
                                onClicked: root._scope = modelData.k
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.editor.reminders", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: [
                                { s: 1, l: Strings.t("clockCal.editor.reminderNone", Config.locale) },
                                { s: 0, l: Strings.t("clockCal.editor.reminderAtTime", Config.locale) },
                                { s: -300, l: Strings.t("clockCal.editor.reminderMinutes", Config.locale, { min: 5 }) },
                                { s: -900, l: Strings.t("clockCal.editor.reminderMinutes", Config.locale, { min: 15 }) },
                                { s: -1800, l: Strings.t("clockCal.editor.reminderMinutes", Config.locale, { min: 30 }) },
                                { s: -3600, l: Strings.t("clockCal.editor.reminderHours", Config.locale, { hr: 1 }) },
                                { s: -86400, l: Strings.t("clockCal.editor.reminderDays", Config.locale, { day: 1 }) }
                            ]
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: modelData.l
                                active: root._reminderSec === modelData.s
                                onClicked: root._reminderSec = modelData.s
                            }
                        }
                    }

                    Text { text: Strings.t("clockCal.editor.location", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextField {
                        width: parent.width; height: 34
                        placeholderText: Strings.t("clockCal.editor.location", Config.locale)
                        placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                        text: root._location; onTextChanged: root._location = text
                        color: Theme.chalkText; font.pixelSize: Theme.px(12)
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Text { text: Strings.t("clockCal.editor.calendar", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    Flow {
                        objectName: "eventEditorSourceSelector"
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: root._writableSources
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: String(modelData.name || modelData.id)
                                active: root._sourceId === String(modelData.id)
                                activeFillColor: ClockCal.mineralDimColor(modelData.colorToken)
                                activeTextColor: ClockCal.mineralColor(modelData.colorToken)
                                borderColor: ClockCal.mineralColor(modelData.colorToken)
                                onClicked: root._sourceId = String(modelData.id)
                            }
                        }
                    }
                    Row {
                        visible: root._selectedSourceObj !== null
                        spacing: 6
                        Rectangle {
                            width: 10; height: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: root._selectedSourceObj ? ClockCal.mineralColor(root._selectedSourceObj.colorToken) : Theme.sparkAmber
                        }
                        Text {
                            text: root._selectedSourceObj ? String(root._selectedSourceObj.name || root._selectedSourceObj.id) : ""
                            color: Theme.flintTextMuted; font.pixelSize: Theme.px(10)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Text { text: Strings.t("clockCal.editor.notes", Config.locale); color: Theme.flintTextMuted; font.pixelSize: Theme.px(11) }
                    TextArea {
                        width: parent.width; height: 72
                        placeholderText: Strings.t("clockCal.editor.notes", Config.locale)
                        placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                        text: root._notes; onTextChanged: root._notes = text
                        color: Theme.chalkText; font.pixelSize: Theme.px(12); wrapMode: TextEdit.Wrap
                        background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                    }

                    Text {
                        objectName: "eventEditorValidationError"
                        visible: root._validationError.length > 0
                        width: parent.width
                        text: root._validationError
                        color: Theme.dangerOxide; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap
                    }
                }

                Column {
                    id: icsCol
                    objectName: "icsImportConfirmPanel"
                    visible: root.mode === "ics"
                    width: parent.width
                    spacing: 12

                    Text {
                        text: Strings.t("clockCal.editor.icsFileLabel", Config.locale)
                        color: Theme.flintTextMuted; font.pixelSize: Theme.px(11)
                    }
                    ChamferSurface {
                        width: parent.width; height: 40
                        chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                        fillColor: Theme.flintWell; borderColor: Theme.hairlineOuter
                        Text {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            text: root.pendingIcsPath || root._icsPathDraft
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(11)
                            elide: Text.ElideMiddle
                        }
                    }

                    Text {
                        text: Strings.t("clockCal.editor.icsTargetCalendar", Config.locale)
                        color: Theme.flintTextMuted; font.pixelSize: Theme.px(11)
                    }
                    Flow {
                        width: parent.width; spacing: 6
                        Repeater {
                            model: root._writableSources
                            delegate: MineralButton {
                                required property var modelData
                                compact: true
                                text: String(modelData.name || modelData.id)
                                active: root._icsTargetSourceId === String(modelData.id)
                                activeFillColor: ClockCal.mineralDimColor(modelData.colorToken)
                                activeTextColor: ClockCal.mineralColor(modelData.colorToken)
                                borderColor: ClockCal.mineralColor(modelData.colorToken)
                                onClicked: root._icsTargetSourceId = String(modelData.id)
                            }
                        }
                    }

                    Text {
                        visible: root._validationError.length > 0
                        width: parent.width
                        text: root._validationError
                        color: Theme.dangerOxide; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap
                    }
                }

                Column {
                    id: syncCol
                    visible: root.mode === "sync"
                    width: parent.width
                    spacing: 10

                    // ETag 412 conflicts banner
                    Repeater {
                        model: root._conflicts
                        delegate: ChamferSurface {
                            required property var modelData
                            width: syncCol.width
                            height: confCol.implicitHeight + 20
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 8
                            fillColor: "#299E3B2E"
                            borderColor: Theme.dangerOxide

                            Column {
                                id: confCol
                                anchors.fill: parent; anchors.margins: 10; spacing: 6
                                Row {
                                    spacing: 6
                                    MineralGlyph { name: "alert"; glyphSize: 14; strokeColor: Theme.dangerOxide }
                                    Text { text: Strings.t("clockCal.sync.conflictTitle", Config.locale) + " · " + String(modelData.summary || ""); color: Theme.dangerOxide; font.pixelSize: Theme.px(12); font.weight: Font.DemiBold }
                                }
                                Text { text: Strings.t("clockCal.sync.conflictBody", Config.locale); color: Theme.chalkText; font.pixelSize: Theme.px(11); wrapMode: Text.Wrap; width: parent.width }
                                Flow {
                                    width: parent.width; spacing: 6
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.keepLocal", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "keepLocal")
                                    }
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.acceptRemote", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "acceptRemote")
                                    }
                                    MineralButton {
                                        compact: true; text: Strings.t("clockCal.sync.duplicateLocal", Config.locale)
                                        onClicked: if (root.service && root.service.resolveConflict) root.service.resolveConflict(modelData.sourceId, modelData.uid, modelData.recurrenceId || "", "duplicateLocal")
                                    }
                                }
                            }
                        }
                    }

                    // Configured sources list
                    Repeater {
                        model: root._sources
                        delegate: ChamferSurface {
                            required property var modelData
                            width: syncCol.width
                            height: 52
                            chamferTL: false; chamferBL: false; chamferBR: false; chamferTR: true; chamferSize: 6
                            fillColor: Theme.flintWell; borderColor: Theme.hairlineOuter

                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                Rectangle { width: 8; height: 24; color: ClockCal.mineralColor(modelData.colorToken); anchors.verticalCenter: parent.verticalCenter }
                                Column {
                                    width: Math.max(60, parent.width - 130)
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { text: String(modelData.name || modelData.id); color: Theme.chalkText; font.pixelSize: Theme.px(12); elide: Text.ElideRight; width: parent.width }
                                    Text { text: String(modelData.kind || "local") + (modelData.url ? (" · " + modelData.url) : ""); color: Theme.flintTextMuted; font.family: Theme.fontMono; font.pixelSize: Theme.px(10); elide: Text.ElideRight; width: parent.width }
                                }
                                MineralButton {
                                    compact: true
                                    text: modelData.visible ? "ON" : "OFF"
                                    active: !!modelData.visible
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: if (root.service && root.service.toggleSource) root.service.toggleSource(modelData.id, !modelData.visible)
                                }
                            }
                        }
                    }

                    // .ics import/export row
                    Row {
                        width: parent.width
                        spacing: 8
                        TextField {
                            width: Math.max(80, parent.width - 210)
                            height: 34
                            placeholderText: Strings.t("clockCal.sync.icsPlaceholder", Config.locale)
                            placeholderTextColor: Qt.rgba(0.60, 0.64, 0.68, 0.78)
                            text: root._icsPathDraft
                            onTextChanged: root._icsPathDraft = text
                            color: Theme.chalkText; font.family: Theme.fontMono; font.pixelSize: Theme.px(11)
                            background: Rectangle { color: Theme.flintWell; border.color: Theme.hairlineOuter; border.width: 1 }
                        }
                        MineralButton {
                            compact: true; text: Strings.t("clockCal.sync.icsImport", Config.locale)
                            onClicked: {
                                if (root._icsPathDraft.trim().length > 0) {
                                    root.modeRequested("ics");
                                }
                            }
                        }
                        MineralButton {
                            compact: true; text: Strings.t("clockCal.sync.icsExport", Config.locale)
                            onClicked: if (root.service && root.service.exportIcs && root._icsPathDraft.length > 0) root.service.exportIcs(root._icsPathDraft, "")
                        }
                    }
                }
            }

            // Footer actions
            Item {
                id: dialogFooter
                width: parent.width
                height: (Profile.isTablet || Profile.isTabletDevice) ? 44 : 38

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    MineralButton {
                        visible: root.mode === "sync"
                        glyphName: "sync"
                        text: Strings.t("clockCal.sync.now", Config.locale)
                        primary: true
                        onClicked: if (root.service && root.service.syncNow) root.service.syncNow("all")
                    }
                    MineralButton {
                        objectName: "eventEditorDeleteBtn"
                        visible: root.mode === "event" && root.draftEvent !== null
                        danger: true
                        text: root._confirmDelete
                            ? Strings.t("clockCal.editor.confirmDelete", Config.locale)
                            : Strings.t("clockCal.editor.delete", Config.locale)
                        onClicked: root._requestDelete()
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    MineralButton {
                        text: Strings.t("cancel", Config.locale)
                        onClicked: root.closeRequested()
                    }
                    MineralButton {
                        objectName: "eventEditorSaveBtn"
                        visible: root.mode === "event"
                        primary: true
                        text: Strings.t("clockCal.editor.save", Config.locale)
                        onClicked: root._commitEvent()
                    }
                    MineralButton {
                        objectName: "icsImportConfirmBtn"
                        visible: root.mode === "ics"
                        primary: true
                        text: Strings.t("clockCal.editor.icsConfirm", Config.locale)
                        onClicked: root._confirmIcsImport()
                    }
                }
            }
        }
    }
}
