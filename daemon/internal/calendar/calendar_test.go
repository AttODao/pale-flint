// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestJapaneseHolidays2026And2027(t *testing.T) {
	want2026 := map[string]string{
		"2026-01-01": "元日",
		"2026-01-12": "成人の日",
		"2026-02-11": "建国記念の日",
		"2026-02-23": "天皇誕生日",
		"2026-03-20": "春分の日",
		"2026-04-29": "昭和の日",
		"2026-05-03": "憲法記念日",
		"2026-05-04": "みどりの日",
		"2026-05-05": "こどもの日",
		"2026-05-06": "振替休日",
		"2026-07-20": "海の日",
		"2026-08-11": "山の日",
		"2026-09-21": "敬老の日",
		"2026-09-22": "国民の休日",
		"2026-09-23": "秋分の日",
		"2026-10-12": "スポーツの日",
		"2026-11-03": "文化の日",
		"2026-11-23": "勤労感謝の日",
	}
	for date, wantName := range want2026 {
		ok, got := IsHoliday(date)
		if !ok || got != wantName {
			t.Errorf("IsHoliday(%s) = (%v, %q), want (true, %q)", date, ok, got, wantName)
		}
	}

	want2027 := map[string]string{
		"2027-01-01": "元日",
		"2027-01-11": "成人の日",
		"2027-03-21": "春分の日",
		"2027-03-22": "振替休日",
		"2027-09-23": "秋分の日",
	}
	for date, wantName := range want2027 {
		ok, got := IsHoliday(date)
		if !ok || got != wantName {
			t.Errorf("IsHoliday(%s) = (%v, %q), want (true, %q)", date, ok, got, wantName)
		}
	}

	for _, nonHol := range []string{"2026-12-24", "2026-12-25", "2026-09-24", "2027-01-04"} {
		if ok, name := IsHoliday(nonHol); ok {
			t.Errorf("IsHoliday(%s) unexpectedly returned holiday %q", nonHol, name)
		}
	}

	// Verify 2020 Olympic shift
	if ok, name := IsHoliday("2020-07-24"); !ok || name != "スポーツの日" {
		t.Errorf("expected 2020-07-24 スポーツの日, got (%v, %q)", ok, name)
	}
}

