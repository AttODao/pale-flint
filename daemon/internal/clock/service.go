// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"github.com/godbus/dbus/v5"
)

// Config configures the clock daemon service.
type Config struct {
	StateDir     string
	SysfsRoot    string
	Location     *time.Location
	Calendar     HolidayChecker
	FocusLogger  FocusLogger
	AcquireInhib func(who, why string) (int, error)
	PlayAudio    PlayerFunc
	NowFn        func() time.Time
}

type persistedState struct {
	ChargingWakeLockEnabled bool        `json:"chargingWakeLockEnabled"`
	WorldCities             []WorldCity `json:"worldCities"`
	Alarms                  []Alarm     `json:"alarms"`
	Timers                  []Timer     `json:"timers"`
	Focus                   FocusState  `json:"focus"`
	StandByActive           bool           `json:"standByActive"`
	NightDim                bool           `json:"nightDim"`
	NextSeq                 int64          `json:"nextSeq"`
	Stopwatch               StopwatchState `json:"-"`
}

// Service owns alarms, timers, Focus Pomodoro sessions, stopwatch, world cities, audio, and wake-lock policy.
type Service struct {
	srv         *server.Server
	statePath   string
	loc         *time.Location
	holidays    HolidayChecker
	focusLogger FocusLogger
	inhibitor   *InhibitorController
	audio       *AudioPlayer
	nowFn       func() time.Time

	mu             sync.Mutex
	state          persistedState
	seq            int64
	ringingAlarmID string
	ringingLabel   string
	firedAlarmKeys map[string]bool
	sleepStart     time.Time
	lastTickEmit   time.Time
}

func defaultLocation() *time.Location {
	if loc, err := time.LoadLocation("Asia/Tokyo"); err == nil {
		return loc
	}
	return time.FixedZone("JST", 9*3600)
}

func defaultWorldCities() []WorldCity {
	return []WorldCity{
		{ID: "city_tokyo", TZID: "Asia/Tokyo", LabelJa: "東京", LabelEn: "Tokyo", SortOrder: 0},
		{ID: "city_utc", TZID: "Etc/UTC", LabelJa: "協定世界時", LabelEn: "UTC", SortOrder: 1},
		{ID: "city_london", TZID: "Europe/London", LabelJa: "ロンドン", LabelEn: "London", SortOrder: 2},
		{ID: "city_newyork", TZID: "America/New_York", LabelJa: "ニューヨーク", LabelEn: "New York", SortOrder: 3},
		{ID: "city_losangeles", TZID: "America/Los_Angeles", LabelJa: "サンフランシスコ", LabelEn: "San Francisco", SortOrder: 4},
	}
}

// New creates a clock Service and registers all clock.* RPC handlers on srv.
func New(srv *server.Server, cfg Config) *Service {
	nowFn := cfg.NowFn
	if nowFn == nil {
		nowFn = time.Now
	}
	loc := cfg.Location
	if loc == nil {
		loc = defaultLocation()
	}
	focusLogger := cfg.FocusLogger
	if focusLogger == nil {
		if fl, ok := cfg.Calendar.(FocusLogger); ok {
			focusLogger = fl
		}
	}
	s := &Service{
		srv:            srv,
		statePath:      filepath.Join(cfg.StateDir, "clock-calendar", "clock-state.json"),
		loc:            loc,
		holidays:       cfg.Calendar,
		focusLogger:    focusLogger,
		inhibitor:      NewInhibitorController(cfg.SysfsRoot, cfg.AcquireInhib),
		audio:          NewAudioPlayer(cfg.PlayAudio),
		nowFn:          nowFn,
		firedAlarmKeys: make(map[string]bool),
	}
	s.loadStateLocked(nowFn())
	if srv != nil {
		s.registerRPCs()
	}
	return s
}

