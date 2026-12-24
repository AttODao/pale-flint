// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"fmt"
	"time"
)

type focusLogRequest struct {
	Summary  string
	Start    time.Time
	End      time.Time
	SourceID string
}

func focusRemaining(f FocusState, now time.Time, bootNow time.Duration) time.Duration {
	if f.hasDeadline {
		rem := f.deadlineBoot - bootNow
		if rem < 0 {
			return 0
		}
		return rem
	}
	if f.EndsWallMs > 0 {
		remMs := f.EndsWallMs - now.UTC().UnixMilli()
		if remMs < 0 {
			return 0
		}
		return time.Duration(remMs) * time.Millisecond
	}
	if f.RemainingMs > 0 {
		return time.Duration(f.RemainingMs) * time.Millisecond
	}
	return 0
}

func (s *Service) ensureFocusDefaultsLocked(now time.Time) {
	f := &s.state.Focus
	if f.Phase == "" {
		f.Phase = "idle"
	}
	if f.WorkMin <= 0 {
		f.WorkMin = 25
	}
	if f.ShortBreakMin <= 0 {
		f.ShortBreakMin = 5
	}
	if f.LongBreakMin <= 0 {
		f.LongBreakMin = 15
	}
	if f.CycleTarget <= 0 {
		f.CycleTarget = 4
	}
	if f.CycleIndex <= 0 {
		f.CycleIndex = 1
	}
	if f.AutoLogSourceID == "" {
		f.AutoLogSourceID = "local-focus"
	}
	today := now.In(s.loc).Format("2006-01-02")
	if f.TodayDate != today {
		f.TodayDate = today
		f.TodayFocusMinutes = 0
		f.TodayFocusBlocks = 0
	}
	f.FocusDndActive = (f.Phase == "work" && !f.Paused && f.AutoDnd)
}

func (s *Service) snapshotFocusLocked(now time.Time, bootNow time.Duration) FocusState {
	s.ensureFocusDefaultsLocked(now)
	cp := s.state.Focus
	if cp.Phase != "idle" && !cp.Paused {
		cp.RemainingMs = focusRemaining(cp, now, bootNow).Milliseconds()
	}
	cp.FocusDndActive = (cp.Phase == "work" && !cp.Paused && cp.AutoDnd)
	return cp
}

func (s *Service) phaseDurationLocked(phase string) time.Duration {
	switch phase {
	case "work":
		return time.Duration(s.state.Focus.WorkMin) * time.Minute
	case "short_break":
		return time.Duration(s.state.Focus.ShortBreakMin) * time.Minute
	case "long_break":
		return time.Duration(s.state.Focus.LongBreakMin) * time.Minute
	default:
		return 0
	}
}

func (s *Service) startFocusPhaseLocked(phase string, now time.Time, bootNow time.Duration) {
	f := &s.state.Focus
	dur := s.phaseDurationLocked(phase)
	f.Phase = phase
	f.Paused = false
	f.TotalMs = dur.Milliseconds()
	f.RemainingMs = dur.Milliseconds()
	f.PhaseStartedUtc = now.UTC().Unix()
	f.phaseStartWall = now
	f.deadlineBoot = bootNow + dur
	f.hasDeadline = true
	f.EndsWallMs = now.Add(dur).UTC().UnixMilli()
	f.FocusDndActive = (phase == "work" && f.AutoDnd)
}

func (s *Service) controlFocusLocked(action, taskLabel string, now time.Time, bootNow time.Duration) (FocusState, *focusLogRequest, error) {
	s.ensureFocusDefaultsLocked(now)
	f := &s.state.Focus
	if taskLabel != "" {
		f.TaskLabel = taskLabel
	}
	var logReq *focusLogRequest

	switch action {
	case "start":
		if f.Phase == "idle" {
			s.startFocusPhaseLocked("work", now, bootNow)
		} else if f.Paused {
			f.Paused = false
			if f.RemainingMs <= 0 {
				f.RemainingMs = s.phaseDurationLocked(f.Phase).Milliseconds()
			}
			dur := time.Duration(f.RemainingMs) * time.Millisecond
			f.deadlineBoot = bootNow + dur
			f.hasDeadline = true
			f.EndsWallMs = now.Add(dur).UTC().UnixMilli()
			f.FocusDndActive = (f.Phase == "work" && f.AutoDnd)
		}

	case "pause":
		if f.Phase != "idle" && !f.Paused {
			rem := focusRemaining(*f, now, bootNow)
			f.RemainingMs = rem.Milliseconds()
			f.deadlineBoot = 0
			f.hasDeadline = false
			f.EndsWallMs = 0
			f.Paused = true
			f.FocusDndActive = false
		}

	case "skipPhase":
		if f.Phase == "idle" {
			s.startFocusPhaseLocked("work", now, bootNow)
		} else {
			_, logReq = s.advanceFocusPhaseLocked(now, bootNow, false)
		}

	case "stop":
		f.Phase = "idle"
		f.Paused = false
		f.RemainingMs = 0
		f.TotalMs = 0
		f.PhaseStartedUtc = 0
		f.EndsWallMs = 0
		f.phaseStartWall = time.Time{}
		f.deadlineBoot = 0
		f.hasDeadline = false
		f.FocusDndActive = false

	default:
		return *f, nil, fmt.Errorf("unknown focus action: %s", action)
	}
	return s.snapshotFocusLocked(now, bootNow), logReq, nil
}

func (s *Service) advanceFocusPhaseLocked(now time.Time, bootNow time.Duration, completedNaturally bool) (changed bool, logReq *focusLogRequest) {
	f := &s.state.Focus
	switch f.Phase {
	case "work":
		if completedNaturally {
			f.TodayFocusMinutes += f.WorkMin
			f.TodayFocusBlocks++
			if f.AutoLog && f.WorkMin >= 5 {
				start := f.phaseStartWall
				if start.IsZero() && f.PhaseStartedUtc > 0 {
					start = time.Unix(f.PhaseStartedUtc, 0)
				}
				if start.IsZero() {
					start = now.Add(-time.Duration(f.WorkMin) * time.Minute)
				}
				logReq = &focusLogRequest{
					Summary:  f.TaskLabel,
					Start:    start,
					End:      now,
					SourceID: f.AutoLogSourceID,
				}
			}
		}
		if f.CycleIndex >= f.CycleTarget {
			s.startFocusPhaseLocked("long_break", now, bootNow)
		} else {
			s.startFocusPhaseLocked("short_break", now, bootNow)
		}
		return true, logReq

	case "short_break":
		f.CycleIndex++
		s.startFocusPhaseLocked("work", now, bootNow)
		return true, nil

	case "long_break":
		f.CycleIndex = 1
		s.startFocusPhaseLocked("work", now, bootNow)
		return true, nil

	default:
		return false, nil
	}
}

func (s *Service) checkFocusLocked(now time.Time, bootNow time.Duration) (changed bool, state FocusState, logReq *focusLogRequest) {
	s.ensureFocusDefaultsLocked(now)
	f := &s.state.Focus
	if f.Phase == "idle" || f.Paused {
		return false, *f, nil
	}
	due := false
	if f.hasDeadline {
		due = bootNow >= f.deadlineBoot
	} else if f.EndsWallMs > 0 {
		due = now.UTC().UnixMilli() >= f.EndsWallMs
	}
	if due {
		changed, logReq = s.advanceFocusPhaseLocked(now, bootNow, true)
		return changed, s.snapshotFocusLocked(now, bootNow), logReq
	}
	f.RemainingMs = focusRemaining(*f, now, bootNow).Milliseconds()
	return false, *f, nil
}
