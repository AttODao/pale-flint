// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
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

func shortSocketPath(t *testing.T, name string) string {
	t.Helper()
	dir, err := os.MkdirTemp("", "pf-")
	if err != nil {
		t.Fatalf("mkdir temp socket dir: %v", err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	return filepath.Join(dir, name)
}

func TestPrepareForSleepGraceAndMissedAlarm(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 6, 50, 0, 0, jst)

	dir := t.TempDir()
	sock := shortSocketPath(t, "test.sock")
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

	// Clean acquire/release with raw syscall.Pipe (no *os.File finalizer double-close).
	cleanCtrl := NewInhibitorController(sysfs, func(_, _ string) (int, error) {
		var fds [2]int
		if err := syscall.Pipe(fds[:]); err != nil {
			return -1, err
		}
		_ = syscall.Close(fds[1])
		return fds[0], nil
	})
	if !cleanCtrl.Sync(true) || !cleanCtrl.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected sleep inhibitor active")
	}
	if cleanCtrl.Sync(false) || cleanCtrl.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected sleep inhibitor released immediately")
	}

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
	timers := svc.snapshotTimersLocked(curNow, svc.bootNowFor(curNow))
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
	afterAdd := svc.snapshotTimersLocked(curNow, svc.bootNowFor(curNow))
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
	fAfter := svc.snapshotFocusLocked(curNow, svc.bootNowFor(curNow))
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
	sock := shortSocketPath(t, "pale-flintd.sock")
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

// ==================== Wave F1 Regression Tests ====================