func (s *Service) loadStateLocked(now time.Time) {
	s.state = persistedState{
		ChargingWakeLockEnabled: true,
		WorldCities:             defaultWorldCities(),
		Alarms:                  []Alarm{},
		Timers:                  []Timer{},
		Focus: FocusState{
			Phase:           "idle",
			WorkMin:         25,
			ShortBreakMin:   5,
			LongBreakMin:    15,
			CycleIndex:      1,
			CycleTarget:     4,
			AutoDnd:         true,
			AutoLog:         true,
			AutoLogSourceID: "local-focus",
		},
	}
	s.state.Stopwatch.Laps = []StopwatchLap{}

	if data, err := os.ReadFile(s.statePath); err == nil {
		var loaded persistedState
		if json.Unmarshal(data, &loaded) == nil {
			s.state.ChargingWakeLockEnabled = loaded.ChargingWakeLockEnabled
			if len(loaded.WorldCities) > 0 {
				s.state.WorldCities = loaded.WorldCities
			}
			if loaded.Alarms != nil {
				s.state.Alarms = loaded.Alarms
			}
			if loaded.Timers != nil {
				s.state.Timers = loaded.Timers
				// Restore running timers safely as paused if daemon restarted without monotonic anchor.
				for i := range s.state.Timers {
					if s.state.Timers[i].State == "running" {
						s.state.Timers[i].State = "paused"
						s.state.Timers[i].EndsWallMs = 0
					}
				}
			}
			if loaded.Focus.WorkMin > 0 {
				s.state.Focus = loaded.Focus
				if s.state.Focus.Phase != "idle" {
					s.state.Focus.Paused = true
					s.state.Focus.EndsWallMs = 0
				}
			}
			s.state.StandByActive = loaded.StandByActive
			s.state.NightDim = loaded.NightDim
			s.seq = loaded.NextSeq
		}
	}
	s.ensureFocusDefaultsLocked(now)
}

func (s *Service) saveStateLocked() error {
	s.state.NextSeq = s.seq
	return remote.AtomicWriteJSON(s.statePath, s.state)
}

func (s *Service) registerRPCs() {
	s.srv.RegisterMethod("clock.getStatus", s.rpcGetStatus)
	s.srv.RegisterMethod("clock.setChargingWakeLock", s.rpcSetChargingWakeLock)
	s.srv.RegisterMethod("clock.standby.setActive", s.rpcStandBySetActive)

	s.srv.RegisterMethod("clock.world.list", s.rpcWorldList)
	s.srv.RegisterMethod("clock.world.upsert", s.rpcWorldUpsert)
	s.srv.RegisterMethod("clock.world.delete", s.rpcWorldDelete)
	s.srv.RegisterMethod("clock.world.reorder", s.rpcWorldReorder)

	s.srv.RegisterMethod("clock.alarm.list", s.rpcAlarmList)
	s.srv.RegisterMethod("clock.alarm.upsert", s.rpcAlarmUpsert)
	s.srv.RegisterMethod("clock.alarm.delete", s.rpcAlarmDelete)
	s.srv.RegisterMethod("clock.alarm.skipNext", s.rpcAlarmSkipNext)
	s.srv.RegisterMethod("clock.alarm.respond", s.rpcAlarmRespond)

	s.srv.RegisterMethod("clock.timer.create", s.rpcTimerCreate)
	s.srv.RegisterMethod("clock.timer.control", s.rpcTimerControl)
	s.srv.RegisterMethod("clock.timer.delete", s.rpcTimerDelete)

	s.srv.RegisterMethod("clock.focus.configure", s.rpcFocusConfigure)
	s.srv.RegisterMethod("clock.focus.control", s.rpcFocusControl)

	s.srv.RegisterMethod("clock.stopwatch.control", s.rpcStopwatchControl)
}

func (s *Service) evaluateInhibitorLocked(now time.Time) bool {
	caps := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled)
	alarmWithin14h := false
	if next := pickNextAlarmSummary(s.state.Alarms, s.ringingAlarmID, now, s.loc, s.holidays); next != nil {
		delta := time.Unix(next.NextOccurrenceUtc, 0).Sub(now)
		if delta >= 0 && delta <= WakeLockHorizon {
			alarmWithin14h = true
		}
	}
	wantHold := s.state.ChargingWakeLockEnabled && caps.OnExternalPower && (alarmWithin14h || s.state.StandByActive)
	return s.inhibitor.Sync(wantHold)
}

func (s *Service) buildStatusLocked(now time.Time) StatusSnapshot {
	caps := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled)
	focus := s.snapshotFocusLocked(now)
	sw := s.snapshotStopwatchLocked(now)
	timers := s.snapshotTimersLocked(now)
	next := pickNextAlarmSummary(s.state.Alarms, s.ringingAlarmID, now, s.loc, s.holidays)
	return StatusSnapshot{
		Capabilities:      caps,
		NextAlarm:         next,
		RingingAlarmID:    s.ringingAlarmID,
		RingingAlarmLabel: s.ringingLabel,
		ActiveTimers:      timers,
		Focus:             focus,
		Stopwatch:         sw,
		StandByActive:     s.state.StandByActive,
		NightDim:          s.state.NightDim,
		FocusDndActive:    focus.FocusDndActive,
		ServerNowUtcMs:    now.UTC().UnixMilli(),
	}
}

func (s *Service) publishStatus(now time.Time) {
	if s.srv == nil {
		return
	}
	s.mu.Lock()
	snap := s.buildStatusLocked(now)
	s.mu.Unlock()
	s.srv.Publish("clock.statusChanged", snap, true)
}

