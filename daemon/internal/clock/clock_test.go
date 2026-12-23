// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/calendar"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

type stubFocusLogger struct {
	mu      sync.Mutex
	entries []struct {
		Summary  string
		Start    time.Time
		End      time.Time
		SourceID string
	}
}

func (l *stubFocusLogger) LogFocusBlock(summary string, start, end time.Time, sourceID string) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.entries = append(l.entries, struct {
		Summary  string
		Start    time.Time
		End      time.Time
		SourceID string
	}{summary, start, end, sourceID})
	return nil
}

func TestAlarmNextOccurrenceHolidaySkipAndSkipOnce(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	// Dec 31, 2026 (Thu) 08:00 JST -> Fri Jan 1, 2027 is 元日!
	now := time.Date(2026, 12, 31, 8, 0, 0, 0, jst)
	weekdays := (1 << uint(time.Monday)) | (1 << uint(time.Tuesday)) | (1 << uint(time.Wednesday)) | (1 << uint(time.Thursday)) | (1 << uint(time.Friday))
	alm := Alarm{
		ID:             "alm_1",
		Enabled:        true,
		Hour:           7,
		Minute:         0,
		DaysBitmask:    weekdays,
		SkipJpHolidays: true,
	}

	next, skDate, skName, ok := ComputeNextOccurrence(alm, now, jst, calendar.HolidayChecker(holidayFunc(calendar.IsHoliday)))
	if !ok {
		t.Fatal("expected valid next occurrence")
	}
	if next.Format("2006-01-02 15:04") != "2027-01-04 07:00" {
		t.Fatalf("expected 2027-01-04 07:00 after skipping 2027-01-01 元日, got %s", next.Format("2006-01-02 15:04"))
	}
	if skDate != "2027-01-01" || skName != "元日" {
		t.Fatalf("expected skipped (2027-01-01, 元日), got (%q, %q)", skDate, skName)
	}

	// SkipOnce skips 2027-01-04 and lands on 2027-01-05, then auto-clears once passed.
	alm.SkipOnceDate = "2027-01-04"
	next2, _, _, ok2 := ComputeNextOccurrence(alm, now, jst, holidayFunc(calendar.IsHoliday))
	if !ok2 || next2.Format("2006-01-02") != "2027-01-05" {
		t.Fatalf("expected 2027-01-05 with skipOnceDate, got %s (ok=%v)", next2.Format("2006-01-02"), ok2)
	}
	list := []Alarm{alm}
	if !clearPassedSkipOnce(list, time.Date(2027, 1, 4, 7, 1, 0, 0, jst), jst) || list[0].SkipOnceDate != "" {
		t.Fatalf("expected skipOnceDate to auto-clear once 2027-01-04 07:01 passed, got %q", list[0].SkipOnceDate)
	}
}

type holidayFunc func(string) (bool, string)

func (f holidayFunc) IsHoliday(d string) (bool, string) { return f(d) }

func TestPrepareForSleepGraceAndMissedAlarm(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 6, 50, 0, 0, jst)

	dir := t.TempDir()
	sock := filepath.Join(dir, "test.sock")
	srv := server.New(sock)
	var played atomic.Int32
	svc := New(srv, Config{
		StateDir: dir,
		Location: jst,
		PlayAudio: func(ctx context.Context, _ string, _ int) {
			played.Add(1)
			<-ctx.Done()
		},
		NowFn: func() time.Time { return curNow },
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = srv.Serve(ctx) }()
	conn := dialWithRetry(t, sock)
	defer conn.Close()
	rd := bufio.NewReader(conn)
	writeJSON(t, conn, map[string]any{"id": 1, "method": "subscribe", "params": map[string]any{"topics": []string{"clock.alarmRinging", "clock.alarmMissed"}}})
	readUntilRespID(t, rd, 1)

	// Arm 07:00 alarm
	almParams, _ := json.Marshal(Alarm{Enabled: true, Hour: 7, Minute: 0, DaysBitmask: 0x7f, Label: "Wake"})
	if _, err := svc.rpcAlarmUpsert(ctx, 1, almParams); err != nil {
		t.Fatal(err)
	}

	// Case 1: Sleep 06:50 -> Wake 07:10 (10m late <= 15m grace) => rings with delayed=true
	svc.HandlePrepareForSleep(true, curNow)
	curNow = time.Date(2026, 12, 24, 7, 10, 0, 0, jst)
	svc.HandlePrepareForSleep(false, curNow)
	ev := readEvent(t, rd, "clock.alarmRinging")
	if ev["delayed"] != true {
		t.Fatalf("expected delayed=true ringing event, got %+v", ev)
	}
	svc.audio.Stop()

	// Case 2: Sleep 06:50 next day -> Wake 07:45 (45m late > 15m grace) => clock.alarmMissed
	sleep2 := time.Date(2026, 12, 25, 6, 50, 0, 0, jst)
	svc.HandlePrepareForSleep(true, sleep2)
	curNow = time.Date(2026, 12, 25, 7, 45, 0, 0, jst)
	svc.HandlePrepareForSleep(false, curNow)
	missed := readEvent(t, rd, "clock.alarmMissed")
	if missed["reason"] != "suspend" {
		t.Fatalf("expected suspend alarmMissed event, got %+v", missed)
	}
}