func TestICSRoundTripPreservesXProperties(t *testing.T) {
	raw := strings.Join([]string{
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"PRODID:-//Test//Test//EN",
		"BEGIN:VEVENT",
		"UID:uid-roundtrip-1",
		"DTSTART;TZID=Asia/Tokyo:20261224T140000",
		"DTEND;TZID=Asia/Tokyo:20261224T153000",
		"SUMMARY:Wayland Shell IPC 設計レビュー\\, 第2回",
		"LOCATION:渋谷オフィス; 4F",
		"DESCRIPTION:Line 1\\nLine 2 with a very long Japanese text that should ",
		" fold cleanly across 75 UTF-8 octets without splitting characters.",
		"RRULE:FREQ=WEEKLY;BYDAY=TH;COUNT=4",
		"EXDATE;TZID=Asia/Tokyo:20261231T140000",
		"TRANSP:OPAQUE",
		"X-CUSTOM-ROOM:Mineral-A",
		"X-APPLE-TRAVEL-ADVISORY-BEHAVIOR:AUTOMATIC",
		"BEGIN:VALARM",
		"ACTION:DISPLAY",
		"DESCRIPTION:Reminder",
		"TRIGGER:-PT15M",
		"END:VALARM",
		"END:VEVENT",
		"END:VCALENDAR",
	}, "\r\n") + "\r\n"

	parsed, err := ParseICSEvents(raw, "local-personal")
	if err != nil {
		t.Fatalf("ParseICSEvents error: %v", err)
	}
	if len(parsed) != 1 {
		t.Fatalf("expected 1 event, got %d", len(parsed))
	}
	ev := parsed[0]
	if ev.UID != "uid-roundtrip-1" {
		t.Fatalf("unexpected UID: %q", ev.UID)
	}
	if ev.Summary != "Wayland Shell IPC 設計レビュー, 第2回" {
		t.Fatalf("unexpected Summary: %q", ev.Summary)
	}
	if ev.Location != "渋谷オフィス; 4F" {
		t.Fatalf("unexpected Location: %q", ev.Location)
	}
	if !strings.Contains(ev.Description, "Line 1\nLine 2") {
		t.Fatalf("unexpected Description: %q", ev.Description)
	}
	if len(ev.VAlarms) != 1 || ev.VAlarms[0] != -900 {
		t.Fatalf("expected VAlarms [-900], got %v", ev.VAlarms)
	}
	if len(ev.ExDates) != 1 {
		t.Fatalf("expected 1 ExDate, got %v", ev.ExDates)
	}

	// Update summary and re-serialize: unknown X-* properties must survive.
	ev.Summary = "Updated Summary"
	out := SerializeEvent(ev)
	if !strings.Contains(out, "X-CUSTOM-ROOM:Mineral-A") {
		t.Fatalf("lost X-CUSTOM-ROOM on serialize:\n%s", out)
	}
	if !strings.Contains(out, "X-APPLE-TRAVEL-ADVISORY-BEHAVIOR:AUTOMATIC") {
		t.Fatalf("lost X-APPLE-TRAVEL-ADVISORY-BEHAVIOR on serialize:\n%s", out)
	}
	if !strings.Contains(out, "TRIGGER:-PT15M") {
		t.Fatalf("lost VALARM trigger on serialize:\n%s", out)
	}
	reparsed, err := ParseICSEvents(out, "local-personal")
	if err != nil || len(reparsed) != 1 || reparsed[0].Summary != "Updated Summary" {
		t.Fatalf("reparse failed: err=%v len=%d", err, len(reparsed))
	}
}

func TestRRuleExpansionExDateAndOverride(t *testing.T) {
	jst := resolveLocation("Asia/Tokyo")
	start := time.Date(2026, 12, 1, 10, 0, 0, 0, jst)
	master := Event{
		UID:        "rec-1",
		SourceID:   "local-personal",
		Summary:    "Standup",
		DTStartUtc: start.Unix(),
		DTEndUtc:   start.Add(30 * time.Minute).Unix(),
		TZID:       "Asia/Tokyo",
		RRULE:      "FREQ=WEEKLY;BYDAY=TU,TH;COUNT=5",
		ExDates:    []string{time.Date(2026, 12, 3, 10, 0, 0, 0, jst).UTC().Format("20060102T150405Z")},
		Transp:     "OPAQUE",
	}
	ovOrig := time.Date(2026, 12, 8, 10, 0, 0, 0, jst)
	ovNew := time.Date(2026, 12, 8, 15, 0, 0, 0, jst)
	override := Event{
		UID:          "rec-1",
		RecurrenceID: ovOrig.UTC().Format("20060102T150405Z"),
		SourceID:     "local-personal",
		Summary:      "Standup (Moved)",
		DTStartUtc:   ovNew.Unix(),
		DTEndUtc:     ovNew.Add(45 * time.Minute).Unix(),
		TZID:         "Asia/Tokyo",
		Transp:       "OPAQUE",
	}

	rangeStart := time.Date(2026, 12, 1, 0, 0, 0, 0, jst).Unix()
	rangeEnd := time.Date(2026, 12, 31, 0, 0, 0, 0, jst).Unix()
	occs := ExpandEventOccurrences(master, []Event{override}, "sparkAmber", rangeStart, rangeEnd)
	// COUNT=5 yields Dec 1 (Tue), Dec 3 (Thu - excluded), Dec 8 (Tue - overridden to 15:00), Dec 10 (Thu), Dec 15 (Tue) => 4 visible occurrences.
	if len(occs) != 4 {
		t.Fatalf("expected 4 occurrences, got %d: %+v", len(occs), occs)
	}
	if occs[0].Date != "2026-12-01" || occs[0].StartTime != "10:00" {
		t.Errorf("unexpected occ[0]: %+v", occs[0])
	}
	if occs[1].Date != "2026-12-08" || occs[1].StartTime != "15:00" || occs[1].Summary != "Standup (Moved)" {
		t.Errorf("expected overridden occ[1] at 15:00, got %+v", occs[1])
	}
	if occs[2].Date != "2026-12-10" || occs[3].Date != "2026-12-15" {
		t.Errorf("unexpected tail dates: %s, %s", occs[2].Date, occs[3].Date)
	}

	// Test MONTHLY BYMONTHDAY=-1 (last day of Feb/Mar/Apr)
	mStart := time.Date(2026, 1, 31, 9, 0, 0, 0, jst)
	mEv := Event{
		UID:        "monthly-last",
		SourceID:   "local-personal",
		Summary:    "Month Close",
		DTStartUtc: mStart.Unix(),
		DTEndUtc:   mStart.Add(time.Hour).Unix(),
		TZID:       "Asia/Tokyo",
		RRULE:      "FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3",
	}
	mOccs := ExpandEventOccurrences(mEv, nil, "steelBlue", mStart.Unix(), time.Date(2026, 5, 1, 0, 0, 0, 0, jst).Unix())
	if len(mOccs) != 3 || mOccs[0].Date != "2026-01-31" || mOccs[1].Date != "2026-02-28" || mOccs[2].Date != "2026-03-31" {
		t.Fatalf("unexpected monthly -1 occurrences: %+v", mOccs)
	}
}