func (s *Service) emitTickIfNeeded(now time.Time) {
	if s.srv == nil {
		return
	}
	s.mu.Lock()
	if !s.lastTickEmit.IsZero() && now.Sub(s.lastTickEmit) < 950*time.Millisecond {
		s.mu.Unlock()
		return
	}
	timerRunning := s.hasRunningTimerLocked()
	focusRunning := s.state.Focus.Phase != "idle" && !s.state.Focus.Paused
	swRunning := s.state.Stopwatch.Running
	anyActive := timerRunning || focusRunning || swRunning
	hasSubs := s.srv.HasSubscribers("clock.tick")
	if !anyActive && !hasSubs {
		s.mu.Unlock()
		return
	}
	timers := s.snapshotTimersLocked(now)
	focus := s.snapshotFocusLocked(now)
	sw := s.snapshotStopwatchLocked(now)
	s.lastTickEmit = now
	s.mu.Unlock()

	var shortestMs int64 = -1
	for _, t := range timers {
		if t.State == "running" {
			if shortestMs < 0 || t.RemainingMs < shortestMs {
				shortestMs = t.RemainingMs
			}
		}
	}
	var focusRemMs int64 = -1
	if focus.Phase != "idle" {
		focusRemMs = focus.RemainingMs
	}
	s.srv.Publish("clock.tick", map[string]any{
		"serverNowUtcMs":           now.UTC().UnixMilli(),
		"shortestTimerRemainingMs": shortestMs,
		"focusRemainingMs":         focusRemMs,
		"focusPhase":               focus.Phase,
		"focusDndActive":           focus.FocusDndActive,
		"stopwatchElapsedMs":       sw.ElapsedMs,
		"stopwatchRunning":         sw.Running,
	}, false)
}

// Run supervises monotonic timers, alarms, Focus transitions, inhibitor release, and PrepareForSleep signals.
func (s *Service) Run(ctx context.Context) {
	defer s.audio.Stop()
	defer s.inhibitor.Close()

	// Initial power/inhibitor sync and status broadcast.
	now := s.nowFn()
	s.mu.Lock()
	s.evaluateInhibitorLocked(now)
	s.mu.Unlock()
	s.publishStatus(now)

	// Listen for systemd-logind PrepareForSleep signals in a helper goroutine.
	go s.watchPrepareForSleep(ctx)

	// 250ms cadence ensures charging wake-lock release stays well under the 500ms budget while
	// clock.tick stays strictly gated to <= 1Hz only when active or subscribed.
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			s.Step(s.nowFn())
		}
	}
}

func (s *Service) watchPrepareForSleep(ctx context.Context) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return
	}
	defer conn.Close()

	_ = conn.AddMatchSignal(
		dbus.WithMatchInterface("org.freedesktop.login1.Manager"),
		dbus.WithMatchMember("PrepareForSleep"),
	)
	sigCh := make(chan *dbus.Signal, 8)
	conn.Signal(sigCh)
	defer conn.RemoveSignal(sigCh)

	for {
		select {
		case <-ctx.Done():
			return
		case sig, ok := <-sigCh:
			if !ok {
				return
			}
			if sig.Name == "org.freedesktop.login1.Manager.PrepareForSleep" && len(sig.Body) > 0 {
				if sleeping, ok := sig.Body[0].(bool); ok {
					s.HandlePrepareForSleep(sleeping, s.nowFn())
				}
			}
		}
	}
}