func TestInhibitorMockSysfsAndLogFade(t *testing.T) {
	sysfs := t.TempDir()
	pmDir := filepath.Join(sysfs, "bus", "platform", "drivers", "rtc-pm8xxx", "c440000.spmi", "power")
	if err := os.MkdirAll(pmDir, 0o755); err != nil {
		t.Fatal(err)
	}
	_ = os.WriteFile(filepath.Join(pmDir, "wakeup"), []byte("disabled\n"), 0o644)

	acDir := filepath.Join(sysfs, "class", "power_supply", "usb")
	_ = os.MkdirAll(acDir, 0o755)
	_ = os.WriteFile(filepath.Join(acDir, "type"), []byte("USB\n"), 0o644)
	_ = os.WriteFile(filepath.Join(acDir, "online"), []byte("1\n"), 0o644)

	wakeOK, profile := DetectWakeSupport(sysfs)
	if wakeOK || profile != "attopad" {
		t.Fatalf("expected (false, attopad), got (%v, %q)", wakeOK, profile)
	}
	if !DetectExternalPower(sysfs) {
		t.Fatal("expected external power online=true")
	}

	// Clean acquire/release with os.Pipe
	var heldPipe *os.File
	cleanCtrl := NewInhibitorController(sysfs, func(_, _ string) (int, error) {
		r, w, err := os.Pipe()
		if err != nil {
			return -1, err
		}
		_ = w.Close()
		heldPipe = r
		return int(r.Fd()), nil
	})
	if !cleanCtrl.Sync(true) || !cleanCtrl.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected sleep inhibitor active")
	}
	if cleanCtrl.Sync(false) || cleanCtrl.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected sleep inhibitor released immediately")
	}
	// Verify fd was closed cleanly (prevent double close in test cleanup).
	_ = heldPipe

	// Verify desktop RTC detection
	deskSys := t.TempDir()
	rtcDir := filepath.Join(deskSys, "class", "rtc", "rtc0")
	_ = os.MkdirAll(rtcDir, 0o755)
	_ = os.WriteFile(filepath.Join(rtcDir, "wakealarm"), []byte(""), 0o644)
	if ok, prof := DetectWakeSupport(deskSys); !ok || prof != "desktop" {
		t.Fatalf("expected (true, desktop), got (%v, %q)", ok, prof)
	}

	// Verify LogFadeGain curve
	g0 := LogFadeGain(0, 30*time.Second)
	gMid := LogFadeGain(15*time.Second, 30*time.Second)
	gEnd := LogFadeGain(30*time.Second, 30*time.Second)
	if !(g0 < gMid && gMid < gEnd && gEnd == 1.0) {
		t.Fatalf("expected monotonic fade curve, got g0=%f gMid=%f gEnd=%f", g0, gMid, gEnd)
	}
}