func TestQuickAddBilingualParser(t *testing.T) {
	jst := resolveLocation("Asia/Tokyo")
	// Thursday, Dec 24, 2026 14:35 JST
	now := time.Date(2026, 12, 24, 14, 35, 0, 0, jst)
	sources := []Source{
		{ID: "local-personal", Name: "個人", Kind: "local", ColorToken: "sparkAmber", Visible: true},
		{ID: "cal-work", Name: "Work (Radicale)", Kind: "caldav", ColorToken: "steelBlue", Visible: true},
		{ID: "local-focus", Name: "Focus", Kind: "local", ColorToken: "safeChalk", Visible: true},
	}

	jp := ParseQuickAdd("明日 14:00-15:00 歯医者 @渋谷 !30m #個人", now, "Asia/Tokyo", sources)
	if jp.DraftEvent.Summary != "歯医者" {
		t.Errorf("JP summary = %q, want 歯医者", jp.DraftEvent.Summary)
	}
	if jp.DraftEvent.Location != "渋谷" {
		t.Errorf("JP location = %q, want 渋谷", jp.DraftEvent.Location)
	}
	if jp.DraftEvent.SourceID != "local-personal" {
		t.Errorf("JP sourceID = %q, want local-personal", jp.DraftEvent.SourceID)
	}
	if len(jp.DraftEvent.VAlarms) != 1 || jp.DraftEvent.VAlarms[0] != -1800 {
		t.Errorf("JP VAlarms = %v, want [-1800]", jp.DraftEvent.VAlarms)
	}
	jpStart := time.Unix(jp.DraftEvent.DTStartUtc, 0).In(jst)
	jpEnd := time.Unix(jp.DraftEvent.DTEndUtc, 0).In(jst)
	if jpStart.Format("2006-01-02 15:04") != "2026-12-25 14:00" || jpEnd.Format("15:04") != "15:00" {
		t.Errorf("JP time = %s -> %s", jpStart.Format("2006-01-02 15:04"), jpEnd.Format("15:04"))
	}

	en := ParseQuickAdd("Fri 10:00 Release Sync 45m !15m #Work", now, "Asia/Tokyo", sources)
	if en.DraftEvent.Summary != "Release Sync" {
		t.Errorf("EN summary = %q, want Release Sync", en.DraftEvent.Summary)
	}
	if en.DraftEvent.SourceID != "cal-work" {
		t.Errorf("EN sourceID = %q, want cal-work", en.DraftEvent.SourceID)
	}
	if len(en.DraftEvent.VAlarms) != 1 || en.DraftEvent.VAlarms[0] != -900 {
		t.Errorf("EN VAlarms = %v, want [-900]", en.DraftEvent.VAlarms)
	}
	enStart := time.Unix(en.DraftEvent.DTStartUtc, 0).In(jst)
	enEnd := time.Unix(en.DraftEvent.DTEndUtc, 0).In(jst)
	if enStart.Format("2006-01-02 15:04") != "2026-12-25 10:00" || enEnd.Format("15:04") != "10:45" {
		t.Errorf("EN time = %s -> %s", enStart.Format("2006-01-02 15:04"), enEnd.Format("15:04"))
	}

	// Verify commit=false does not mutate store
	stateDir := t.TempDir()
	svc := New(nil, Config{StateDir: stateDir, NowFn: func() time.Time { return now }})
	rawParams, _ := json.Marshal(map[string]any{"input": "明日 16:00 テスト #個人", "commit": false})
	if _, err := svc.rpcEventQuickAdd(context.Background(), 1, rawParams); err != nil {
		t.Fatalf("quickAdd preview failed: %v", err)
	}
	if got := svc.Store().EventsForSource("local-personal"); len(got) != 0 {
		t.Fatalf("expected 0 stored events for commit=false, got %d", len(got))
	}
}

