// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"fmt"
	"sort"
	"time"
)

func timerRemaining(t Timer, now time.Time, bootNow time.Duration) time.Duration {
	if t.hasDeadline {
		rem := t.deadlineBoot - bootNow
		if rem < 0 {
			return 0
		}
		return rem
	}
	if t.EndsWallMs > 0 {
		remMs := t.EndsWallMs - now.UTC().UnixMilli()
		if remMs < 0 {
			return 0
		}
		return time.Duration(remMs) * time.Millisecond
	}
	if t.RemainingMs > 0 {
		return time.Duration(t.RemainingMs) * time.Millisecond
	}
	return 0
}

func (s *Service) snapshotTimersLocked(now time.Time, bootNow time.Duration) []Timer {
	out := make([]Timer, len(s.state.Timers))
	for i, t := range s.state.Timers {
		cp := t
		if cp.State == "running" {
			cp.RemainingMs = timerRemaining(cp, now, bootNow).Milliseconds()
		}
		out[i] = cp
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].SortOrder != out[j].SortOrder {
			return out[i].SortOrder < out[j].SortOrder
		}
		return out[i].ID < out[j].ID
	})
	return out
}

func (s *Service) createTimerLocked(label string, durationMs int64, autoStart, isPreset bool, now time.Time, bootNow time.Duration) (Timer, error) {
	if durationMs <= 0 {
		return Timer{}, fmt.Errorf("durationMs must be positive")
	}
	s.seq++
	t := Timer{
		ID:          fmt.Sprintf("tmr_%d", s.seq),
		Label:       label,
		DurationMs:  durationMs,
		RemainingMs: durationMs,
		State:       "idle",
		IsPreset:    isPreset,
		SortOrder:   len(s.state.Timers),
	}
	if autoStart {
		dur := time.Duration(durationMs) * time.Millisecond
		t.State = "running"
		t.deadlineBoot = bootNow + dur
		t.hasDeadline = true
		t.EndsWallMs = now.Add(dur).UTC().UnixMilli()
	}
	s.state.Timers = append(s.state.Timers, t)
	return t, nil
}

func (s *Service) clearTimerRingingLocked(id string) {
	delete(s.timerRingStart, id)
	if len(s.pendingExpiredTimers) > 0 {
		kept := s.pendingExpiredTimers[:0]
		for _, pt := range s.pendingExpiredTimers {
			if pt.ID != id {
				kept = append(kept, pt)
			}
		}
		s.pendingExpiredTimers = kept
	}
}

func (s *Service) controlTimerLocked(id, action string, now time.Time, bootNow time.Duration) (Timer, bool, error) {
	idx := -1
	for i := range s.state.Timers {
		if s.state.Timers[i].ID == id {
			idx = i
			break
		}
	}
	if idx < 0 {
		return Timer{}, false, fmt.Errorf("timer not found: %s", id)
	}
	t := &s.state.Timers[idx]
	stopAudio := false

	switch action {
	case "start":
		if t.State == "ringing" {
			stopAudio = true
			s.clearTimerRingingLocked(t.ID)
			t.RemainingMs = t.DurationMs
		} else if t.RemainingMs <= 0 {
			t.RemainingMs = t.DurationMs
		}
		if t.RemainingMs <= 0 {
			return *t, false, fmt.Errorf("timer has zero duration")
		}
		dur := time.Duration(t.RemainingMs) * time.Millisecond
		t.State = "running"
		t.deadlineBoot = bootNow + dur
		t.hasDeadline = true
		t.EndsWallMs = now.Add(dur).UTC().UnixMilli()

	case "pause":
		if t.State == "running" {
			rem := timerRemaining(*t, now, bootNow)
			t.RemainingMs = rem.Milliseconds()
			t.deadlineBoot = 0
			t.hasDeadline = false
			t.EndsWallMs = 0
			t.State = "paused"
		}

	case "reset":
		if t.State == "ringing" {
			stopAudio = true
			s.clearTimerRingingLocked(t.ID)
		}
		t.RemainingMs = t.DurationMs
		t.deadlineBoot = 0
		t.hasDeadline = false
		t.EndsWallMs = 0
		t.State = "idle"

	case "add60s":
		extra := int64(60_000)
		extraDur := time.Duration(extra) * time.Millisecond
		switch t.State {
		case "running":
			rem := timerRemaining(*t, now, bootNow) + extraDur
			t.deadlineBoot = bootNow + rem
			t.hasDeadline = true
			t.RemainingMs = rem.Milliseconds()
			t.DurationMs += extra
			t.EndsWallMs = now.Add(rem).UTC().UnixMilli()
		case "ringing":
			stopAudio = true
			s.clearTimerRingingLocked(t.ID)
			t.State = "running"
			t.RemainingMs = extra
			t.DurationMs += extra
			t.deadlineBoot = bootNow + extraDur
			t.hasDeadline = true
			t.EndsWallMs = now.Add(extraDur).UTC().UnixMilli()
		default:
			t.RemainingMs += extra
			t.DurationMs += extra
		}

	case "dismiss":
		if t.State == "ringing" {
			stopAudio = true
			s.clearTimerRingingLocked(t.ID)
		}
		t.RemainingMs = t.DurationMs
		t.deadlineBoot = 0
		t.hasDeadline = false
		t.EndsWallMs = 0
		t.State = "idle"

	default:
		return *t, false, fmt.Errorf("unknown timer action: %s", action)
	}
	return *t, stopAudio, nil
}

func (s *Service) checkTimersLocked(now time.Time, bootNow time.Duration) []Timer {
	var expired []Timer
	nowMs := now.UTC().UnixMilli()
	for i := range s.state.Timers {
		t := &s.state.Timers[i]
		if t.State != "running" {
			continue
		}
		due := false
		if t.hasDeadline {
			due = bootNow >= t.deadlineBoot
		} else if t.EndsWallMs > 0 {
			due = nowMs >= t.EndsWallMs
		}
		if due {
			t.RemainingMs = 0
			t.deadlineBoot = 0
			t.hasDeadline = false
			t.EndsWallMs = 0
			t.State = "ringing"
			s.timerRingStart[t.ID] = now
			expired = append(expired, *t)
		} else {
			t.RemainingMs = timerRemaining(*t, now, bootNow).Milliseconds()
		}
	}
	return expired
}

func (s *Service) checkTimerTimeoutsLocked(now time.Time) []string {
	var timedOut []string
	for id, started := range s.timerRingStart {
		if now.Sub(started) < s.maxRingDuration {
			continue
		}
		delete(s.timerRingStart, id)
		for i := range s.state.Timers {
			if s.state.Timers[i].ID == id && s.state.Timers[i].State == "ringing" {
				s.state.Timers[i].State = "idle"
				s.state.Timers[i].RemainingMs = s.state.Timers[i].DurationMs
				s.state.Timers[i].EndsWallMs = 0
				s.state.Timers[i].deadlineBoot = 0
				s.state.Timers[i].hasDeadline = false
				break
			}
		}
		timedOut = append(timedOut, id)
	}
	return timedOut
}

func (s *Service) hasRunningTimerLocked() bool {
	for _, t := range s.state.Timers {
		if t.State == "running" {
			return true
		}
	}
	return false
}