func TestAudioSoundResolutionFadePerStreamAndTimeout(t *testing.T) {
	baseDir := t.TempDir()
	soundDir := filepath.Join(baseDir, "sounds")
	if err := os.MkdirAll(soundDir, 0o755); err != nil {
		t.Fatal(err)
	}
	pulse := filepath.Join(soundDir, "mineral-pulse.wav")
	chime := filepath.Join(soundDir, "mineral-chime.wav")
	timerWav := filepath.Join(soundDir, "timer-done.wav")
	notifyWav := filepath.Join(baseDir, "notify-chime.wav")
	for _, f := range []string{pulse, chime, timerWav, notifyWav} {
		if err := os.WriteFile(f, []byte("RIFFmock"), 0o644); err != nil {
			t.Fatal(err)
		}
	}

	if got := ResolveSoundFile(soundDir, "mineral-chime"); got != chime {
		t.Fatalf("expected %s, got %s", chime, got)
	}
	if got := ResolveSoundFile(soundDir, "timer-done"); got != timerWav {
		t.Fatalf("expected %s, got %s", timerWav, got)
	}
	if got := ResolveSoundFile(soundDir, "nonexistent"); got != pulse {
		t.Fatalf("expected fallback to mineral-pulse.wav (%s), got %s", pulse, got)
	}
	if got := ResolveSoundFile(soundDir, "../notify-chime"); got != pulse {
		t.Fatalf("expected path traversal blocked and fallback to mineral-pulse.wav, got %s", got)
	}
	// Remove mineral-pulse.wav -> falls back to parent notify-chime.wav
	_ = os.Remove(pulse)
	if got := ResolveSoundFile(soundDir, "missing"); got != notifyWav {
		t.Fatalf("expected fallback to parent notify-chime.wav (%s), got %s", notifyWav, got)
	}
	// Restore pulse for playback test.
	_ = os.WriteFile(pulse, []byte("RIFFmock"), 0o644)

	// Verify pw-play args include --volume and --media-role=Alarm.
	args := buildPWPlayArgs(false, chime, LogFadeGain(0, 30*time.Second))
	if len(args) != 3 || args[0] != "--volume=0.05" || args[1] != "--media-role=Alarm" || args[2] != chime {
		t.Fatalf("unexpected pw-play args: %v", args)
	}

	// Verify direct pw-play execution with fade gain progression via fake pw-play in PATH.
	binDir := t.TempDir()
	logFile := filepath.Join(binDir, "pw-play.log")
	fakePW := filepath.Join(binDir, "pw-play")
	script := "#!/bin/sh\necho \"$*\" >> '" + logFile + "'\nsleep 0.25\n"
	if err := os.WriteFile(fakePW, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", binDir+":"+os.Getenv("PATH"))

	pctx, pcancel := context.WithCancel(context.Background())
	go defaultPipeWirePlayerWithDir(pctx, soundDir, "mineral-chime", 1)
	time.Sleep(1100 * time.Millisecond)
	pcancel()
	time.Sleep(100 * time.Millisecond)

	logBytes, err := os.ReadFile(logFile)
	if err != nil {
		t.Fatalf("expected fake pw-play to be invoked: %v", err)
	}
	lines := strings.Split(strings.TrimSpace(string(logBytes)), "\n")
	if len(lines) < 2 {
		t.Fatalf("expected >= 2 pw-play fade steps, got %d: %q", len(lines), string(logBytes))
	}
	if !strings.Contains(lines[0], "--media-role=Alarm") || !strings.Contains(lines[0], chime) {
		t.Fatalf("expected Alarm role and mineral-chime.wav in %q", lines[0])
	}
	var gFirst, gLast float64
	_, _ = fmt.Sscanf(lines[0], "--volume=%f", &gFirst)
	_, _ = fmt.Sscanf(lines[len(lines)-1], "--volume=%f", &gLast)
	if !(gLast > gFirst) {
		t.Fatalf("expected increasing fade gain, got first=%f last=%f lines=%v", gFirst, gLast, lines)
	}

	// M14: Per-stream cancellation — stopping alarm stream does not stop timer stream.
	var mu sync.Mutex
	cancelled := map[string]bool{}
	ap := NewAudioPlayer(func(ctx context.Context, soundID string, _ int) {
		<-ctx.Done()
		mu.Lock()
		cancelled[soundID] = true
		mu.Unlock()
	})
	ap.StartStream("alarm:alm_1", "alarm-snd", 0)
	ap.StartStream("timer:tmr_1", "timer-snd", 0)
	time.Sleep(20 * time.Millisecond)
	ap.StopStream("alarm:alm_1")
	time.Sleep(30 * time.Millisecond)
	mu.Lock()
	almCancelled, tmrCancelled := cancelled["alarm-snd"], cancelled["timer-snd"]
	mu.Unlock()
	if !almCancelled || tmrCancelled {
		t.Fatalf("expected only alarm stream cancelled (alm=%v tmr=%v)", almCancelled, tmrCancelled)
	}
	ap.StopStream("timer:tmr_1")

	// H10: Auto-stop unbounded ringing after MaxRingDuration emitting clock.alarmMissed{reason:"timeout"}.
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 6, 59, 0, 0, jst)
	dir := t.TempDir()
	sock := shortSocketPath(t, "timeout.sock")
	srv := server.New(sock)
	svc := New(srv, Config{
		StateDir:        dir,
		Location:        jst,
		MaxRingDuration: 2 * time.Minute,
		PlayAudio:       func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:           func() time.Time { return curNow },
	})
	sctx, scancel := context.WithCancel(context.Background())
	defer scancel()
	go func() { _ = srv.Serve(sctx) }()
	conn := dialWithRetry(t, sock)
	defer conn.Close()
	rd := bufio.NewReader(conn)
	writeJSON(t, conn, map[string]any{"id": 1, "method": "subscribe", "params": map[string]any{"topics": []string{"clock.alarmRinging", "clock.alarmMissed"}}})
	readUntilRespID(t, rd, 1)

	almRaw, _ := json.Marshal(Alarm{Enabled: true, Hour: 7, Minute: 0, DaysBitmask: 0, Label: "OneShot Timeout"})
	_, err = svc.rpcAlarmUpsert(sctx, 1, almRaw)
	if err != nil {
		t.Fatal(err)
	}
	curNow = time.Date(2026, 12, 24, 7, 0, 0, 0, jst)
	svc.Step(curNow)
	_ = readEvent(t, rd, "clock.alarmRinging")

	// Advance past MaxRingDuration (2m) -> timeout emits clock.alarmMissed{reason:"timeout"} and disables one-shot.
	curNow = curNow.Add(2 * time.Minute)
	svc.Step(curNow)
	missed := readEvent(t, rd, "clock.alarmMissed")
	if missed["reason"] != "timeout" {
		t.Fatalf("expected timeout reason, got %+v", missed)
	}
	svc.mu.Lock()
	if svc.ringingAlarmID != "" || svc.state.Alarms[0].Enabled {
		t.Fatalf("expected ringing cleared and one-shot disabled after timeout: ringing=%q alm=%+v", svc.ringingAlarmID, svc.state.Alarms[0])
	}
	svc.mu.Unlock()
}