func TestConfigCalDAVImportAndNoDuplicates(t *testing.T) {
	dir := t.TempDir()
	cfgPath := filepath.Join(dir, "config.json")
	cfg := `{
  "integrations": {
    "caldav": {
      "enabled": true,
      "pollIntervalSec": 180,
      "sources": [
        {
          "name": "Work/main",
          "color": "#8FB1D4",
          "url": "https://cal.example.test/ato/work/",
          "username": "ato",
          "passwordFile": "/run/secrets/radicale-pass",
          "allowInsecureHttp": false
        }
      ]
    }
  }
}`
	if err := os.WriteFile(cfgPath, []byte(cfg), 0o600); err != nil {
		t.Fatal(err)
	}

	s1 := NewStore(dir, cfgPath, nil)
	s2 := NewStore(dir, cfgPath, nil) // Reload must not duplicate source URLs.
	count := 0
	for _, src := range s2.ListSources() {
		if strings.HasPrefix(src.URL, "https://cal.example.test") {
			count++
			if src.ColorToken != "steelBlue" {
				t.Errorf("expected mapped steelBlue, got %q", src.ColorToken)
			}
			if src.SecretRef != "path:/run/secrets/radicale-pass" {
				t.Errorf("unexpected SecretRef: %q", src.SecretRef)
			}
		}
	}
	if count != 1 || len(s1.ListSources()) != len(s2.ListSources()) {
		t.Fatalf("expected exactly 1 imported CalDAV source without duplicates, got count=%d len1=%d len2=%d",
			count, len(s1.ListSources()), len(s2.ListSources()))
	}
}