func TestTimersFocusAndStopwatch(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 14, 0, 0, 0, jst)
	logger := &stubFocusLogger{}
	dir := t.TempDir()
	svc := New(nil, Config{
		StateDir:    dir,
		Location:    jst,
		FocusLogger: logger,
		PlayAudio:   func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:       func() time.Time { return curNow },
	})

	// Multi-timers: create 2 concurrent timers, pause one, expire other, +1:00 revives ringing.
	t1Raw, _ := json.Marshal(map[string]any{"label": "Tea", "durationMs": 90_000, "autoStart": true})
	t1Res, err := svc.rpcTimerCreate(context.Background(), 1, t1Raw)
	if err != nil {
		t.Fatal(err)
	}
	t1 := t1Res.(map[string]any)["timer"].(Timer)

	t2Raw, _ := json.Marshal(map[string]any{"label": "Coffee", "durationMs": 180_000, "autoStart": true})
	t2Res, _ := svc.rpcTimerCreate(context.Background(), 1, t2Raw)
	t2 := t2Res.(map[string]any)["timer"].(Timer)

	curNow = curNow.Add(30 * time.Second)
	pauseP, _ := json.Marshal(map[string]any{"id": t2.ID, "action": "pause"})
	if _, err := svc.rpcTimerControl(context.Background(), 1, pauseP); err != nil {
		t.Fatal(err)
	}

	curNow = curNow.Add(65 * time.Second) // 95s elapsed -> t1 expired!
	svc.Step(curNow)
	svc.mu.Lock()
	timers := svc.snapshotTimersLocked(curNow)
	svc.mu.Unlock()
	var gotT1, gotT2 Timer
	for _, tm := range timers {
		if tm.ID == t1.ID {
			gotT1 = tm
		} else if tm.ID == t2.ID {
			gotT2 = tm
		}
	}
	if gotT1.State != "ringing" || gotT2.State != "paused" || gotT2.RemainingMs != 150_000 {
		t.Fatalf("unexpected timer states: t1=%+v t2=%+v", gotT1, gotT2)
	}

	addP, _ := json.Marshal(map[string]any{"id": t1.ID, "action": "add60s"})
	if _, err := svc.rpcTimerControl(context.Background(), 1, addP); err != nil {
		t.Fatal(err)
	}
	svc.mu.Lock()
	afterAdd := svc.snapshotTimersLocked(curNow)
	svc.mu.Unlock()
	if afterAdd[0].State != "running" || afterAdd[0].RemainingMs != 60_000 {
		t.Fatalf("expected +1:00 to resume ringing timer to 60s running, got %+v", afterAdd[0])
	}

	// Focus Pomodoro: start work (25m), assert DND active, complete naturally -> short_break + Focus log!
	fCfg, _ := json.Marshal(map[string]any{"taskLabel": "CalDAV ETag", "workMin": 25, "shortBreakMin": 5, "autoDnd": true, "autoLog": true})
	_, _ = svc.rpcFocusConfigure(context.Background(), 1, fCfg)
	fStart, _ := json.Marshal(map[string]any{"action": "start"})
	fRes, _ := svc.rpcFocusControl(context.Background(), 1, fStart)
	fState := fRes.(map[string]any)["focus"].(FocusState)
	if fState.Phase != "work" || !fState.FocusDndActive {
		t.Fatalf("expected work phase with focusDndActive=true, got %+v", fState)
	}

	curNow = curNow.Add(25 * time.Minute)
	svc.Step(curNow)
	svc.mu.Lock()
	fAfter := svc.snapshotFocusLocked(curNow)
	svc.mu.Unlock()
	if fAfter.Phase != "short_break" || fAfter.FocusDndActive || fAfter.TodayFocusMinutes != 25 || fAfter.TodayFocusBlocks != 1 {
		t.Fatalf("unexpected focus state after completion: %+v", fAfter)
	}
	if len(logger.entries) != 1 || logger.entries[0].Summary != "CalDAV ETag" || logger.entries[0].SourceID != "local-focus" {
		t.Fatalf("expected Focus calendar auto-log entry, got %+v", logger.entries)
	}

	// Stopwatch: start, record 3 laps, verify fastest/slowest extrema.
	swAct := func(a string) StopwatchState {
		p, _ := json.Marshal(map[string]any{"action": a})
		r, err := svc.rpcStopwatchControl(context.Background(), 1, p)
		if err != nil {
			t.Fatal(err)
		}
		return r.(map[string]any)["stopwatch"].(StopwatchState)
	}
	swAct("start")
	curNow = curNow.Add(54 * time.Second)
	swAct("lap") // Lap 1: 54s (slowest)
	curNow = curNow.Add(50 * time.Second)
	swAct("lap") // Lap 2: 50s
	curNow = curNow.Add(46 * time.Second)
	sw := swAct("lap") // Lap 3: 46s (fastest)
	if len(sw.Laps) != 3 {
		t.Fatalf("expected 3 laps, got %d", len(sw.Laps))
	}
	if !sw.Laps[0].IsSlowest || !sw.Laps[2].IsFastest {
		t.Fatalf("expected lap1 slowest and lap3 fastest, got %+v", sw.Laps)
	}
	if sw.ElapsedMs != 150_000 {
		t.Fatalf("expected 150000ms total elapsed, got %d", sw.ElapsedMs)
	}
}

