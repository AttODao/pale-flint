// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"fmt"
	"sort"
	"time"
)

func (s *Service) snapshotTimersLocked(now time.Time) []Timer {
	out := make([]Timer, len(s.state.Timers))
	for i, t := range s.state.Timers {
		cp := t
		if cp.State == "running" && !cp.deadlineMono.IsZero() {
			rem := cp.deadlineMono.Sub(now)
			if rem <= 0 {
				cp.RemainingMs = 0
			} else {
				cp.RemainingMs = rem.Milliseconds()
			}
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

func (s *Service) createTimerLocked(label string, durationMs int64, autoStart, isPreset bool, now time.Time) (Timer, error) {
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
		t.State = "running"
		t.deadlineMono = now.Add(time.Duration(durationMs) * time.Millisecond)
		t.EndsWallMs = now.Add(time.Duration(durationMs) * time.Millisecond).UTC().UnixMilli()
	}
	s.state.Timers = append(s.state.Timers, t)
	return t, nil
}

func (s *Service) controlTimerLocked(id, action string, now time.Time) (Timer, bool, error) {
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
		if t.RemainingMs <= 0 {
			t.RemainingMs = t.DurationMs
		}
		if t.RemainingMs <= 0 {
			return *t, false, fmt.Errorf("timer has zero duration")
		}
		t.State = "running"
		dur := time.Duration(t.RemainingMs) * time.Millisecond
		t.deadlineMono = now.Add(dur)
		t.EndsWallMs = now.Add(dur).UTC().UnixMilli()

	case "pause":
		if t.State == "running" {
			rem := t.deadlineMono.Sub(now)
			if rem < 0 {
				rem = 0
			}
			t.RemainingMs = rem.Milliseconds()
			t.deadlineMono = time.Time{}
			t.EndsWallMs = 0
			t.State = "paused"
		}

	case "reset":
		if t.State == "ringing" {
			stopAudio = true
		}
		t.RemainingMs = t.DurationMs
		t.deadlineMono = time.Time{}
		t.EndsWallMs = 0
		t.State = "idle"

	case "add60s":
		extra := int64(60_000)
		switch t.State {
		case "running":
			t.deadlineMono = t.deadlineMono.Add(time.Duration(extra) * time.Millisecond)
			t.RemainingMs = maxInt64(0, t.deadlineMono.Sub(now).Milliseconds())
			t.DurationMs += extra
			t.EndsWallMs = now.Add(time.Duration(t.RemainingMs) * time.Millisecond).UTC().UnixMilli()
		case "ringing":
			stopAudio = true
			t.State = "running"
			t.RemainingMs = extra
			t.DurationMs += extra
			dur := time.Duration(extra) * time.Millisecond
			t.deadlineMono = now.Add(dur)
			t.EndsWallMs = now.Add(dur).UTC().UnixMilli()
		default:
			t.RemainingMs += extra
			t.DurationMs += extra
		}

	case "dismiss":
		if t.State == "ringing" {
			stopAudio = true
		}
		t.RemainingMs = t.DurationMs
		t.deadlineMono = time.Time{}
		t.EndsWallMs = 0
		t.State = "idle"

	default:
		return *t, false, fmt.Errorf("unknown timer action: %s", action)
	}
	return *t, stopAudio, nil
}

func (s *Service) checkTimersLocked(now time.Time) []Timer {
	var expired []Timer
	for i := range s.state.Timers {
		t := &s.state.Timers[i]
		if t.State != "running" || t.deadlineMono.IsZero() {
			continue
		}
		if !now.Before(t.deadlineMono) {
			t.RemainingMs = 0
			t.deadlineMono = time.Time{}
			t.EndsWallMs = 0
			t.State = "ringing"
			expired = append(expired, *t)
		} else {
			t.RemainingMs = t.deadlineMono.Sub(now).Milliseconds()
		}
	}
	return expired
}

func (s *Service) hasRunningTimerLocked() bool {
	for _, t := range s.state.Timers {
		if t.State == "running" {
			return true
		}
	}
	return false
}

func maxInt64(a, b int64) int64 {
	if a > b {
		return a
	}
	return b
}