func TestOneTimeAlarmSnoozeEmptyRespondAndDisableWhileRinging(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 7, 0, 0, 0, jst)
	dir := t.TempDir()
	svc := New(nil, Config{
		StateDir:  dir,
		Location:  jst,
		PlayAudio: func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:     func() time.Time { return curNow },
	})

	// Create one-time alarm for 07:00.
	almP, _ := json.Marshal(Alarm{ID: "alm_once", Enabled: true, Hour: 7, Minute: 0, DaysBitmask: 0, SnoozeMin: 9, Label: "Flight"})
	if _, err := svc.rpcAlarmUpsert(context.Background(), 1, almP); err != nil {
		t.Fatal(err)
	}
	// Also create a ringing timer to verify alarm dismiss never stops timer audio (M14).
	svc.audio.StartStream("timer:tmr_keep", "timer-done", 0)

	// Start ringing: one-time alarm must stay Enabled!
	svc.Step(curNow)
	svc.mu.Lock()
	if svc.ringingAlarmID != "alm_once" || !svc.state.Alarms[0].Enabled {
		t.Fatalf("one-time alarm should remain enabled while ringing: ringing=%q alm=%+v", svc.ringingAlarmID, svc.state.Alarms[0])
	}
	svc.mu.Unlock()

	// Snooze with empty id targets ringingAlarmID (M14).
	snzP, _ := json.Marshal(map[string]any{"id": "", "action": "snooze"})
	if _, err := svc.rpcAlarmRespond(context.Background(), 1, snzP); err != nil {
		t.Fatal(err)
	}
	// Timer stream must still be active!
	if streams := svc.audio.ActiveStreams(); len(streams) != 1 || streams[0] != "timer:tmr_keep" {
		t.Fatalf("expected timer stream unaffected by alarm snooze, got %v", streams)
	}

	// Verify ComputeNextOccurrence honors SnoozedUntilUtc even when Enabled=false (C2).
	svc.mu.Lock()
	almCopy := svc.state.Alarms[0]
	almCopy.Enabled = false
	svc.state.Alarms[0] = almCopy
	svc.mu.Unlock()
	if next, _, _, ok := ComputeNextOccurrence(almCopy, curNow, jst, nil); !ok || next.UTC().Unix() != almCopy.SnoozedUntilUtc {
		t.Fatalf("expected snooze occurrence even with Enabled=false, got next=%v ok=%v", next, ok)
	}

	// Advance 9 minutes -> snoozed alarm rings even though Enabled=false!
	curNow = curNow.Add(9 * time.Minute)
	svc.Step(curNow)
	svc.mu.Lock()
	if svc.ringingAlarmID != "alm_once" {
		t.Fatalf("expected snoozed alarm to ring even with Enabled=false, ringing=%q", svc.ringingAlarmID)
	}
	svc.mu.Unlock()

	// Dismiss with empty id clears ringing, disables one-time alarm, and still leaves timer audio running!
	disP, _ := json.Marshal(map[string]any{"id": "", "action": "dismiss"})
	if _, err := svc.rpcAlarmRespond(context.Background(), 1, disP); err != nil {
		t.Fatal(err)
	}
	svc.mu.Lock()
	if svc.ringingAlarmID != "" || svc.state.Alarms[0].Enabled {
		t.Fatalf("expected dismissed one-time alarm cleared and disabled: ringing=%q alm=%+v", svc.ringingAlarmID, svc.state.Alarms[0])
	}
	svc.mu.Unlock()
	if streams := svc.audio.ActiveStreams(); len(streams) != 1 || streams[0] != "timer:tmr_keep" {
		t.Fatalf("expected timer stream unaffected by alarm dismiss, got %v", streams)
	}
	svc.audio.StopStream("timer:tmr_keep")

	// Disabling an alarm via clock.alarm.upsert while ringing stops its audio and clears ringing state (M14).
	curNow = time.Date(2026, 12, 24, 8, 0, 0, 0, jst)
	alm2, _ := json.Marshal(Alarm{ID: "alm_rec", Enabled: true, Hour: 8, Minute: 0, DaysBitmask: 0x7f, Label: "Daily"})
	if _, err := svc.rpcAlarmUpsert(context.Background(), 1, alm2); err != nil {
		t.Fatal(err)
	}
	svc.Step(curNow)
	svc.mu.Lock()
	if svc.ringingAlarmID != "alm_rec" {
		t.Fatalf("expected alm_rec ringing, got %q", svc.ringingAlarmID)
	}
	svc.mu.Unlock()
	time.Sleep(15 * time.Millisecond)
	alm2Off, _ := json.Marshal(Alarm{ID: "alm_rec", Enabled: false, Hour: 8, Minute: 0, DaysBitmask: 0x7f, Label: "Daily"})
	if _, err := svc.rpcAlarmUpsert(context.Background(), 1, alm2Off); err != nil {
		t.Fatal(err)
	}
	svc.mu.Lock()
	if svc.ringingAlarmID != "" {
		t.Fatalf("expected ringing cleared when disabled via upsert, got %q", svc.ringingAlarmID)
	}
	svc.mu.Unlock()
	if streams := svc.audio.ActiveStreams(); len(streams) != 0 {
		t.Fatalf("expected alarm audio stopped on disable via upsert, got %v", streams)
	}
}