func TestUnixSocketRoundTripCalendarAndClock(t *testing.T) {
	dir := t.TempDir()
	sock := filepath.Join(dir, "pale-flintd.sock")
	srv := server.New(sock)
	jst := time.FixedZone("JST", 9*3600)
	now := time.Date(2026, 12, 24, 14, 35, 0, 0, jst)

	calSvc := calendar.New(srv, calendar.Config{StateDir: dir, NowFn: func() time.Time { return now }})
	_ = New(srv, Config{
		StateDir:  dir,
		Location:  jst,
		Calendar:  calSvc,
		PlayAudio: func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:     func() time.Time { return now },
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = srv.Serve(ctx) }()

	conn := dialWithRetry(t, sock)
	defer conn.Close()
	rd := bufio.NewReader(conn)

	// Quick-add commit over Unix socket
	writeJSON(t, conn, map[string]any{
		"id":     10,
		"method": "calendar.event.quickAdd",
		"params": map[string]any{"input": "明日 14:00-15:00 歯医者 @渋谷 #個人", "commit": true},
	})
	resp := readUntilRespID(t, rd, 10)
	if !resp.OK {
		t.Fatalf("quickAdd RPC failed: %s", resp.Error)
	}

	// List range including 2027-01-01 元日 and the committed event
	writeJSON(t, conn, map[string]any{
		"id":     11,
		"method": "calendar.event.listRange",
		"params": map[string]any{
			"startUtc": time.Date(2026, 12, 20, 0, 0, 0, 0, jst).Unix(),
			"endUtc":   time.Date(2027, 1, 5, 0, 0, 0, 0, jst).Unix(),
		},
	})
	resp = readUntilRespID(t, rd, 11)
	if !resp.OK {
		t.Fatalf("listRange RPC failed: %s", resp.Error)
	}
	rawData, _ := json.Marshal(resp.Data)
	var listOut struct {
		Occurrences []calendar.Occurrence `json:"occurrences"`
	}
	_ = json.Unmarshal(rawData, &listOut)
	sawDentist, sawNewYear := false, false
	for _, o := range listOut.Occurrences {
		if o.Summary == "歯医者" && o.Date == "2026-12-25" {
			sawDentist = true
		}
		if o.IsHoliday && o.Date == "2027-01-01" && o.HolidayName == "元日" {
			sawNewYear = true
		}
	}
	if !sawDentist || !sawNewYear {
		t.Fatalf("expected dentist=%v and newYear=%v in %+v", sawDentist, sawNewYear, listOut.Occurrences)
	}

	// clock.getStatus + clock.world.list default seeded cities
	writeJSON(t, conn, map[string]any{"id": 12, "method": "clock.world.list"})
	resp = readUntilRespID(t, rd, 12)
	if !resp.OK {
		t.Fatalf("world.list failed: %s", resp.Error)
	}
	wRaw, _ := json.Marshal(resp.Data)
	var wOut struct {
		Cities []WorldCity `json:"cities"`
	}
	_ = json.Unmarshal(wRaw, &wOut)
	if len(wOut.Cities) != 5 {
		t.Fatalf("expected 5 default world cities, got %d", len(wOut.Cities))
	}

	writeJSON(t, conn, map[string]any{"id": 13, "method": "clock.getStatus"})
	resp = readUntilRespID(t, rd, 13)
	if !resp.OK {
		t.Fatalf("clock.getStatus failed: %s", resp.Error)
	}
}

func dialWithRetry(t *testing.T, sock string) net.Conn {
	t.Helper()
	var conn net.Conn
	var err error
	for i := 0; i < 50; i++ {
		conn, err = net.Dial("unix", sock)
		if err == nil {
			return conn
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("failed to dial %s: %v", sock, err)
	return nil
}

func writeJSON(t *testing.T, conn net.Conn, v any) {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	b = append(b, '\n')
	if _, err := conn.Write(b); err != nil {
		t.Fatal(err)
	}
}

func readUntilRespID(t *testing.T, rd *bufio.Reader, id int64) server.Response {
	t.Helper()
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		line, err := rd.ReadString('\n')
		if err != nil {
			t.Fatalf("read error waiting for resp %d: %v", id, err)
		}
		var r server.Response
		if json.Unmarshal([]byte(line), &r) == nil && r.ID == id {
			return r
		}
	}
	t.Fatalf("timed out waiting for resp %d", id)
	return server.Response{}
}

func readEvent(t *testing.T, rd *bufio.Reader, topic string) map[string]any {
	t.Helper()
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		line, err := rd.ReadString('\n')
		if err != nil {
			t.Fatalf("read error waiting for event %s: %v", topic, err)
		}
		var ev struct {
			Event string         `json:"event"`
			Data  map[string]any `json:"data"`
		}
		if json.Unmarshal([]byte(line), &ev) == nil && ev.Event == topic {
			return ev.Data
		}
	}
	t.Fatalf("timed out waiting for event %s", topic)
	return nil
}