// Step advances timers, focus, alarms, and charging wake-lock state at instant now.
// Exposed for deterministic unit testing.
func (s *Service) Step(now time.Time) {
	var expiredTimers []Timer
	var triggeredAlarms []Alarm
	var focusChanged bool
	var focusSnap FocusState
	var logReq *focusLogRequest
	inhibitorChanged := false
	statusDirty := false

	s.mu.Lock()
	prevInhib := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled).SleepInhibitorActive
	curInhib := s.evaluateInhibitorLocked(now)
	if prevInhib != curInhib {
		inhibitorChanged = true
		statusDirty = true
	}

	if clearPassedSkipOnce(s.state.Alarms, now, s.loc) {
		_ = s.saveStateLocked()
		statusDirty = true
	}

	expiredTimers = s.checkTimersLocked(now)
	if len(expiredTimers) > 0 {
		statusDirty = true
	}

	focusChanged, focusSnap, logReq = s.checkFocusLocked(now)
	if focusChanged {
		_ = s.saveStateLocked()
		statusDirty = true
	}

	triggeredAlarms = s.checkDueAlarmsLocked(now)
	if len(triggeredAlarms) > 0 {
		statusDirty = true
	}
	s.mu.Unlock()

	if len(expiredTimers) > 0 {
		s.audio.Start("timer-done", 0)
		for _, t := range expiredTimers {
			if s.srv != nil {
				s.srv.Publish("clock.timerExpired", map[string]any{
					"id":         t.ID,
					"label":      t.Label,
					"durationMs": t.DurationMs,
				}, false)
			}
		}
	}

	for _, a := range triggeredAlarms {
		s.audio.Start(a.SoundID, a.FadeSec)
		if s.srv != nil {
			s.srv.Publish("clock.alarmRinging", map[string]any{
				"id":      a.ID,
				"label":   a.Label,
				"hour":    a.Hour,
				"minute":  a.Minute,
				"fadeSec": a.FadeSec,
				"delayed": false,
			}, false)
		}
	}

	if focusChanged {
		if logReq != nil && s.focusLogger != nil {
			_ = s.focusLogger.LogFocusBlock(logReq.Summary, logReq.Start, logReq.End, logReq.SourceID)
		}
		if s.srv != nil {
			s.srv.Publish("clock.focusPhaseChanged", focusSnap, true)
		}
	}

	if statusDirty || inhibitorChanged {
		s.publishStatus(now)
	}
	s.emitTickIfNeeded(now)
}

func (s *Service) checkDueAlarmsLocked(now time.Time) []Alarm {
	var fired []Alarm
	nowL := now.In(s.loc)
	nowUtc := now.UTC().Unix()
	todayKey := nowL.Format("2006-01-02")

	for i := range s.state.Alarms {
		a := &s.state.Alarms[i]
		if !a.Enabled {
			continue
		}
		// Snooze firing check.
		if a.SnoozedUntilUtc > 0 && nowUtc >= a.SnoozedUntilUtc {
			snzKey := fmt.Sprintf("snooze|%s|%d", a.ID, a.SnoozedUntilUtc)
			if !s.firedAlarmKeys[snzKey] {
				s.firedAlarmKeys[snzKey] = true
				a.SnoozedUntilUtc = 0
				s.ringingAlarmID = a.ID
				s.ringingLabel = a.Label
				fired = append(fired, *a)
				_ = s.saveStateLocked()
			}
			continue
		}
		// Regular wall-clock firing check.
		if a.Hour != nowL.Hour() || a.Minute != nowL.Minute() {
			continue
		}
		if a.DaysBitmask != 0 && (a.DaysBitmask&(1<<uint(nowL.Weekday()))) == 0 {
			continue
		}
		if a.SkipOnceDate == todayKey {
			continue
		}
		if a.SkipJpHolidays && s.holidays != nil {
			if isHol, _ := s.holidays.IsHoliday(todayKey); isHol {
				continue
			}
		}
		fireKey := fmt.Sprintf("alm|%s|%s|%02d:%02d", a.ID, todayKey, a.Hour, a.Minute)
		if s.firedAlarmKeys[fireKey] {
			continue
		}
		s.firedAlarmKeys[fireKey] = true
		if a.DaysBitmask == 0 {
			a.Enabled = false
		}
		s.ringingAlarmID = a.ID
		s.ringingLabel = a.Label
		fired = append(fired, *a)
		_ = s.saveStateLocked()
	}
	return fired
}