func TestSuspendSafeBootTimeStartupRestoreAndSnoozeGrace(t *testing.T) {
	jst := time.FixedZone("JST", 9*3600)
	curNow := time.Date(2026, 12, 24, 10, 0, 0, 0, jst)
	curBoot := 100 * time.Second
	dir := t.TempDir()

	// 1. CLOCK_BOOTTIME advances across simulated suspend for Timer, Focus, and Stopwatch.
	svc := New(nil, Config{
		StateDir:   dir,
		Location:   jst,
		PlayAudio:  func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:      func() time.Time { return curNow },
		BootTimeFn: func() time.Duration { return curBoot },
	})
	tRaw, _ := json.Marshal(map[string]any{"label": "Boil", "durationMs": 60_000, "autoStart": true})
	tRes, _ := svc.rpcTimerCreate(context.Background(), 1, tRaw)
	tmr := tRes.(map[string]any)["timer"].(Timer)
	_, _ = svc.rpcStopwatchControl(context.Background(), 1, json.RawMessage(`{"action":"start"}`))
	_, _ = svc.rpcFocusControl(context.Background(), 1, json.RawMessage(`{"action":"start"}`))

	// Simulate 45s suspend where CLOCK_BOOTTIME jumps even without wall NowFn advancing yet.
	curBoot += 45 * time.Second
	svc.mu.Lock()
	tSnap := svc.snapshotTimersLocked(curNow, curBoot)
	swSnap := svc.snapshotStopwatchLocked(curBoot)
	fSnap := svc.snapshotFocusLocked(curNow, curBoot)
	svc.mu.Unlock()
	if tSnap[0].RemainingMs != 15_000 {
		t.Fatalf("expected 15000ms timer remaining after boot jump, got %d", tSnap[0].RemainingMs)
	}
	if swSnap.ElapsedMs != 45_000 {
		t.Fatalf("expected 45000ms stopwatch elapsed after boot jump, got %d", swSnap.ElapsedMs)
	}
	if fSnap.RemainingMs != (25*60-45)*1000 {
		t.Fatalf("expected focus remaining reduced by 45s, got %d", fSnap.RemainingMs)
	}

	// Expire timer via boot jump, then verify M13: start from ringing stops audio before restarting.
	curBoot += 20 * time.Second
	svc.Step(curNow)
	time.Sleep(15 * time.Millisecond)
	svc.mu.Lock()
	if svc.state.Timers[0].State != "ringing" {
		t.Fatalf("expected ringing timer, got %s", svc.state.Timers[0].State)
	}
	svc.mu.Unlock()
	startP, _ := json.Marshal(map[string]any{"id": tmr.ID, "action": "start"})
	res, err := svc.rpcTimerControl(context.Background(), 1, startP)
	if err != nil {
		t.Fatal(err)
	}
	restarted := res.(map[string]any)["timer"].(Timer)
	if restarted.State != "running" || restarted.RemainingMs != 60_000 {
		t.Fatalf("expected restarted timer running with 60000ms, got %+v", restarted)
	}
	if streams := svc.audio.ActiveStreams(); len(streams) != 0 {
		t.Fatalf("expected ringing timer audio stopped on start (M13), got %v", streams)
	}

	// 2. Startup restore keeps future running timer running and marks overdue timer ringing immediately.
	rDir := t.TempDir()
	now2 := time.Date(2026, 12, 24, 12, 0, 0, 0, jst)
	statePath := filepath.Join(rDir, "clock-calendar", "clock-state.json")
	_ = os.MkdirAll(filepath.Dir(statePath), 0o700)
	saved := persistedState{
		ChargingWakeLockEnabled: true,
		Timers: []Timer{
			{ID: "tmr_future", Label: "Future", DurationMs: 60_000, RemainingMs: 55_000, EndsWallMs: now2.Add(30 * time.Second).UTC().UnixMilli(), State: "running"},
			{ID: "tmr_overdue", Label: "Overdue", DurationMs: 60_000, RemainingMs: 10_000, EndsWallMs: now2.Add(-5 * time.Second).UTC().UnixMilli(), State: "running"},
		},
		NextSeq: 2,
	}
	b, _ := json.Marshal(saved)
	_ = os.WriteFile(statePath, b, 0o600)
	svc2 := New(nil, Config{
		StateDir:  rDir,
		Location:  jst,
		PlayAudio: func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:     func() time.Time { return now2 },
	})
	svc2.mu.Lock()
	var gotFuture, gotOverdue Timer
	for _, tm := range svc2.snapshotTimersLocked(now2, svc2.bootNowFor(now2)) {
		if tm.ID == "tmr_future" {
			gotFuture = tm
		} else if tm.ID == "tmr_overdue" {
			gotOverdue = tm
		}
	}
	svc2.mu.Unlock()
	if gotFuture.State != "running" || gotFuture.RemainingMs != 30_000 {
		t.Fatalf("expected future timer restored running at 30000ms, got %+v", gotFuture)
	}
	if gotOverdue.State != "ringing" || gotOverdue.RemainingMs != 0 {
		t.Fatalf("expected overdue timer restored ringing immediately, got %+v", gotOverdue)
	}

	// 3. Wall-clock jump (> 2s) in Step() reconciles snoozed alarms with 15m grace window (M9) & prunes 48h keys.
	jDir := t.TempDir()
	jSock := shortSocketPath(t, "jump.sock")
	jSrv := server.New(jSock)
	jNow := time.Date(2026, 12, 24, 6, 50, 0, 0, jst)
	jSvc := New(jSrv, Config{
		StateDir:  jDir,
		Location:  jst,
		PlayAudio: func(ctx context.Context, _ string, _ int) { <-ctx.Done() },
		NowFn:     func() time.Time { return jNow },
	})
	jCtx, jCancel := context.WithCancel(context.Background())
	defer jCancel()
	go func() { _ = jSrv.Serve(jCtx) }()
	conn := dialWithRetry(t, jSock)
	defer conn.Close()
	rd := bufio.NewReader(conn)
	writeJSON(t, conn, map[string]any{"id": 1, "method": "subscribe", "params": map[string]any{"topics": []string{"clock.alarmRinging", "clock.alarmMissed"}}})
	readUntilRespID(t, rd, 1)

	snzDue := jNow.Add(10 * time.Minute).UTC().Unix() // 07:00
	almSnz, _ := json.Marshal(Alarm{ID: "alm_snz", Enabled: false, Hour: 6, Minute: 40, DaysBitmask: 0, SnoozedUntilUtc: snzDue, Label: "Snooze"})
	_, _ = jSvc.rpcAlarmUpsert(jCtx, 1, almSnz)
	jSvc.mu.Lock()
	jSvc.firedAlarmKeys["old|key"] = jNow.Add(-49 * time.Hour)
	jSvc.mu.Unlock()

	jSvc.Step(jNow) // establish lastStepWall = 06:50
	// Jump 35m to 07:25 (25m past 07:00 snooze -> > 15m grace -> missed!).
	jNow = time.Date(2026, 12, 24, 7, 25, 0, 0, jst)
	jSvc.Step(jNow)
	ev := readEvent(t, rd, "clock.alarmMissed")
	if ev["id"] != "alm_snz" || ev["reason"] != "suspend" {
		t.Fatalf("expected missed snooze after wall jump, got %+v", ev)
	}
	jSvc.mu.Lock()
	if _, stillThere := jSvc.firedAlarmKeys["old|key"]; stillThere {
		t.Fatal("expected firedAlarmKeys entry older than 48h to be pruned")
	}
	jSvc.mu.Unlock()
}

