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

const (
	firedKeyRetention = 48 * time.Hour
	wallJumpThreshold = 2 * time.Second
)

// Config configures the clock daemon service.
type Config struct {
	StateDir        string
	SysfsRoot       string
	SoundDir        string
	MaxRingDuration time.Duration
	Location        *time.Location
	Calendar        HolidayChecker
	FocusLogger     FocusLogger
	AcquireInhib    func(who, why string) (int, error)
	PlayAudio       PlayerFunc
	NowFn           func() time.Time
	BootTimeFn      func() time.Duration
}

type persistedState struct {
	ChargingWakeLockEnabled bool           `json:"chargingWakeLockEnabled"`
	WorldCities             []WorldCity    `json:"worldCities"`
	Alarms                  []Alarm        `json:"alarms"`
	Timers                  []Timer        `json:"timers"`
	Focus                   FocusState     `json:"focus"`
	StandByActive           bool           `json:"standByActive"`
	NightDim                bool           `json:"nightDim"`
	NextSeq                 int64          `json:"nextSeq"`
	Stopwatch               StopwatchState `json:"-"`
}

// Service owns alarms, timers, Focus Pomodoro sessions, stopwatch, world cities, audio, and wake-lock policy.
type Service struct {
	srv             *server.Server
	statePath       string
	loc             *time.Location
	holidays        HolidayChecker
	focusLogger     FocusLogger
	inhibitor       *InhibitorController
	audio           *AudioPlayer
	nowFn           func() time.Time
	customNow       bool
	customBootFn    func() time.Duration
	epochWall       time.Time
	maxRingDuration time.Duration

	mu                   sync.Mutex
	state                persistedState
	seq                  int64
	ringingAlarmID       string
	ringingLabel         string
	alarmRingStart       map[string]time.Time
	timerRingStart       map[string]time.Time
	pendingExpiredTimers []Timer
	firedAlarmKeys       map[string]time.Time
	sleepStart           time.Time
	lastStepWall         time.Time
	lastTickEmit         time.Time
}

func defaultLocation() *time.Location {
	return time.Local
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
	customNow := cfg.NowFn != nil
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
	maxRing := cfg.MaxRingDuration
	if maxRing <= 0 {
		maxRing = DefaultMaxRingDuration
	}
	inhib := NewInhibitorController(cfg.SysfsRoot, cfg.AcquireInhib)
	if customNow {
		inhib.SetNowFn(nowFn)
	}
	initNow := nowFn()
	s := &Service{
		srv:             srv,
		statePath:       filepath.Join(cfg.StateDir, "clock-calendar", "clock-state.json"),
		loc:             loc,
		holidays:        cfg.Calendar,
		focusLogger:     focusLogger,
		inhibitor:       inhib,
		audio:           NewAudioPlayerWithDir(cfg.SoundDir, cfg.PlayAudio),
		nowFn:           nowFn,
		customNow:       customNow,
		customBootFn:    cfg.BootTimeFn,
		epochWall:       initNow.UTC(),
		maxRingDuration: maxRing,
		alarmRingStart:  make(map[string]time.Time),
		timerRingStart:  make(map[string]time.Time),
		firedAlarmKeys:  make(map[string]time.Time),
	}
	s.loadStateLocked(initNow, s.bootNowFor(initNow))
	if srv != nil {
		s.registerRPCs()
	}
	return s
}

func (s *Service) bootNowFor(now time.Time) time.Duration {
	if s.customBootFn != nil {
		return s.customBootFn()
	}
	if s.customNow {
		return now.UTC().Sub(s.epochWall)
	}
	return readBootTime()
}

