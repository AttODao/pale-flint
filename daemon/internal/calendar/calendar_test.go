// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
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

// ==================== Wave F1 Regression Tests ====================

func TestCalDAVRejectsCrossOriginAndLoopbackSSRF(t *testing.T) {
	var victimHits atomic.Int32
	var victimAuth atomic.Value
	victim := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		victimHits.Add(1)
		if auth := r.Header.Get("Authorization"); auth != "" {
			victimAuth.Store(auth)
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("SECRET"))
	}))
	defer victim.Close()

	// Verify resolveHrefURL directly blocks cross-origin, different-port, protocol-relative,
	// userinfo, backslash, and plain-http loopback hrefs from an HTTPS source.
	badHrefs := []string{
		"https://evil.example/a.ics",
		"http://evil.example/b.ics",
		"//evil.example/c.ics",
		"https://cal.example.com:8443/d.ics",
		"http://127.0.0.1:8080/secret.ics",
		"http://localhost/secret.ics",
		"https://user:pass@cal.example.com/e.ics",
		"/\\evil.example/f.ics",
		"/bad\r\nhref.ics",
		victim.URL + "/secret.ics",
	}
	for _, h := range badHrefs {
		if got, err := resolveHrefURL("https://cal.example.com/dav/", h); err == nil {
			t.Errorf("resolveHrefURL accepted malicious href %q -> %q", h, got)
		}
	}
	if got, err := resolveHrefURL("https://cal.example.com/dav/", "/dav/ev1.ics"); err != nil || got != "https://cal.example.com/dav/ev1.ics" {
		t.Fatalf("expected valid same-origin href accepted, got %q err=%v", got, err)
	}

	// Malicious CalDAV server returning SSRF/cross-origin hrefs in REPORT response.
	evilCal := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case "PROPFIND":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"><D:response><D:href>/cal/</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response></D:multistatus>`))
		case "REPORT":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">` +
				`<D:response><D:href>` + victim.URL + `/secret.ics</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>"x"</D:getetag></D:prop></D:propstat></D:response>` +
				`<D:response><D:href>http://evil.example/steal.ics</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>"y"</D:getetag></D:prop></D:propstat></D:response>` +
				`</D:multistatus>`))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer evilCal.Close()

	dir := t.TempDir()
	pwFile := filepath.Join(dir, "pw")
	_ = os.WriteFile(pwFile, []byte("top-secret-password"), 0o600)
	store := NewStore(dir, "", nil)
	src, _ := store.UpsertSource(Source{
		ID:        "cal-sec",
		Kind:      "caldav",
		Name:      "Sec",
		Visible:   true,
		URL:       evilCal.URL + "/cal/",
		Username:  "alice",
		SecretRef: "path:" + pwFile,
	})
	client := NewCalDAVClient(nil, evilCal.Client())
	_ = client.SyncSource(context.Background(), store, src)
	if victimHits.Load() != 0 || victimAuth.Load() != nil {
		t.Fatalf("SSRF leak during SyncSource! hits=%d auth=%v", victimHits.Load(), victimAuth.Load())
	}

	// Tampered cross-origin Href on PUT/DELETE/doRequest must fail before sending credentials.
	if _, err := client.doRequest(context.Background(), src, http.MethodPut, victim.URL+"/pwn.ics", nil, strings.NewReader("x")); err == nil {
		t.Fatal("expected doRequest to reject cross-origin PUT")
	}
	if _, err := client.doRequest(context.Background(), src, http.MethodDelete, victim.URL+"/pwn.ics", nil, nil); err == nil {
		t.Fatal("expected doRequest to reject cross-origin DELETE")
	}
	if victimHits.Load() != 0 || victimAuth.Load() != nil {
		t.Fatalf("SSRF leak during doRequest! hits=%d auth=%v", victimHits.Load(), victimAuth.Load())
	}
}