func TestInhibitorTimerHoldBackoffCacheAndLidSwitchLock(t *testing.T) {
	if inhibitorLogindLocks != "sleep:handle-lid-switch" {
		t.Fatalf("expected sleep:handle-lid-switch lock, got %q", inhibitorLogindLocks)
	}

	sysfs := t.TempDir()
	acDir := filepath.Join(sysfs, "class", "power_supply", "usb")
	_ = os.MkdirAll(acDir, 0o755)
	_ = os.WriteFile(filepath.Join(acDir, "type"), []byte("USB\n"), 0o644)
	_ = os.WriteFile(filepath.Join(acDir, "online"), []byte("1\n"), 0o644)

	curNow := time.Date(2026, 12, 24, 10, 0, 0, 0, time.UTC)
	var acquireCalls atomic.Int32
	failAcquire := true
	ctrl := NewInhibitorController(sysfs, func(_, _ string) (int, error) {
		acquireCalls.Add(1)
		if failAcquire {
			return -1, os.ErrPermission
		}
		var fds [2]int
		if err := syscall.Pipe(fds[:]); err != nil {
			return -1, err
		}
		_ = syscall.Close(fds[1])
		return fds[0], nil
	})
	ctrl.SetNowFn(func() time.Time { return curNow })

	// Retry backoff: 5s -> 15s -> 30s (M10).
	if ctrl.Sync(true) || acquireCalls.Load() != 1 {
		t.Fatalf("expected 1st attempt fail, calls=%d", acquireCalls.Load())
	}
	curNow = curNow.Add(4 * time.Second)
	if ctrl.Sync(true) || acquireCalls.Load() != 1 {
		t.Fatalf("expected backoff to block retry at +4s, calls=%d", acquireCalls.Load())
	}
	curNow = curNow.Add(1 * time.Second) // +5s
	if ctrl.Sync(true) || acquireCalls.Load() != 2 {
		t.Fatalf("expected 2nd attempt at +5s, calls=%d", acquireCalls.Load())
	}
	curNow = curNow.Add(14 * time.Second)
	if ctrl.Sync(true) || acquireCalls.Load() != 2 {
		t.Fatalf("expected backoff to block retry at +14s, calls=%d", acquireCalls.Load())
	}
	curNow = curNow.Add(1 * time.Second) // +15s
	if ctrl.Sync(true) || acquireCalls.Load() != 3 {
		t.Fatalf("expected 3rd attempt at +15s, calls=%d", acquireCalls.Load())
	}
	curNow = curNow.Add(29 * time.Second)
	if ctrl.Sync(true) || acquireCalls.Load() != 3 {
		t.Fatalf("expected backoff to block retry at +29s, calls=%d", acquireCalls.Load())
	}
	failAcquire = false
	curNow = curNow.Add(1 * time.Second) // +30s
	if !ctrl.Sync(true) || acquireCalls.Load() != 4 {
		t.Fatalf("expected 4th attempt succeed at +30s, calls=%d", acquireCalls.Load())
	}
	ctrl.Close()

	// Sysfs capability caching for 1s (M10).
	if !ctrl.Capabilities(true).OnExternalPower {
		t.Fatal("expected initial online=true")
	}
	_ = os.WriteFile(filepath.Join(acDir, "online"), []byte("0\n"), 0o644)
	curNow = curNow.Add(500 * time.Millisecond)
	if !ctrl.Capabilities(true).OnExternalPower {
		t.Fatal("expected cached online=true within 1s TTL")
	}
	curNow = curNow.Add(600 * time.Millisecond) // > 1s
	if ctrl.Capabilities(true).OnExternalPower {
		t.Fatal("expected cache refresh online=false after 1s TTL")
	}

	// Running timer alone holds charging sleep inhibitor (H1/H2).
	_ = os.WriteFile(filepath.Join(acDir, "online"), []byte("1\n"), 0o644)
	dir := t.TempDir()
	svcNow := time.Date(2026, 12, 24, 15, 0, 0, 0, time.UTC)
	svc := New(nil, Config{
		StateDir:  dir,
		SysfsRoot: sysfs,
		NowFn:     func() time.Time { return svcNow },
		AcquireInhib: func(_, _ string) (int, error) {
			var fds [2]int
			if err := syscall.Pipe(fds[:]); err != nil {
				return -1, err
			}
			_ = syscall.Close(fds[1])
			return fds[0], nil
		},
	})
	defer svc.inhibitor.Close()
	tRaw, _ := json.Marshal(map[string]any{"label": "Tea", "durationMs": 60_000, "autoStart": true})
	tRes, _ := svc.rpcTimerCreate(context.Background(), 1, tRaw)
	tmr := tRes.(map[string]any)["timer"].(Timer)
	if !svc.inhibitor.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected running timer on external power to hold sleep inhibitor")
	}
	pauseP, _ := json.Marshal(map[string]any{"id": tmr.ID, "action": "pause"})
	_, _ = svc.rpcTimerControl(context.Background(), 1, pauseP)
	if svc.inhibitor.Capabilities(true).SleepInhibitorActive {
		t.Fatal("expected inhibitor released when timer paused with no alarm/standby")
	}
}