func TestCalDAVTwoWaySyncAndETagConflict(t *testing.T) {
	var mu sync.Mutex
	remoteETag := `"v1"`
	remoteICS := strings.Join([]string{
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"BEGIN:VEVENT",
		"UID:ev-sync-1",
		"DTSTART;TZID=Asia/Tokyo:20261224T140000",
		"DTEND;TZID=Asia/Tokyo:20261224T150000",
		"SUMMARY:Server v1",
		"END:VEVENT",
		"END:VCALENDAR",
	}, "\r\n") + "\r\n"
	lastIfMatch := ""

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		switch r.Method {
		case "PROPFIND":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:CS="http://calendarserver.org/ns/"><D:response><D:href>/cal/</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><CS:getctag>ctag-1</CS:getctag><D:sync-token>tok-1</D:sync-token></D:prop></D:propstat></D:response></D:multistatus>`))
		case "REPORT":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><D:sync-token>tok-2</D:sync-token><D:response><D:href>/cal/ev-sync-1.ics</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>` + remoteETag + `</D:getetag><C:calendar-data>` + remoteICS + `</C:calendar-data></D:prop></D:propstat></D:response></D:multistatus>`))
		case http.MethodGet:
			w.Header().Set("ETag", remoteETag)
			w.Header().Set("Content-Type", "text/calendar")
			_, _ = w.Write([]byte(remoteICS))
		case http.MethodPut:
			ifMatch := r.Header.Get("If-Match")
			lastIfMatch = ifMatch
			if ifMatch != "" && ifMatch != remoteETag {
				w.WriteHeader(http.StatusPreconditionFailed)
				return
			}
			body, _ := io.ReadAll(r.Body)
			remoteICS = string(body)
			remoteETag = `"v3"`
			w.Header().Set("ETag", remoteETag)
			w.WriteHeader(http.StatusNoContent)
		case http.MethodDelete:
			remoteICS = ""
			w.WriteHeader(http.StatusNoContent)
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	}))
	defer srv.Close()

	// Reject non-loopback insecure http:// URL
	if _, err := ValidateCalDAVURL("http://cal.example.com/dav/", false); err == nil {
		t.Fatalf("expected insecure non-loopback http URL to be rejected")
	}

	dir := t.TempDir()
	pwFile := filepath.Join(dir, "caldav.pw")
	_ = os.WriteFile(pwFile, []byte("secret-pass\n"), 0o600)

	now := time.Date(2026, 12, 24, 12, 0, 0, 0, time.UTC)
	store := NewStore(dir, "", func() time.Time { return now })
	src, err := store.UpsertSource(Source{
		ID:         "cal-test",
		Kind:       "caldav",
		Name:       "Work",
		ColorToken: "steelBlue",
		Visible:    true,
		URL:        srv.URL + "/cal/",
		Username:   "ato",
		SecretRef:  "path:" + pwFile,
	})
	if err != nil {
		t.Fatal(err)
	}

	client := NewCalDAVClient(nil, srv.Client())
	// Initial pull
	st := client.SyncSource(context.Background(), store, src)
	if st.State != "ok" || st.UpdatedCount != 1 {
		t.Fatalf("initial sync failed: %+v", st)
	}
	ev, ok := store.GetEvent("cal-test", "ev-sync-1", "")
	if !ok || ev.Summary != "Server v1" || ev.ETag != `"v1"` {
		t.Fatalf("unexpected pulled event: %+v", ev)
	}

	// Simulate concurrent server edit advancing ETag to "v2", plus local edit.
	mu.Lock()
	remoteETag = `"v2"`
	remoteICS = strings.ReplaceAll(remoteICS, "Server v1", "Server v2")
	mu.Unlock()

	ev.Summary = "Local Edit"
	ev.DirtyState = "upsert"
	if _, err := store.UpsertEvent(ev, "all"); err != nil {
		t.Fatal(err)
	}

	// Sync hits HTTP 412 -> must preserve BOTH local and remote ICS without overwriting.
	src, _ = store.GetSource("cal-test")
	st = client.SyncSource(context.Background(), store, src)
	if st.State != "conflict" || st.ConflictCount != 1 {
		t.Fatalf("expected conflict state, got %+v", st)
	}
	conf, _ := store.GetEvent("cal-test", "ev-sync-1", "")
	if conf.DirtyState != "conflict" || conf.Summary != "Local Edit" || !strings.Contains(conf.ConflictRemoteICS, "Server v2") {
		t.Fatalf("conflict preservation failed: %+v", conf)
	}
	if lastIfMatch != `"v1"` {
		t.Fatalf("expected PUT If-Match \"v1\", got %q", lastIfMatch)
	}

	// Resolve via keepLocal -> overwrites remote cleanly with latest ETag and resets dirtyState.
	resolved, err := client.ResolveConflict(context.Background(), store, "cal-test", "ev-sync-1", "", "keepLocal")
	if err != nil {
		t.Fatalf("ResolveConflict keepLocal failed: %v", err)
	}
	if resolved.DirtyState != "clean" || resolved.ETag != `"v3"` {
		t.Fatalf("expected clean v3 after keepLocal, got %+v", resolved)
	}

	// Verify duplicateLocal path creates a second UID while accepting remote payload.
	resolved.DirtyState = "conflict"
	resolved.Summary = "Local Fork"
	resolved.ConflictRemoteICS = strings.ReplaceAll(remoteICS, "Local Edit", "Remote Copy")
	_ = store.PutEventDirect(resolved)
	dup, err := client.ResolveConflict(context.Background(), store, "cal-test", "ev-sync-1", "", "duplicateLocal")
	if err != nil || dup.UID == "ev-sync-1" {
		t.Fatalf("duplicateLocal failed: dup=%+v err=%v", dup, err)
	}
	orig, _ := store.GetEvent("cal-test", "ev-sync-1", "")
	if orig.Summary != "Remote Copy" || orig.DirtyState != "clean" {
		t.Fatalf("expected original event to accept remote copy, got %+v", orig)
	}
}