// HandlePrepareForSleep reconciles alarms across s2idle suspend/resume.
// Alarms missed by <= 15m ring immediately (delayed=true); alarms missed by > 15m emit clock.alarmMissed.
func (s *Service) HandlePrepareForSleep(sleeping bool, now time.Time) {
	if sleeping {
		s.mu.Lock()
		s.sleepStart = now
		s.mu.Unlock()
		return
	}

	type missedEvent struct {
		ID           string
		Label        string
		ScheduledUtc int64
	}
	var delayed []Alarm
	var missed []missedEvent

	s.mu.Lock()
	sleepFrom := s.sleepStart
	s.sleepStart = time.Time{}
	if sleepFrom.IsZero() || !now.After(sleepFrom) {
		s.evaluateInhibitorLocked(now)
		s.mu.Unlock()
		s.publishStatus(now)
		return
	}

	nowL := now.In(s.loc)
	for i := range s.state.Alarms {
		a := &s.state.Alarms[i]
		if !a.Enabled {
			continue
		}
		// Check snooze deadline passed during suspend.
		if a.SnoozedUntilUtc > 0 {
			snzTime := time.Unix(a.SnoozedUntilUtc, 0)
			if !snzTime.Before(sleepFrom) && !snzTime.After(now) {
				delay := now.Sub(snzTime)
				a.SnoozedUntilUtc = 0
				if delay <= AlarmGraceWindow {
					s.ringingAlarmID = a.ID
					s.ringingLabel = a.Label
					delayed = append(delayed, *a)
				} else {
					missed = append(missed, missedEvent{ID: a.ID, Label: a.Label, ScheduledUtc: snzTime.UTC().Unix()})
				}
				_ = s.saveStateLocked()
				continue
			}
		}

		// Inspect each calendar day intersecting [sleepFrom, now].
		dayStart := time.Date(sleepFrom.In(s.loc).Year(), sleepFrom.In(s.loc).Month(), sleepFrom.In(s.loc).Day(), 0, 0, 0, 0, s.loc)
		dayEnd := time.Date(nowL.Year(), nowL.Month(), nowL.Day(), 0, 0, 0, 0, s.loc)
		var latestMissed time.Time
		for d := dayStart; !d.After(dayEnd); d = d.AddDate(0, 0, 1) {
			if a.DaysBitmask != 0 && (a.DaysBitmask&(1<<uint(d.Weekday()))) == 0 {
				continue
			}
			dateKey := d.Format("2006-01-02")
			if a.SkipOnceDate == dateKey {
				continue
			}
			if a.SkipJpHolidays && s.holidays != nil {
				if isHol, _ := s.holidays.IsHoliday(dateKey); isHol {
					continue
				}
			}
			sched := time.Date(d.Year(), d.Month(), d.Day(), a.Hour, a.Minute, 0, 0, s.loc)
			if !sched.Before(sleepFrom) && !sched.After(now) {
				latestMissed = sched
			}
		}
		if latestMissed.IsZero() {
			continue
		}
		fireKey := fmt.Sprintf("alm|%s|%s|%02d:%02d", a.ID, latestMissed.Format("2006-01-02"), a.Hour, a.Minute)
		if s.firedAlarmKeys[fireKey] {
			continue
		}
		s.firedAlarmKeys[fireKey] = true
		delay := now.Sub(latestMissed)
		if a.DaysBitmask == 0 {
			a.Enabled = false
		}
		if delay <= AlarmGraceWindow {
			s.ringingAlarmID = a.ID
			s.ringingLabel = a.Label
			delayed = append(delayed, *a)
		} else {
			missed = append(missed, missedEvent{ID: a.ID, Label: a.Label, ScheduledUtc: latestMissed.UTC().Unix()})
		}
		_ = s.saveStateLocked()
	}

	clearPassedSkipOnce(s.state.Alarms, now, s.loc)
	s.evaluateInhibitorLocked(now)
	s.mu.Unlock()

	for _, a := range delayed {
		s.audio.Start(a.SoundID, a.FadeSec)
		if s.srv != nil {
			s.srv.Publish("clock.alarmRinging", map[string]any{
				"id":      a.ID,
				"label":   a.Label,
				"hour":    a.Hour,
				"minute":  a.Minute,
				"fadeSec": a.FadeSec,
				"delayed": true,
			}, false)
		}
	}
	for _, m := range missed {
		if s.srv != nil {
			s.srv.Publish("clock.alarmMissed", map[string]any{
				"id":           m.ID,
				"label":        m.Label,
				"scheduledUtc": m.ScheduledUtc,
				"reason":       "suspend",
			}, false)
		}
	}
	s.publishStatus(now)
}

// ==================== RPC Handlers ====================

func (s *Service) rpcGetStatus(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	now := s.nowFn()
	s.mu.Lock()
	s.evaluateInhibitorLocked(now)
	snap := s.buildStatusLocked(now)
	s.mu.Unlock()
	return snap, nil
}

func (s *Service) rpcSetChargingWakeLock(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Enabled bool `json:"enabled"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.setChargingWakeLock params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	s.state.ChargingWakeLockEnabled = p.Enabled
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	snap := s.buildStatusLocked(now)
	s.mu.Unlock()
	s.publishStatus(now)
	return snap, nil
}

func (s *Service) rpcStandBySetActive(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Active   bool  `json:"active"`
		NightDim *bool `json:"nightDim"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.standby.setActive params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	s.state.StandByActive = p.Active
	if p.NightDim != nil {
		s.state.NightDim = *p.NightDim
	}
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	snap := s.buildStatusLocked(now)
	s.mu.Unlock()
	s.publishStatus(now)
	return snap, nil
}

func (s *Service) rpcWorldList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	s.mu.Lock()
	cities := make([]WorldCity, len(s.state.WorldCities))
	copy(cities, s.state.WorldCities)
	s.mu.Unlock()
	sort.Slice(cities, func(i, j int) bool {
		if cities[i].SortOrder != cities[j].SortOrder {
			return cities[i].SortOrder < cities[j].SortOrder
		}
		return cities[i].ID < cities[j].ID
	})
	return map[string]any{"cities": cities}, nil
}