func TestWorldClockDSTOffsetsAndLocalTz(t *testing.T) {
	summer := time.Date(2026, 7, 15, 12, 0, 0, 0, time.UTC)
	winter := time.Date(2026, 1, 15, 12, 0, 0, 0, time.UTC)
	curNow := summer
	london, err := time.LoadLocation("Europe/London")
	if err != nil {
		t.Skipf("tzdata unavailable: %v", err)
	}
	svc := New(nil, Config{
		StateDir: t.TempDir(),
		Location: london,
		NowFn:    func() time.Time { return curNow },
	})

	checkOffsets := func(want map[string]struct {
		off int
		dst bool
	}) {
		res, err := svc.rpcWorldList(context.Background(), 1, nil)
		if err != nil {
			t.Fatal(err)
		}
		cities := res.(map[string]any)["cities"].([]WorldCity)
		for _, c := range cities {
			exp, ok := want[c.TZID]
			if !ok {
				continue
			}
			if c.OffsetMin != exp.off || c.IsDst != exp.dst || c.TzAbbr == "" {
				t.Errorf("%s at %s: got (off=%d abbr=%q dst=%v), want (off=%d dst=%v)",
					c.TZID, curNow.Format("2006-01-02"), c.OffsetMin, c.TzAbbr, c.IsDst, exp.off, exp.dst)
			}
		}
	}

	checkOffsets(map[string]struct {
		off int
		dst bool
	}{
		"Asia/Tokyo":          {540, false},
		"Etc/UTC":             {0, false},
		"Europe/London":       {60, true},
		"America/New_York":    {-240, true},
		"America/Los_Angeles": {-420, true},
	})
	stRes, _ := svc.rpcGetStatus(context.Background(), 1, nil)
	snap := stRes.(StatusSnapshot)
	if snap.LocalTz != "Europe/London" || snap.LocalOffsetMin != 60 || len(snap.WorldCities) != 5 {
		t.Fatalf("unexpected status snapshot tz fields: localTz=%q offset=%d cities=%d", snap.LocalTz, snap.LocalOffsetMin, len(snap.WorldCities))
	}

	curNow = winter
	checkOffsets(map[string]struct {
		off int
		dst bool
	}{
		"Asia/Tokyo":          {540, false},
		"Etc/UTC":             {0, false},
		"Europe/London":       {0, false},
		"America/New_York":    {-300, false},
		"America/Los_Angeles": {-480, false},
	})

	// M1: Default location is time.Local.
	if defaultLocation() != time.Local {
		t.Fatalf("expected defaultLocation() == time.Local, got %v", defaultLocation())
	}

	// M1/M2: JP holiday check runs in Asia/Tokyo even when alarm loc is UTC!
	// 2026-12-31 20:00 UTC is 2027-01-01 05:00 JST (元日).
	almUTC := Alarm{ID: "alm_utc", Enabled: true, Hour: 20, Minute: 0, DaysBitmask: 0x7f, SkipJpHolidays: true}
	next, skDate, skName, ok := ComputeNextOccurrence(almUTC, time.Date(2026, 12, 31, 10, 0, 0, 0, time.UTC), time.UTC, nil)
	if !ok || skDate != "2027-01-01" || skName != "元日" || next.Format("2006-01-02 15:04") != "2027-01-01 20:00" {
		t.Fatalf("expected 2026-12-31 20:00 UTC (2027-01-01 JST) skipped as 元日, got next=%v skDate=%q skName=%q ok=%v", next, skDate, skName, ok)
	}
}