func TestWebcalConditionalAndICSImportExport(t *testing.T) {
	hits := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits++
		if r.Header.Get("If-None-Match") == `"wc-1"` {
			w.WriteHeader(http.StatusNotModified)
			return
		}
		w.Header().Set("ETag", `"wc-1"`)
		_, _ = w.Write([]byte("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:wc-ev-1\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nSUMMARY:Webcal Holiday\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"))
	}))
	defer srv.Close()

	dir := t.TempDir()
	store := NewStore(dir, "", nil)
	src, _ := store.UpsertSource(Source{
		ID:         "wc-1",
		Kind:       "webcal",
		Name:       "Feed",
		ColorToken: "chalkSurface",
		Visible:    true,
		URL:        "webcal://" + strings.TrimPrefix(srv.URL, "http://") + "/feed.ics",
	})
	client := NewCalDAVClient(nil, srv.Client())
	st1 := client.SyncSource(context.Background(), store, src)
	if st1.State != "ok" || st1.UpdatedCount != 1 {
		t.Fatalf("first webcal sync failed: %+v", st1)
	}
	src, _ = store.GetSource("wc-1")
	st2 := client.SyncSource(context.Background(), store, src)
	if st2.State != "ok" || st2.UpdatedCount != 0 || hits != 2 {
		t.Fatalf("expected 304 on second sync, got %+v hits=%d", st2, hits)
	}

	// Export and re-import .ics
	exportPath := filepath.Join(dir, "backup.ics")
	exported, err := store.ExportICSFile(exportPath, "wc-1")
	if err != nil || exported != 1 {
		t.Fatalf("ExportICSFile failed: count=%d err=%v", exported, err)
	}
	info, err := os.Stat(exportPath)
	if err != nil || info.Mode().Perm() != 0o600 {
		t.Fatalf("expected 0600 perms on exported .ics, got %v err=%v", info.Mode().Perm(), err)
	}
	imported, err := store.ImportICSFile(exportPath, "local-personal")
	if err != nil || imported != 1 {
		t.Fatalf("ImportICSFile failed: count=%d err=%v", imported, err)
	}

	// LogFocusBlock integration check
	svc := New(nil, Config{StateDir: dir})
	start := time.Date(2026, 12, 24, 10, 0, 0, 0, resolveLocation("Asia/Tokyo"))
	if err := svc.LogFocusBlock("CalDAV ETag sync", start, start.Add(25*time.Minute), "local-focus"); err != nil {
		t.Fatalf("LogFocusBlock failed: %v", err)
	}
	focusEvs := svc.Store().EventsForSource("local-focus")
	if len(focusEvs) != 1 || focusEvs[0].Summary != "[Focus] CalDAV ETag sync" {
		t.Fatalf("unexpected focus events: %+v", focusEvs)
	}
}