func (s *Service) loadStateLocked(now time.Time, bootNow time.Duration) {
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

	nowMs := now.UTC().UnixMilli()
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
				// Restore running timers from EndsWallMs so downtime/suspend counts accurately.
				for i := range s.state.Timers {
					t := &s.state.Timers[i]
					switch t.State {
					case "running":
						if t.EndsWallMs > nowMs {
							rem := time.Duration(t.EndsWallMs-nowMs) * time.Millisecond
							t.RemainingMs = rem.Milliseconds()
							t.deadlineBoot = bootNow + rem
							t.hasDeadline = true
						} else if t.EndsWallMs > 0 {
							t.State = "ringing"
							t.RemainingMs = 0
							t.EndsWallMs = 0
							t.deadlineBoot = 0
							t.hasDeadline = false
							s.timerRingStart[t.ID] = now
							s.pendingExpiredTimers = append(s.pendingExpiredTimers, *t)
						} else {
							t.State = "paused"
							t.EndsWallMs = 0
							t.deadlineBoot = 0
							t.hasDeadline = false
						}
					case "ringing":
						s.timerRingStart[t.ID] = now
					}
				}
			}
			if loaded.Focus.WorkMin > 0 {
				s.state.Focus = loaded.Focus
				f := &s.state.Focus
				if f.Phase != "idle" && !f.Paused {
					if f.EndsWallMs > nowMs {
						rem := time.Duration(f.EndsWallMs-nowMs) * time.Millisecond
						f.RemainingMs = rem.Milliseconds()
						f.deadlineBoot = bootNow + rem
						f.hasDeadline = true
						if f.PhaseStartedUtc > 0 {
							f.phaseStartWall = time.Unix(f.PhaseStartedUtc, 0)
						}
					} else if f.EndsWallMs > 0 {
						f.RemainingMs = 0
						f.deadlineBoot = bootNow
						f.hasDeadline = true
						if f.PhaseStartedUtc > 0 {
							f.phaseStartWall = time.Unix(f.PhaseStartedUtc, 0)
						}
					} else {
						f.Paused = true
						f.EndsWallMs = 0
						f.deadlineBoot = 0
						f.hasDeadline = false
					}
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
	s.srv.RegisterMethod("clock.world.offsets", s.rpcWorldOffsets)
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

func (s *Service) startAlarmRingingLocked(a *Alarm, now time.Time) {
	s.alarmRingStart[a.ID] = now
	s.ringingAlarmID = a.ID
	s.ringingLabel = a.Label
}

func (s *Service) isAlarmRingingLocked(id string) bool {
	if id == "" {
		return false
	}
	if _, ok := s.alarmRingStart[id]; ok {
		return true
	}
	return s.ringingAlarmID == id
}

func (s *Service) clearAlarmRingingLocked(id string) {
	delete(s.alarmRingStart, id)
	if s.ringingAlarmID != id {
		return
	}
	s.ringingAlarmID = ""
	s.ringingLabel = ""
	if len(s.alarmRingStart) == 0 {
		return
	}
	ids := make([]string, 0, len(s.alarmRingStart))
	for k := range s.alarmRingStart {
		ids = append(ids, k)
	}
	sort.Strings(ids)
	nextID := ids[0]
	s.ringingAlarmID = nextID
	for _, a := range s.state.Alarms {
		if a.ID == nextID {
			s.ringingLabel = a.Label
			break
		}
	}
}

func (s *Service) pruneFiredAlarmKeysLocked(now time.Time) {
	for k, firedAt := range s.firedAlarmKeys {
		if now.Sub(firedAt) > firedKeyRetention {
			delete(s.firedAlarmKeys, k)
		}
	}
}

func (s *Service) decoratedCitiesLocked(now time.Time) []WorldCity {
	cities := make([]WorldCity, len(s.state.WorldCities))
	for i, c := range s.state.WorldCities {
		cities[i] = decorateWorldCity(c, now)
	}
	sort.Slice(cities, func(i, j int) bool {
		if cities[i].SortOrder != cities[j].SortOrder {
			return cities[i].SortOrder < cities[j].SortOrder
		}
		return cities[i].ID < cities[j].ID
	})
	return cities
}

func (s *Service) evaluateInhibitorLocked(now time.Time) bool {
	caps := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled)
	alarmWithin14h := false
	if next := pickNextAlarmSummary(s.state.Alarms, s.ringingAlarmID, s.alarmRingStart, now, s.loc, s.holidays); next != nil {
		delta := time.Unix(next.NextOccurrenceUtc, 0).Sub(now)
		if delta >= 0 && delta <= WakeLockHorizon {
			alarmWithin14h = true
		}
	}
	hasRunningTimer := s.hasRunningTimerLocked()
	wantHold := s.state.ChargingWakeLockEnabled && caps.OnExternalPower && (alarmWithin14h || s.state.StandByActive || hasRunningTimer)
	return s.inhibitor.Sync(wantHold)
}

func (s *Service) buildStatusLocked(now time.Time, bootNow time.Duration) StatusSnapshot {
	caps := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled)
	focus := s.snapshotFocusLocked(now, bootNow)
	sw := s.snapshotStopwatchLocked(bootNow)
	timers := s.snapshotTimersLocked(now, bootNow)
	next := pickNextAlarmSummary(s.state.Alarms, s.ringingAlarmID, s.alarmRingStart, now, s.loc, s.holidays)
	_, localOffSec := now.In(s.loc).Zone()
	return StatusSnapshot{
		Capabilities:      caps,
		LocalTz:           s.loc.String(),
		LocalOffsetMin:    localOffSec / 60,
		WorldCities:       s.decoratedCitiesLocked(now),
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	snap := s.buildStatusLocked(now, bootNow)
	s.mu.Unlock()
	s.srv.Publish("clock.statusChanged", snap, true)
}

func (s *Service) emitTickIfNeeded(now time.Time, bootNow time.Duration) {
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
	timers := s.snapshotTimersLocked(now, bootNow)
	focus := s.snapshotFocusLocked(now, bootNow)
	sw := s.snapshotStopwatchLocked(bootNow)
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

// Run supervises timers, alarms, Focus transitions, inhibitor release, and PrepareForSleep signals.
func (s *Service) Run(ctx context.Context) {
	defer s.audio.Stop()
	defer s.inhibitor.Close()

	// Initial power/inhibitor sync, overdue restore dispatch, and status broadcast.
	now := s.nowFn()
	s.Step(now)

	// Listen for systemd-logind PrepareForSleep signals in a helper goroutine.
	go s.watchPrepareForSleep(ctx)

	// 250ms cadence ensures charging wake-lock release stays responsive while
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

type missedAlarmEvent struct {
	ID           string
	Label        string
	ScheduledUtc int64
	Reason       string
}

type firedAlarmEvent struct {
	Alarm   Alarm
	Delayed bool
}

func (s *Service) emitEffects(expiredTimers []Timer, triggeredAlarms []firedAlarmEvent, missedAlarms []missedAlarmEvent, timedOutTimers []string, focusChanged bool, focusSnap FocusState, logReq *focusLogRequest, statusDirty bool, now time.Time) {
	for _, id := range timedOutTimers {
		s.audio.StopStream("timer:" + id)
	}
	for _, m := range missedAlarms {
		if m.Reason == "timeout" {
			s.audio.StopStream("alarm:" + m.ID)
		}
		if s.srv != nil {
			s.srv.Publish("clock.alarmMissed", map[string]any{
				"id":           m.ID,
				"label":        m.Label,
				"scheduledUtc": m.ScheduledUtc,
				"reason":       m.Reason,
			}, false)
		}
	}
	for _, t := range expiredTimers {
		s.audio.StartStream("timer:"+t.ID, "timer-done", 0)
		if s.srv != nil {
			s.srv.Publish("clock.timerExpired", map[string]any{
				"id":         t.ID,
				"label":      t.Label,
				"durationMs": t.DurationMs,
			}, false)
		}
	}
	for _, fa := range triggeredAlarms {
		a := fa.Alarm
		s.audio.StartStream("alarm:"+a.ID, a.SoundID, a.FadeSec)
		if s.srv != nil {
			s.srv.Publish("clock.alarmRinging", map[string]any{
				"id":      a.ID,
				"label":   a.Label,
				"hour":    a.Hour,
				"minute":  a.Minute,
				"fadeSec": a.FadeSec,
				"delayed": fa.Delayed,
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
	if statusDirty {
		s.publishStatus(now)
	}
}

// Step advances timers, focus, alarms, ringing timeouts, and charging wake-lock state at instant now.
// Detects wall-clock jumps > 2s as suspend/resume reconciliation.
func (s *Service) Step(now time.Time) {
	bootNow := s.bootNowFor(now)

	var expiredTimers []Timer
	var triggeredAlarms []firedAlarmEvent
	var missedAlarms []missedAlarmEvent
	var timedOutTimers []string
	var focusChanged bool
	var focusSnap FocusState
	var logReq *focusLogRequest
	statusDirty := false

	s.mu.Lock()
	if len(s.pendingExpiredTimers) > 0 {
		expiredTimers = append(expiredTimers, s.pendingExpiredTimers...)
		s.pendingExpiredTimers = nil
		_ = s.saveStateLocked()
		statusDirty = true
	}

	// Detect wall-clock jump (> 2s gap) as resume reconciliation.
	if !s.lastStepWall.IsZero() && now.Sub(s.lastStepWall) > wallJumpThreshold {
		jumpFired, jumpMissed := s.reconcileAlarmsRangeLocked(s.lastStepWall, now, false)
		triggeredAlarms = append(triggeredAlarms, jumpFired...)
		missedAlarms = append(missedAlarms, jumpMissed...)
		if len(jumpFired) > 0 || len(jumpMissed) > 0 {
			statusDirty = true
		}
	}
	s.lastStepWall = now

	if clearPassedSkipOnce(s.state.Alarms, now, s.loc) {
		_ = s.saveStateLocked()
		statusDirty = true
	}

	stepExpired := s.checkTimersLocked(now, bootNow)
	if len(stepExpired) > 0 {
		expiredTimers = append(expiredTimers, stepExpired...)
		_ = s.saveStateLocked()
		statusDirty = true
	}

	focusChanged, focusSnap, logReq = s.checkFocusLocked(now, bootNow)
	if focusChanged {
		_ = s.saveStateLocked()
		statusDirty = true
	}

	dueAlarms := s.checkDueAlarmsLocked(now)
	for _, a := range dueAlarms {
		triggeredAlarms = append(triggeredAlarms, firedAlarmEvent{Alarm: a, Delayed: false})
	}
	if len(dueAlarms) > 0 {
		statusDirty = true
	}

	// Auto-stop unbounded ringing alarms and timers after maxRingDuration (default 10m).
	timedOutAlarms := s.checkAlarmTimeoutsLocked(now)
	if len(timedOutAlarms) > 0 {
		missedAlarms = append(missedAlarms, timedOutAlarms...)
		_ = s.saveStateLocked()
		statusDirty = true
	}
	timedOutTimers = s.checkTimerTimeoutsLocked(now)
	if len(timedOutTimers) > 0 {
		_ = s.saveStateLocked()
		statusDirty = true
	}

	s.pruneFiredAlarmKeysLocked(now)

	prevInhib := s.inhibitor.Capabilities(s.state.ChargingWakeLockEnabled).SleepInhibitorActive
	curInhib := s.evaluateInhibitorLocked(now)
	if prevInhib != curInhib {
		statusDirty = true
	}
	s.mu.Unlock()

	s.emitEffects(expiredTimers, triggeredAlarms, missedAlarms, timedOutTimers, focusChanged, focusSnap, logReq, statusDirty, now)
	s.emitTickIfNeeded(now, bootNow)
}

func (s *Service) checkAlarmTimeoutsLocked(now time.Time) []missedAlarmEvent {
	var timedOut []missedAlarmEvent
	for id, started := range s.alarmRingStart {
		if now.Sub(started) < s.maxRingDuration {
			continue
		}
		label := ""
		for i := range s.state.Alarms {
			if s.state.Alarms[i].ID == id {
				label = s.state.Alarms[i].Label
				if s.state.Alarms[i].DaysBitmask == 0 {
					s.state.Alarms[i].Enabled = false
					s.state.Alarms[i].SnoozedUntilUtc = 0
				}
				break
			}
		}
		s.clearAlarmRingingLocked(id)
		timedOut = append(timedOut, missedAlarmEvent{
			ID:           id,
			Label:        label,
			ScheduledUtc: started.UTC().Unix(),
			Reason:       "timeout",
		})
	}
	return timedOut
}

func (s *Service) checkDueAlarmsLocked(now time.Time) []Alarm {
	var fired []Alarm
	nowL := now.In(s.loc)
	nowUtc := now.UTC().Unix()
	todayKey := nowL.Format("2006-01-02")

	for i := range s.state.Alarms {
		a := &s.state.Alarms[i]

		// Check snooze BEFORE Enabled gate so snoozed one-time/disabled alarms still fire.
		if a.SnoozedUntilUtc > 0 {
			if nowUtc >= a.SnoozedUntilUtc {
				snzKey := fmt.Sprintf("snooze|%s|%d", a.ID, a.SnoozedUntilUtc)
				if _, seen := s.firedAlarmKeys[snzKey]; !seen {
					s.firedAlarmKeys[snzKey] = now
					a.SnoozedUntilUtc = 0
					s.startAlarmRingingLocked(a, now)
					fired = append(fired, *a)
					_ = s.saveStateLocked()
				}
				continue
			}
		}

		if !a.Enabled {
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
		if a.SkipJpHolidays {
			if isHol, _ := checkJPHoliday(s.holidays, now); isHol {
				continue
			}
		}
		fireKey := fmt.Sprintf("alm|%s|%s|%02d:%02d", a.ID, todayKey, a.Hour, a.Minute)
		if _, seen := s.firedAlarmKeys[fireKey]; seen {
			continue
		}
		s.firedAlarmKeys[fireKey] = now
		// Do NOT disable one-time alarms when they start ringing; only on dismiss/timeout/missed.
		s.startAlarmRingingLocked(a, now)
		fired = append(fired, *a)
		_ = s.saveStateLocked()
	}
	return fired
}

func (s *Service) reconcileAlarmsRangeLocked(from, now time.Time, forceDelayed bool) ([]firedAlarmEvent, []missedAlarmEvent) {
	var delayed []firedAlarmEvent
	var missed []missedAlarmEvent
	if !now.After(from) {
		return delayed, missed
	}

	nowL := now.In(s.loc)
	fromL := from.In(s.loc)
	dayStart := time.Date(fromL.Year(), fromL.Month(), fromL.Day(), 0, 0, 0, 0, s.loc)
	dayEnd := time.Date(nowL.Year(), nowL.Month(), nowL.Day(), 0, 0, 0, 0, s.loc)

	for i := range s.state.Alarms {
		a := &s.state.Alarms[i]

		// Check snoozed deadline BEFORE Enabled gate, applying the 15m grace window to snoozes too.
		if a.SnoozedUntilUtc > 0 {
			snzTime := time.Unix(a.SnoozedUntilUtc, 0)
			if !snzTime.After(now) {
				snzKey := fmt.Sprintf("snooze|%s|%d", a.ID, a.SnoozedUntilUtc)
				if _, seen := s.firedAlarmKeys[snzKey]; !seen {
					s.firedAlarmKeys[snzKey] = now
					delay := now.Sub(snzTime)
					a.SnoozedUntilUtc = 0
					if delay <= AlarmGraceWindow {
						s.startAlarmRingingLocked(a, now)
						isDelayed := forceDelayed || delay >= time.Minute
						delayed = append(delayed, firedAlarmEvent{Alarm: *a, Delayed: isDelayed})
					} else {
						if a.DaysBitmask == 0 {
							a.Enabled = false
						}
						missed = append(missed, missedAlarmEvent{
							ID:           a.ID,
							Label:        a.Label,
							ScheduledUtc: snzTime.UTC().Unix(),
							Reason:       "suspend",
						})
					}
					_ = s.saveStateLocked()
				}
				continue
			}
		}

		if !a.Enabled {
			continue
		}

		var latestMissed time.Time
		for d := dayStart; !d.After(dayEnd); d = d.AddDate(0, 0, 1) {
			if a.DaysBitmask != 0 && (a.DaysBitmask&(1<<uint(d.Weekday()))) == 0 {
				continue
			}
			dateKey := d.Format("2006-01-02")
			if a.SkipOnceDate == dateKey {
				continue
			}
			sched := time.Date(d.Year(), d.Month(), d.Day(), a.Hour, a.Minute, 0, 0, s.loc)
			if a.SkipJpHolidays {
				if isHol, _ := checkJPHoliday(s.holidays, sched); isHol {
					continue
				}
			}
			if !sched.Before(from) && !sched.After(now) {
				latestMissed = sched
			}
		}
		if latestMissed.IsZero() {
			continue
		}
		fireKey := fmt.Sprintf("alm|%s|%s|%02d:%02d", a.ID, latestMissed.Format("2006-01-02"), a.Hour, a.Minute)
		if _, seen := s.firedAlarmKeys[fireKey]; seen {
			continue
		}
		s.firedAlarmKeys[fireKey] = now
		delay := now.Sub(latestMissed)
		if delay <= AlarmGraceWindow {
			s.startAlarmRingingLocked(a, now)
			isDelayed := forceDelayed || delay >= time.Minute
			delayed = append(delayed, firedAlarmEvent{Alarm: *a, Delayed: isDelayed})
		} else {
			if a.DaysBitmask == 0 {
				a.Enabled = false
			}
			missed = append(missed, missedAlarmEvent{
				ID:           a.ID,
				Label:        a.Label,
				ScheduledUtc: latestMissed.UTC().Unix(),
				Reason:       "suspend",
			})
		}
		_ = s.saveStateLocked()
	}
	return delayed, missed
}

// HandlePrepareForSleep reconciles timers, focus, and alarms (including snoozed alarms) across suspend/resume.
// Alarms/snoozes missed by <= 15m ring immediately (delayed=true); > 15m emit clock.alarmMissed.
func (s *Service) HandlePrepareForSleep(sleeping bool, now time.Time) {
	if sleeping {
		s.mu.Lock()
		s.sleepStart = now
		s.mu.Unlock()
		return
	}

	bootNow := s.bootNowFor(now)
	var expiredTimers []Timer
	var delayed []firedAlarmEvent
	var missed []missedAlarmEvent
	var focusChanged bool
	var focusSnap FocusState
	var logReq *focusLogRequest

	s.mu.Lock()
	sleepFrom := s.sleepStart
	s.sleepStart = time.Time{}

	expiredTimers = s.checkTimersLocked(now, bootNow)
	if len(expiredTimers) > 0 {
		_ = s.saveStateLocked()
	}
	focusChanged, focusSnap, logReq = s.checkFocusLocked(now, bootNow)
	if focusChanged {
		_ = s.saveStateLocked()
	}

	if !sleepFrom.IsZero() && now.After(sleepFrom) {
		delayed, missed = s.reconcileAlarmsRangeLocked(sleepFrom, now, true)
	}
	s.lastStepWall = now
	clearPassedSkipOnce(s.state.Alarms, now, s.loc)
	s.pruneFiredAlarmKeysLocked(now)
	s.evaluateInhibitorLocked(now)
	s.mu.Unlock()

	s.emitEffects(expiredTimers, delayed, missed, nil, focusChanged, focusSnap, logReq, true, now)
}

// ==================== RPC Handlers ====================

func (s *Service) rpcGetStatus(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	now := s.nowFn()
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	s.evaluateInhibitorLocked(now)
	snap := s.buildStatusLocked(now, bootNow)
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	s.state.ChargingWakeLockEnabled = p.Enabled
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		return nil, err
	}
	snap := s.buildStatusLocked(now, bootNow)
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
	bootNow := s.bootNowFor(now)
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
	snap := s.buildStatusLocked(now, bootNow)
	s.mu.Unlock()
	s.publishStatus(now)
	return snap, nil
}

func (s *Service) rpcWorldList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	now := s.nowFn()
	s.mu.Lock()
	cities := s.decoratedCitiesLocked(now)
	s.mu.Unlock()
	return map[string]any{"cities": cities}, nil
}

func (s *Service) rpcWorldOffsets(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		UtcMs int64 `json:"utcMs"`
	}
	if len(params) > 0 {
		if err := json.Unmarshal(params, &p); err != nil {
			return nil, fmt.Errorf("invalid clock.world.offsets params: %w", err)
		}
	}
	at := s.nowFn()
	if p.UtcMs > 0 {
		at = time.UnixMilli(p.UtcMs)
	}
	s.mu.Lock()
	cities := s.decoratedCitiesLocked(at)
	s.mu.Unlock()
	_, localOffSec := at.In(s.loc).Zone()
	return map[string]any{
		"localTz":        s.loc.String(),
		"localOffsetMin": localOffSec / 60,
		"cities":         cities,
	}, nil
}

func (s *Service) rpcWorldUpsert(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var city WorldCity
	if err := json.Unmarshal(params, &city); err != nil {
		return nil, fmt.Errorf("invalid clock.world.upsert params: %w", err)
	}
	if strings.TrimSpace(city.TZID) == "" {
		return nil, fmt.Errorf("tzid is required")
	}
	// Do not persist computed offset fields.
	city.OffsetMin = 0
	city.TzAbbr = ""
	city.IsDst = false

	now := s.nowFn()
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
	cities := s.decoratedCitiesLocked(now)
	decorated := decorateWorldCity(city, now)
	s.mu.Unlock()
	return map[string]any{"city": decorated, "cities": cities}, nil
}

func (s *Service) rpcWorldDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.world.delete params: %w", err)
	}
	now := s.nowFn()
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
	cities := s.decoratedCitiesLocked(now)
	s.mu.Unlock()
	return map[string]any{"deleted": deleted, "cities": cities}, nil
}

func (s *Service) rpcWorldReorder(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		IDs []string `json:"ids"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid clock.world.reorder params: %w", err)
	}
	now := s.nowFn()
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
	cities := s.decoratedCitiesLocked(now)
	s.mu.Unlock()
	return map[string]any{"cities": cities}, nil
}

func (s *Service) rpcAlarmList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	now := s.nowFn()
	s.mu.Lock()
	alarms := make([]Alarm, len(s.state.Alarms))
	for i, a := range s.state.Alarms {
		alarms[i] = decorateAlarm(a, s.isAlarmRingingLocked(a.ID), now, s.loc, s.holidays)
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
	stopAudio := false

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
	// If an alarm is disabled while ringing, stop its audio stream and clear ringing state.
	if !a.Enabled && s.isAlarmRingingLocked(a.ID) {
		s.clearAlarmRingingLocked(a.ID)
		stopAudio = true
	}
	s.evaluateInhibitorLocked(now)
	if err := s.saveStateLocked(); err != nil {
		s.mu.Unlock()
		if stopAudio {
			s.audio.StopStream("alarm:" + a.ID)
		}
		return nil, err
	}
	decorated := decorateAlarm(a, s.isAlarmRingingLocked(a.ID), now, s.loc, s.holidays)
	s.mu.Unlock()

	if stopAudio {
		s.audio.StopStream("alarm:" + a.ID)
	}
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
			if s.isAlarmRingingLocked(p.ID) {
				s.clearAlarmRingingLocked(p.ID)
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
		s.audio.StopStream("alarm:" + p.ID)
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
	decorated := decorateAlarm(*a, s.isAlarmRingingLocked(a.ID), now, s.loc, s.holidays)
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
	targetID := strings.TrimSpace(p.ID)
	if targetID == "" {
		targetID = s.ringingAlarmID
	}
	if targetID == "" {
		s.mu.Unlock()
		return nil, fmt.Errorf("no ringing alarm to respond to")
	}
	idx := -1
	for i := range s.state.Alarms {
		if s.state.Alarms[i].ID == targetID {
			idx = i
			break
		}
	}
	if idx < 0 {
		s.mu.Unlock()
		return nil, fmt.Errorf("alarm not found: %s", targetID)
	}
	a := &s.state.Alarms[idx]
	switch p.Action {
	case "snooze":
		snoozeMin := a.SnoozeMin
		if snoozeMin <= 0 {
			snoozeMin = 9
		}
		a.SnoozedUntilUtc = now.Add(time.Duration(snoozeMin) * time.Minute).UTC().Unix()
		s.clearAlarmRingingLocked(a.ID)
	case "dismiss":
		a.SnoozedUntilUtc = 0
		if a.DaysBitmask == 0 {
			a.Enabled = false
		}
		s.clearAlarmRingingLocked(a.ID)
	default:
		s.mu.Unlock()
		return nil, fmt.Errorf("unknown alarm respond action: %s", p.Action)
	}
	a.UpdatedUtc = now.UTC().Unix()
	s.evaluateInhibitorLocked(now)
	_ = s.saveStateLocked()
	decorated := decorateAlarm(*a, s.isAlarmRingingLocked(a.ID), now, s.loc, s.holidays)
	s.mu.Unlock()

	s.audio.StopStream("alarm:" + targetID)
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	tmr, err := s.createTimerLocked(p.Label, p.DurationMs, autoStart, p.IsPreset, now, bootNow)
	if err != nil {
		s.mu.Unlock()
		return nil, err
	}
	s.evaluateInhibitorLocked(now)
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	tmr, stopAudio, err := s.controlTimerLocked(p.ID, p.Action, now, bootNow)
	if err != nil {
		s.mu.Unlock()
		return nil, err
	}
	s.evaluateInhibitorLocked(now)
	_ = s.saveStateLocked()
	s.mu.Unlock()
	if stopAudio {
		s.audio.StopStream("timer:" + p.ID)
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
			s.clearTimerRingingLocked(p.ID)
			continue
		}
		next = append(next, t)
	}
	s.state.Timers = next
	if deleted {
		s.evaluateInhibitorLocked(now)
		_ = s.saveStateLocked()
	}
	s.mu.Unlock()
	if stopAudio {
		s.audio.StopStream("timer:" + p.ID)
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
	bootNow := s.bootNowFor(now)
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
	snap := s.snapshotFocusLocked(now, bootNow)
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	snap, logReq, err := s.controlFocusLocked(p.Action, p.TaskLabel, now, bootNow)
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
	bootNow := s.bootNowFor(now)
	s.mu.Lock()
	sw, err := s.controlStopwatchLocked(p.Action, now, bootNow)
	s.mu.Unlock()
	if err != nil {
		return nil, err
	}
	s.publishStatus(now)
	return map[string]any{"stopwatch": sw}, nil
}