func (s *Service) rpcWorldUpsert(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var city WorldCity
	if err := json.Unmarshal(params, &city); err != nil {
		return nil, fmt.Errorf("invalid clock.world.upsert params: %w", err)
	}
	if strings.TrimSpace(city.TZID) == "" {
		return nil, fmt.Errorf("tzid is required")
	}
	s.mu.Lock()
	if strings.TrimSpace(city.ID) == "" {
		s.seq++
		city.ID = fmt.Sprintf("city_%d", s.seq)
	}
	found := false
	for i := range s.state.WorldCities {
		if s.state.WorldCities[i].ID == city.ID {
			s.state.WorldCities[i] = city
			found = true
			break
		}
	}
	if !found {
		city.SortOrder = len(s.state.WorldCities)
		s.state.WorldCities = append(s.state.WorldCities, city)
	}
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	cities := make([]WorldCity, len(s.state.WorldCities))
	copy(cities, s.state.WorldCities)
	s.mu.Unlock()
	return map[string]any{"city": city, "cities": cities}, nil
}

func (s *Service) rpcWorldDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.world.delete params: %w", err)
	}
	s.mu.Lock()
	deleted := false
	next := make([]WorldCity, 0, len(s.state.WorldCities))
	for _, c := range s.state.WorldCities {
		if c.ID == p.ID {
			deleted = true
			continue
		}
		c.SortOrder = len(next)
		next = append(next, c)
	}
	s.state.WorldCities = next
	if deleted {
		_ = s.saveStateLocked()
	}
	s.mu.Unlock()
	return map[string]any{"deleted": deleted, "cities": next}, nil
}

func (s *Service) rpcWorldReorder(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		IDs []string `json:"ids"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.world.reorder params: %w", err)
	}
	s.mu.Lock()
	byID := make(map[string]WorldCity, len(s.state.WorldCities))
	for _, c := range s.state.WorldCities {
		byID[c.ID] = c
	}
	next := make([]WorldCity, 0, len(s.state.WorldCities))
	seen := make(map[string]bool)
	for _, id := range p.IDs {
		if c, ok := byID[id]; ok && !seen[id] {
			seen[id] = true
			c.SortOrder = len(next)
			next = append(next, c)
		}
	}
	for _, c := range s.state.WorldCities {
		if !seen[c.ID] {
			c.SortOrder = len(next)
			next = append(next, c)
		}
	}
	s.state.WorldCities = next
	_ = s.saveStateLocked()
	s.mu.Unlock()
	return map[string]any{"cities": next}, nil
}

func (s *Service) rpcAlarmList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	now := s.nowFn()
	s.mu.Lock()
	alarms := make([]Alarm, len(s.state.Alarms))
	for i, a := range s.state.Alarms {
		alarms[i] = decorateAlarm(a, s.ringingAlarmID, now, s.loc, s.holidays)
	}
	s.mu.Unlock()
	sort.Slice(alarms, func(i, j int) bool {
		if alarms[i].Hour != alarms[j].Hour {
			return alarms[i].Hour < alarms[j].Hour
		}
		if alarms[i].Minute != alarms[j].Minute {
			return alarms[i].Minute < alarms[j].Minute
		}
		return alarms[i].ID < alarms[j].ID
	})
	return map[string]any{"alarms": alarms}, nil
}

func (s *Service) rpcAlarmUpsert(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var a Alarm
	if err := json.Unmarshal(params, &a); err != nil {
		return nil, fmt.Errorf("invalid clock.alarm.upsert params: %w", err)
	}
	if a.Hour < 0 || a.Hour > 23 || a.Minute < 0 || a.Minute > 59 {
		return nil, fmt.Errorf("invalid alarm time %02d:%02d", a.Hour, a.Minute)
	}
	if a.SnoozeMin <= 0 {
		a.SnoozeMin = 9
	}
	if a.FadeSec < 0 {
		a.FadeSec = 30
	}
	if a.SoundID == "" {
		a.SoundID = "mineral-pulse"
	}
	now := s.nowFn()
	a.UpdatedUtc = now.UTC().Unix()

	s.mu.Lock()
	if strings.TrimSpace(a.ID) == "" {
		s.seq++
		a.ID = newAlarmID(s.seq)
	}
	found := false
	for i := range s.state.Alarms {
		if s.state.Alarms[i].ID == a.ID {
			s.state.Alarms[i] = a
			found = true
			break
		}
	}
	if !found {
		s.state.Alarms = append(s.state.Alarms, a)
	}
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	decorated := decorateAlarm(a, s.ringingAlarmID, now, s.loc, s.holidays)
	s.mu.Unlock()
	s.publishStatus(now)
	return map[string]any{"alarm": decorated}, nil
}

func (s *Service) rpcAlarmDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.alarm.delete params: %w", err)
	}
	now := s.nowFn()
	stopAudio := false
	deleted := false

	s.mu.Lock()
	next := make([]Alarm, 0, len(s.state.Alarms))
	for _, a := range s.state.Alarms {
		if a.ID == p.ID {
			deleted = true
			if s.ringingAlarmID == p.ID {
				s.ringingAlarmID = ""
				s.ringingLabel = ""
				stopAudio = true
			}
			continue
		}
		next = append(next, a)
	}
	s.state.Alarms = next
	if deleted {
		s.evaluateInhibitorLocked(now)
		_ = s.saveStateLocked()
	}
	s.mu.Unlock()
	if stopAudio {
		s.audio.Stop()
	}
	if deleted {
		s.publishStatus(now)
	}
	return map[string]any{"deleted": deleted}, nil
}

func (s *Service) rpcAlarmSkipNext(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID   string `json:"id"`
		Skip bool   `json:"skip"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.alarm.skipNext params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	idx := -1
	for i := range s.state.Alarms {
		if s.state.Alarms[i].ID == p.ID {
			idx = i
			break
		}
	}
	if idx < 0 {
		s.mu.Unlock()
		return nil, fmt.Errorf("alarm not found: %s", p.ID)
	}
	a := &s.state.Alarms[idx]
	if p.Skip {
		// Temporarily clear SkipOnceDate to find the immediate next scheduled occurrence date.
		prevSkip := a.SkipOnceDate
		a.SkipOnceDate = ""
		next, _, _, ok := ComputeNextOccurrence(*a, now, s.loc, s.holidays)
		if ok {
			a.SkipOnceDate = next.In(s.loc).Format("2006-01-02")
		} else {
			a.SkipOnceDate = prevSkip
		}
	} else {
		a.SkipOnceDate = ""
	}
	a.UpdatedUtc = now.UTC().Unix()
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	decorated := decorateAlarm(*a, s.ringingAlarmID, now, s.loc, s.holidays)
	s.mu.Unlock()
	s.publishStatus(now)
	return map[string]any{"alarm": decorated}, nil
}