func TestCalDAVMultigetBatchingAndUpdateSyncMeta(t *testing.T) {
	const totalEvents = 120
	var mu sync.Mutex
	etags := make(map[string]string, totalEvents)
	for i := 0; i < totalEvents; i++ {
		etags[fmt.Sprintf("/cal/ev-%03d.ics", i)] = `"e1"`
	}
	multigetCalls := 0
	multigetMaxChunk := 0

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		switch r.Method {
		case "PROPFIND":
			depth := r.Header.Get("Depth")
			var b strings.Builder
			b.WriteString(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:CS="http://calendarserver.org/ns/">`)
			b.WriteString(`<D:response><D:href>/cal/</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><CS:getctag>ctag-batch</CS:getctag><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>`)
			if depth == "1" {
				for href, etag := range etags {
					b.WriteString(`<D:response><D:href>` + href + `</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>` + etag + `</D:getetag><D:resourcetype/></D:prop></D:propstat></D:response>`)
				}
			}
			b.WriteString(`</D:multistatus>`)
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(b.String()))
		case "REPORT":
			body, _ := io.ReadAll(r.Body)
			text := string(body)
			if strings.Contains(text, "calendar-multiget") {
				multigetCalls++
				parts := strings.Split(text, "<D:href>")
				chunkLen := len(parts) - 1
				if chunkLen > multigetMaxChunk {
					multigetMaxChunk = chunkLen
				}
				var b strings.Builder
				b.WriteString(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">`)
				for _, p := range parts[1:] {
					href := strings.Split(p, "</D:href>")[0]
					uid := strings.TrimSuffix(strings.TrimPrefix(href, "/cal/"), ".ics")
					ics := "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:" + uid + "\r\nDTSTART;VALUE=DATE:20261224\r\nDTEND;VALUE=DATE:20261225\r\nSUMMARY:" + uid + "\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
					b.WriteString(`<D:response><D:href>` + href + `</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>` + etags[href] + `</D:getetag><C:calendar-data>` + ics + `</C:calendar-data></D:prop></D:propstat></D:response>`)
				}
				b.WriteString(`</D:multistatus>`)
				w.WriteHeader(http.StatusMultiStatus)
				_, _ = w.Write([]byte(b.String()))
				return
			}
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	}))
	defer srv.Close()

	dir := t.TempDir()
	store := NewStore(dir, "", nil)
	src, _ := store.UpsertSource(Source{ID: "cal-big", Kind: "caldav", Name: "Big", ColorToken: "steelBlue", Visible: true, URL: srv.URL + "/cal/"})
	client := NewCalDAVClient(nil, srv.Client())
	st := client.SyncSource(context.Background(), store, src)
	if st.State != "ok" || st.UpdatedCount != totalEvents {
		t.Fatalf("expected %d synced events, got %+v", totalEvents, st)
	}
	if multigetCalls != 3 || multigetMaxChunk > 50 {
		t.Fatalf("expected 3 chunked multiget requests (<=50), got calls=%d maxChunk=%d", multigetCalls, multigetMaxChunk)
	}

	// Second sync with unchanged ETags performs 0 multiget calls.
	st2 := client.SyncSource(context.Background(), store, src)
	if st2.State != "ok" || st2.UpdatedCount != 0 || multigetCalls != 3 {
		t.Fatalf("expected 0 multiget fetches on unchanged sync, got st2=%+v calls=%d", st2, multigetCalls)
	}

	// Update 1 ETag -> only 1 multiget fetch!
	mu.Lock()
	etags["/cal/ev-042.ics"] = `"e2"`
	mu.Unlock()
	st3 := client.SyncSource(context.Background(), store, src)
	if st3.State != "ok" || st3.UpdatedCount != 1 || multigetCalls != 4 {
		t.Fatalf("expected 1 updated item and 1 extra multiget call, got st3=%+v calls=%d", st3, multigetCalls)
	}

	// M3: UpdateSyncMeta never clobbers concurrent visible/name/colorToken edits.
	_, _ = store.SetSourceVisible("cal-big", false)
	if err := store.UpdateSyncMeta("cal-big", "ctag-new", "tok-new", 12345, ""); err != nil {
		t.Fatal(err)
	}
	after, _ := store.GetSource("cal-big")
	if after.Visible || after.Name != "Big" || after.ColorToken != "steelBlue" || after.CTag != "ctag-new" || after.SyncToken != "tok-new" || after.LastSyncUtc != 12345 {
		t.Fatalf("UpdateSyncMeta clobbered source fields: %+v", after)
	}
}

func TestCalDAVPerSourceMutexAndAsyncSyncNow(t *testing.T) {
	var inFlight atomic.Int32
	var maxInFlight atomic.Int32
	var putCount atomic.Int32
	release := make(chan struct{})

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodPut:
			cur := inFlight.Add(1)
			for {
				prev := maxInFlight.Load()
				if cur <= prev || maxInFlight.CompareAndSwap(prev, cur) {
					break
				}
			}
			putCount.Add(1)
			<-release
			inFlight.Add(-1)
			w.Header().Set("ETag", `"v2"`)
			w.WriteHeader(http.StatusNoContent)
		case "PROPFIND":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"><D:response><D:href>/cal/</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response></D:multistatus>`))
		case "REPORT":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"></D:multistatus>`))
		}
	}))
	defer srv.Close()

	dir := t.TempDir()
	svc := New(nil, Config{StateDir: dir, HTTPClient: srv.Client()})
	src, _ := svc.store.UpsertSource(Source{ID: "cal-mu", Kind: "caldav", Name: "Mu", Visible: true, URL: srv.URL + "/cal/"})
	_, _ = svc.store.UpsertEvent(Event{
		SourceID:   "cal-mu",
		UID:        "ev-mu-1",
		Summary:    "Concurrent",
		DTStartUtc: time.Date(2026, 12, 24, 10, 0, 0, 0, time.UTC).Unix(),
		DTEndUtc:   time.Date(2026, 12, 24, 11, 0, 0, 0, time.UTC).Unix(),
	}, "all")

	// Start two concurrent syncs on the same source (M4): must serialize, never double-PUT!
	var wg sync.WaitGroup
	wg.Add(2)
	go func() { defer wg.Done(); _ = svc.client.SyncSource(context.Background(), svc.store, src) }()
	go func() { defer wg.Done(); _ = svc.client.SyncSource(context.Background(), svc.store, src) }()
	time.Sleep(80 * time.Millisecond)
	close(release)
	wg.Wait()

	if maxInFlight.Load() != 1 || putCount.Load() != 1 {
		t.Fatalf("expected serialized single PUT, got maxInFlight=%d putCount=%d", maxInFlight.Load(), putCount.Load())
	}

	// H7: rpcSourceSyncNow returns {started:true} immediately without blocking.
	block := make(chan struct{})
	slowSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		<-block
		w.WriteHeader(http.StatusMultiStatus)
		_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"></D:multistatus>`))
	}))
	defer slowSrv.Close()
	svc2 := New(nil, Config{StateDir: t.TempDir(), HTTPClient: slowSrv.Client()})
	_, _ = svc2.store.UpsertSource(Source{ID: "cal-slow", Kind: "caldav", Name: "Slow", Visible: true, URL: slowSrv.URL + "/cal/"})

	start := time.Now()
	res, err := svc2.rpcSourceSyncNow(context.Background(), 1, json.RawMessage(`{"sourceId":"cal-slow"}`))
	elapsed := time.Since(start)
	close(block)
	if err != nil {
		t.Fatal(err)
	}
	resMap := res.(map[string]any)
	if resMap["started"] != true || elapsed > 200*time.Millisecond {
		t.Fatalf("expected immediate async {started:true}, got res=%+v elapsed=%v", resMap, elapsed)
	}
	// Wait for background sync goroutine to finish before t.TempDir() cleanup.
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		svc2.remMu.Lock()
		busy := svc2.syncInFlight["cal-slow"]
		svc2.remMu.Unlock()
		if !busy {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestWebcalPrunesRemovedUIDs(t *testing.T) {
	var mu sync.Mutex
	feed := "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" +
		"BEGIN:VEVENT\r\nUID:wc-keep\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nSUMMARY:Keep\r\nEND:VEVENT\r\n" +
		"BEGIN:VEVENT\r\nUID:wc-drop\r\nDTSTART;VALUE=DATE:20261226\r\nDTEND;VALUE=DATE:20261227\r\nSUMMARY:Drop\r\nEND:VEVENT\r\n" +
		"END:VCALENDAR\r\n"
	etag := `"wc-v1"`
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("ETag", etag)
		_, _ = w.Write([]byte(feed))
	}))
	defer srv.Close()

	store := NewStore(t.TempDir(), "", nil)
	src, _ := store.UpsertSource(Source{ID: "wc-prune", Kind: "webcal", Name: "Prune", Visible: true, URL: srv.URL + "/feed.ics"})
	client := NewCalDAVClient(nil, srv.Client())
	st1 := client.SyncSource(context.Background(), store, src)
	if st1.UpdatedCount != 2 || len(store.EventsForSource("wc-prune")) != 2 {
		t.Fatalf("expected 2 initial webcal events, got %+v", st1)
	}

	mu.Lock()
	etag = `"wc-v2"`
	feed = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" +
		"BEGIN:VEVENT\r\nUID:wc-keep\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nSUMMARY:Keep\r\nEND:VEVENT\r\n" +
		"END:VCALENDAR\r\n"
	mu.Unlock()
	st2 := client.SyncSource(context.Background(), store, src)
	if st2.DeletedCount != 1 || len(store.EventsForSource("wc-prune")) != 1 {
		t.Fatalf("expected wc-drop pruned (deleted=1), got st2=%+v events=%+v", st2, store.EventsForSource("wc-prune"))
	}
}