func (s *Service) rpcAlarmRespond(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID     string `json:"id"`
		Action string `json:"action"` // "snooze" | "dismiss"
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.alarm.respond params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	idx := -1
	for i := range s.state.Alarms {
		if s.state.Alarms[i].ID == p.ID {
			idx = i
			break
		}
	}
	if idx < 0 {
		s.mu.Unlock()
		return nil, fmt.Errorf("alarm not found: %s", p.ID)
	}
	a := &s.state.Alarms[idx]
	switch p.Action {
	case "snooze":
		snoozeMin := a.SnoozeMin
		if snoozeMin <= 0 {
			snoozeMin = 9
		}
		a.SnoozedUntilUtc = now.Add(time.Duration(snoozeMin) * time.Minute).UTC().Unix()
		if s.ringingAlarmID == a.ID {
			s.ringingAlarmID = ""
			s.ringingLabel = ""
		}
	case "dismiss":
		a.SnoozedUntilUtc = 0
		if s.ringingAlarmID == a.ID {
			s.ringingAlarmID = ""
			s.ringingLabel = ""
		}
	default:
		s.mu.Unlock()
		return nil, fmt.Errorf("unknown alarm respond action: %s", p.Action)
	}
	a.UpdatedUtc = now.UTC().Unix()
	s.evaluateInhibitorLocked(now)
	_ = s.saveStateLocked()
	decorated := decorateAlarm(*a, s.ringingAlarmID, now, s.loc, s.holidays)
	s.mu.Unlock()

	s.audio.Stop()
	s.publishStatus(now)
	return map[string]any{"alarm": decorated}, nil
}