func TestReadOnlyEnforcementQuickAddDraftAndHolidayVisibility(t *testing.T) {
	now := time.Date(2026, 12, 24, 14, 0, 0, 0, resolveLocation("Asia/Tokyo"))
	svc := New(nil, Config{StateDir: t.TempDir(), NowFn: func() time.Time { return now }})
	_, _ = svc.store.UpsertSource(Source{ID: "wc-ro", Kind: "webcal", Name: "Team Feed", Visible: true, ReadOnly: true})

	// M6: Read-only sources reject UpsertEvent, DeleteEvent, ImportICSString.
	if _, err := svc.store.UpsertEvent(Event{SourceID: "builtin-jp-holidays", Summary: "Fake", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()}, "all"); err == nil {
		t.Fatal("expected UpsertEvent to reject read-only holiday source")
	}
	if _, err := svc.store.UpsertEvent(Event{SourceID: "wc-ro", Summary: "Fake", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()}, "all"); err == nil {
		t.Fatal("expected UpsertEvent to reject read-only webcal source")
	}
	if _, err := svc.store.DeleteEvent("wc-ro", "u1", "", "all"); err == nil {
		t.Fatal("expected DeleteEvent to reject read-only source")
	}
	sampleICS := "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:u1\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nSUMMARY:X\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
	if _, err := svc.store.ImportICSString(sampleICS, "wc-ro"); err == nil {
		t.Fatal("expected ImportICSString to reject read-only source")
	}

	// M6: Quick-add skips read-only #tags and leaves DirtyState empty on drafts.
	qa := ParseQuickAdd("明日 10:00 Test #祝日", now, "Asia/Tokyo", svc.store.ListSources())
	if qa.DraftEvent.SourceID == "builtin-jp-holidays" {
		t.Fatalf("expected QuickAdd to skip read-only source, got %q", qa.DraftEvent.SourceID)
	}
	if qa.DraftEvent.DirtyState != "" {
		t.Fatalf("expected empty DirtyState on local QuickAdd draft, got %q", qa.DraftEvent.DirtyState)
	}

	// M2: Service.IsHoliday ignores UI visibility of builtin-jp-holidays.
	if _, err := svc.store.SetSourceVisible("builtin-jp-holidays", false); err != nil {
		t.Fatal(err)
	}
	if ok, name := svc.IsHoliday("2027-01-01"); !ok || name != "元日" {
		t.Fatalf("expected IsHoliday to ignore hidden UI flag, got (%v, %q)", ok, name)
	}
}