func (s *Service) rpcTimerCreate(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Label      string `json:"label"`
		DurationMs int64  `json:"durationMs"`
		AutoStart  *bool  `json:"autoStart"`
		IsPreset   bool   `json:"isPreset"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.timer.create params: %w", err)
	}
	autoStart := true
	if p.AutoStart != nil {
		autoStart = *p.AutoStart
	}
	now := s.nowFn()
	s.mu.Lock()
	tmr, err := s.createTimerLocked(p.Label, p.DurationMs, autoStart, p.IsPreset, now)
	if err != nil {
		s.mu.Unlock()
		return nil, err
	}
	_ = s.saveStateLocked()
	s.mu.Unlock()
	s.publishStatus(now)
	return map[string]any{"timer": tmr}, nil
}

func (s *Service) rpcTimerControl(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID     string `json:"id"`
		Action string `json:"action"` // "start" | "pause" | "reset" | "add60s" | "dismiss"
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.timer.control params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	tmr, stopAudio, err := s.controlTimerLocked(p.ID, p.Action, now)
	if err != nil {
		s.mu.Unlock()
		return nil, err
	}
	_ = s.saveStateLocked()
	s.mu.Unlock()
	if stopAudio {
		s.audio.Stop()
	}
	s.publishStatus(now)
	return map[string]any{"timer": tmr}, nil
}

func (s *Service) rpcTimerDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.timer.delete params: %w", err)
	}
	now := s.nowFn()
	deleted := false
	stopAudio := false
	s.mu.Lock()
	next := make([]Timer, 0, len(s.state.Timers))
	for _, t := range s.state.Timers {
		if t.ID == p.ID {
			deleted = true
			if t.State == "ringing" {
				stopAudio = true
			}
			continue
		}
		next = append(next, t)
	}
	s.state.Timers = next
	if deleted {
		_ = s.saveStateLocked()
	}
	s.mu.Unlock()
	if stopAudio {
		s.audio.Stop()
	}
	if deleted {
		s.publishStatus(now)
	}
	return map[string]any{"deleted": deleted}, nil
}

func (s *Service) rpcFocusConfigure(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		TaskLabel       *string `json:"taskLabel"`
		WorkMin         *int    `json:"workMin"`
		ShortBreakMin   *int    `json:"shortBreakMin"`
		LongBreakMin    *int    `json:"longBreakMin"`
		CycleTarget     *int    `json:"cycleTarget"`
		AutoDnd         *bool   `json:"autoDnd"`
		AutoLog         *bool   `json:"autoLog"`
		AutoLogSourceID *string `json:"autoLogSourceId"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.focus.configure params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	f := &s.state.Focus
	if p.TaskLabel != nil {
		f.TaskLabel = *p.TaskLabel
	}
	if p.WorkMin != nil && *p.WorkMin > 0 {
		f.WorkMin = *p.WorkMin
	}
	if p.ShortBreakMin != nil && *p.ShortBreakMin > 0 {
		f.ShortBreakMin = *p.ShortBreakMin
	}
	if p.LongBreakMin != nil && *p.LongBreakMin > 0 {
		f.LongBreakMin = *p.LongBreakMin
	}
	if p.CycleTarget != nil && *p.CycleTarget > 0 {
		f.CycleTarget = *p.CycleTarget
	}
	if p.AutoDnd != nil {
		f.AutoDnd = *p.AutoDnd
	}
	if p.AutoLog != nil {
		f.AutoLog = *p.AutoLog
	}
	if p.AutoLogSourceID != nil && *p.AutoLogSourceID != "" {
		f.AutoLogSourceID = *p.AutoLogSourceID
	}
	snap := s.snapshotFocusLocked(now)
	_ = s.saveStateLocked()
	s.mu.Unlock()
	if s.srv != nil {
		s.srv.Publish("clock.focusPhaseChanged", snap, true)
	}
	s.publishStatus(now)
	return map[string]any{"focus": snap}, nil
}

func (s *Service) rpcFocusControl(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Action    string `json:"action"` // "start" | "pause" | "skipPhase" | "stop"
		TaskLabel string `json:"taskLabel"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.focus.control params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	snap, logReq, err := s.controlFocusLocked(p.Action, p.TaskLabel, now)
	if err != nil {
		s.mu.Unlock()
		return nil, err
	}
	_ = s.saveStateLocked()
	s.mu.Unlock()

	if logReq != nil && s.focusLogger != nil {
		_ = s.focusLogger.LogFocusBlock(logReq.Summary, logReq.Start, logReq.End, logReq.SourceID)
	}
	if s.srv != nil {
		s.srv.Publish("clock.focusPhaseChanged", snap, true)
	}
	s.publishStatus(now)
	return map[string]any{"focus": snap}, nil
}

func (s *Service) rpcStopwatchControl(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Action string `json:"action"` // "start" | "stop" | "lap" | "reset"
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.stopwatch.control params: %w", err)
	}
	now := s.nowFn()
	s.mu.Lock()
	sw, err := s.controlStopwatchLocked(p.Action, now)
	s.mu.Unlock()
	if err != nil {
		return nil, err
	}
	s.publishStatus(now)
	return map[string]any{"stopwatch": sw}, nil
}