func TestICSControlCharRejectionRRULEValidationAndWindowsTZ(t *testing.T) {
	// M8: Reject CR/LF/control chars in UID, RRULE, TZID and invalid RRULEs.
	badPayloads := []string{
		"BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:evil\\nX-INJECT:1\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nSUMMARY:X\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n",
		"BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:bad-tz\r\nDTSTART;TZID=Asia/Tokyo\x00:20261225T100000\r\nDTEND;TZID=Asia/Tokyo:20261225T110000\r\nSUMMARY:X\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n",
		"BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:bad-rrule\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nRRULE:FREQ=BOGUS\r\nSUMMARY:X\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n",
		"BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:bad-count\r\nDTSTART;VALUE=DATE:20261225\r\nDTEND;VALUE=DATE:20261226\r\nRRULE:FREQ=DAILY;COUNT=-5\r\nSUMMARY:X\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n",
	}
	for i, raw := range badPayloads {
		if _, err := ParseICSEvents(raw, "local-personal"); err == nil {
			t.Errorf("case %d: expected ParseICSEvents error for malicious/invalid ICS", i)
		}
	}

	store := NewStore(t.TempDir(), "", nil)
	now := time.Date(2026, 12, 24, 10, 0, 0, 0, time.UTC)
	for _, badEv := range []Event{
		{SourceID: "local-personal", UID: "bad\ruid", Summary: "X", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()},
		{SourceID: "local-personal", UID: "bad-tz", TZID: "UTC\nX", Summary: "X", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()},
		{SourceID: "local-personal", UID: "bad-rr", RRULE: "FREQ=WEEKLY;INTERVAL=0", Summary: "X", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()},
		{SourceID: "local-personal", UID: "bad-rr2", RRULE: "FREQ=DAILY;UNKNOWN=1", Summary: "X", DTStartUtc: now.Unix(), DTEndUtc: now.Add(time.Hour).Unix()},
	} {
		if _, err := store.UpsertEvent(badEv, "all"); err == nil {
			t.Errorf("expected UpsertEvent error for %+v", badEv)
		}
	}

	// M7: Windows -> IANA timezone fallback.
	winCases := map[string]string{
		"Tokyo Standard Time":   "Asia/Tokyo",
		"Pacific Standard Time": "America/Los_Angeles",
		"Eastern Standard Time": "America/New_York",
		"GMT Standard Time":     "Europe/London",
		"UTC":                   "Etc/UTC",
	}
	for winTZ, wantIANA := range winCases {
		raw := "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:win-tz\r\n" +
			"DTSTART;TZID=" + winTZ + ":20261224T100000\r\n" +
			"DTEND;TZID=" + winTZ + ":20261224T110000\r\n" +
			"SUMMARY:WinTZ\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
		evs, err := ParseICSEvents(raw, "local-personal")
		if err != nil || len(evs) != 1 {
			t.Fatalf("failed parsing Windows TZ %q: evs=%d err=%v", winTZ, len(evs), err)
		}
		if evs[0].TZID != wantIANA {
			t.Errorf("Windows TZ %q -> got %q, want %q", winTZ, evs[0].TZID, wantIANA)
		}
	}
}

type failingRoundTripper struct{}

func (failingRoundTripper) RoundTrip(*http.Request) (*http.Response, error) {
	return nil, fmt.Errorf("network disabled in unit test")
}

func waitSyncIdle(svc *Service, sourceID string) {
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		svc.remMu.Lock()
		busy := svc.syncInFlight[sourceID]
		svc.remMu.Unlock()
		if !busy {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestSourceUpsertPasswordKeyringAndDelete(t *testing.T) {
	const wantUser = "ato"
	const wantPass = "super-secret-caldav-pw"
	var authSeen atomic.Value

	ics := strings.Join([]string{
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"BEGIN:VEVENT",
		"UID:kr-ev-1",
		"DTSTART;TZID=Asia/Tokyo:20261225T100000",
		"DTEND;TZID=Asia/Tokyo:20261225T110000",
		"SUMMARY:Keyring Synced",
		"END:VEVENT",
		"END:VCALENDAR",
	}, "\r\n") + "\r\n"

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		user, pass, ok := r.BasicAuth()
		if !ok || user != wantUser || pass != wantPass {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		authSeen.Store(user)
		switch r.Method {
		case "PROPFIND":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:CS="http://calendarserver.org/ns/"><D:response><D:href>/cal/</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><CS:getctag>ctag-kr-1</CS:getctag><D:sync-token>tok-kr-1</D:sync-token></D:prop></D:propstat></D:response></D:multistatus>`))
		case "REPORT":
			w.WriteHeader(http.StatusMultiStatus)
			_, _ = w.Write([]byte(`<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><D:sync-token>tok-kr-2</D:sync-token><D:response><D:href>/cal/kr-ev-1.ics</D:href><D:propstat><D:status>HTTP/1.1 200 OK</D:status><D:prop><D:getetag>"kr-1"</D:getetag><C:calendar-data>` + ics + `</C:calendar-data></D:prop></D:propstat></D:response></D:multistatus>`))
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	}))
	defer srv.Close()

	dir := t.TempDir()
	secretFile := filepath.Join(dir, "secrets.json")
	secrets := remote.NewSecretStore(secretFile, "")
	svc := New(nil, Config{
		StateDir:    dir,
		SecretStore: secrets,
		HTTPClient:  srv.Client(),
	})

	// Reject empty name, invalid kind, and plaintext secretRef.
	for _, bad := range []string{
		`{"kind":"caldav","name":"","url":"https://cal.example.com/dav/"}`,
		`{"kind":"bogus","name":"Bad"}`,
		`{"kind":"caldav","name":"Plain","url":"https://cal.example.com/dav/","secretRef":"plaintext-pw"}`,
		`{"kind":"caldav","name":"Insecure","url":"http://cal.example.com/dav/","allowInsecure":false}`,
	} {
		if _, err := svc.rpcSourceUpsert(context.Background(), 1, json.RawMessage(bad)); err == nil {
			t.Errorf("expected rpcSourceUpsert error for %s", bad)
		}
	}

	// Upsert CalDAV source with transient password (visible omitted -> defaults to true).
	rawAdd, _ := json.Marshal(map[string]any{
		"kind":       "caldav",
		"name":       "Work (Radicale)",
		"url":        srv.URL + "/cal/",
		"username":   wantUser,
		"password":   wantPass,
		"colorToken": "steelBlue",
	})
	res, err := svc.rpcSourceUpsert(context.Background(), 2, rawAdd)
	if err != nil {
		t.Fatalf("rpcSourceUpsert failed: %v", err)
	}
	saved := res.(map[string]any)["source"].(Source)
	if !strings.HasPrefix(saved.ID, "caldav-") {
		t.Fatalf("expected caldav- ID prefix, got %q", saved.ID)
	}
	if saved.SecretRef != "keyring:caldav:"+saved.ID {
		t.Fatalf("expected keyring secretRef, got %q", saved.SecretRef)
	}
	if !saved.Visible {
		t.Fatalf("expected omitted visible to default to true")
	}

	// Verify plaintext password NEVER touches sources.json.
	sourcesBytes, err := os.ReadFile(filepath.Join(dir, "clock-calendar", "sources.json"))
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(sourcesBytes), wantPass) || strings.Contains(strings.ToLower(string(sourcesBytes)), `"password"`) {
		t.Fatalf("sources.json leaked plaintext password: %s", string(sourcesBytes))
	}

	// Verify SecretStore holds the password and auto-triggered sync authenticated cleanly.
	gotPw, ok, err := secrets.Lookup("caldav", saved.ID)
	if err != nil || !ok || gotPw != wantPass {
		t.Fatalf("SecretStore lookup failed: ok=%v pw=%q err=%v", ok, gotPw, err)
	}
	waitSyncIdle(svc, saved.ID)
	if authSeen.Load() != wantUser {
		t.Fatalf("expected auto-sync to authenticate as %q, got %v", wantUser, authSeen.Load())
	}
	if _, ok := svc.Store().GetEvent(saved.ID, "kr-ev-1", ""); !ok {
		t.Fatalf("expected auto-synced event kr-ev-1 in store")
	}

	// Updating metadata without password preserves SecretRef, Visible, and SyncToken.
	rawUpdate, _ := json.Marshal(map[string]any{
		"id":         saved.ID,
		"kind":       "caldav",
		"name":       "Work Updated",
		"url":        saved.URL,
		"username":   wantUser,
		"colorToken": "safeChalk",
	})
	updRes, err := svc.rpcSourceUpsert(context.Background(), 3, rawUpdate)
	if err != nil {
		t.Fatalf("metadata update failed: %v", err)
	}
	updated := updRes.(map[string]any)["source"].(Source)
	waitSyncIdle(svc, saved.ID)
	if updated.SecretRef != "keyring:caldav:"+saved.ID || !updated.Visible || updated.SyncToken != "tok-kr-2" {
		t.Fatalf("update lost source state: %+v", updated)
	}

	// Refuse deleting protected built-in holiday and local-personal sources.
	for _, protectedID := range []string{"builtin-jp-holidays", "local-personal"} {
		rawDel, _ := json.Marshal(map[string]any{"id": protectedID})
		if _, err := svc.rpcSourceDelete(context.Background(), 4, rawDel); err == nil {
			t.Fatalf("expected delete refusal for protected source %q", protectedID)
		}
	}

	// Deleting user CalDAV source removes source and clears keyring secret.
	rawDel, _ := json.Marshal(map[string]any{"id": saved.ID})
	delRes, err := svc.rpcSourceDelete(context.Background(), 5, rawDel)
	if err != nil || delRes.(map[string]any)["deleted"] != true {
		t.Fatalf("rpcSourceDelete failed: res=%+v err=%v", delRes, err)
	}
	if _, ok := svc.Store().GetSource(saved.ID); ok {
		t.Fatalf("deleted source still present in store")
	}
	if _, ok, _ := secrets.Lookup("caldav", saved.ID); ok {
		t.Fatalf("expected keyring secret cleared after source deletion")
	}

	// AllowInsecure=true accepts non-loopback http:// URL (offline RoundTripper avoids network).
	svcOffline := New(nil, Config{
		StateDir:    t.TempDir(),
		SecretStore: remote.NewSecretStore(filepath.Join(t.TempDir(), "s.json"), ""),
		HTTPClient:  &http.Client{Transport: failingRoundTripper{}},
	})
	rawHTTP, _ := json.Marshal(map[string]any{
		"kind":          "caldav",
		"name":          "LAN Radicale",
		"url":           "http://cal.example.com/dav/",
		"allowInsecure": true,
	})
	httpRes, err := svcOffline.rpcSourceUpsert(context.Background(), 6, rawHTTP)
	if err != nil {
		t.Fatalf("expected allowInsecure=true http URL accepted, got %v", err)
	}
	httpSrc := httpRes.(map[string]any)["source"].(Source)
	waitSyncIdle(svcOffline, httpSrc.ID)
	if !strings.HasPrefix(httpSrc.URL, "http://cal.example.com/dav/") {
		t.Fatalf("unexpected saved URL: %q", httpSrc.URL)
	}
}
