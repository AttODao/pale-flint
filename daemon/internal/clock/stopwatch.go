// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"fmt"
	"time"
)

func (s *Service) currentStopwatchElapsedLocked(bootNow time.Duration) time.Duration {
	sw := &s.state.Stopwatch
	if !sw.Running || !sw.hasAnchor {
		return sw.accumulated
	}
	d := bootNow - sw.anchorBoot
	if d < 0 {
		d = 0
	}
	return sw.accumulated + d
}

// TagLapExtrema marks the shortest and longest laps when at least 3 laps exist.
func TagLapExtrema(laps []StopwatchLap) []StopwatchLap {
	out := make([]StopwatchLap, len(laps))
	copy(out, laps)
	for i := range out {
		out[i].IsFastest = false
		out[i].IsSlowest = false
	}
	if len(out) < 3 {
		return out
	}
	minIdx, maxIdx := 0, 0
	for i := 1; i < len(out); i++ {
		if out[i].LapMs < out[minIdx].LapMs {
			minIdx = i
		}
		if out[i].LapMs > out[maxIdx].LapMs {
			maxIdx = i
		}
	}
	if out[minIdx].LapMs != out[maxIdx].LapMs {
		out[minIdx].IsFastest = true
		out[maxIdx].IsSlowest = true
	}
	return out
}

func (s *Service) snapshotStopwatchLocked(bootNow time.Duration) StopwatchState {
	sw := &s.state.Stopwatch
	elapsed := s.currentStopwatchElapsedLocked(bootNow)
	activeLap := elapsed - sw.lapStartAccum
	if activeLap < 0 {
		activeLap = 0
	}
	laps := TagLapExtrema(sw.Laps)
	var startedMs int64
	if sw.Running && !sw.startedWallRef.IsZero() {
		startedMs = sw.startedWallRef.UTC().UnixMilli()
	}
	return StopwatchState{
		Running:       sw.Running,
		ElapsedMs:     elapsed.Milliseconds(),
		ActiveLapMs:   activeLap.Milliseconds(),
		StartedWallMs: startedMs,
		Laps:          laps,
	}
}

func (s *Service) controlStopwatchLocked(action string, now time.Time, bootNow time.Duration) (StopwatchState, error) {
	sw := &s.state.Stopwatch
	switch action {
	case "start":
		if !sw.Running {
			sw.Running = true
			sw.anchorBoot = bootNow
			sw.hasAnchor = true
			sw.startedWallRef = now.Add(-sw.accumulated)
		}

	case "stop", "pause":
		if sw.Running {
			sw.accumulated = s.currentStopwatchElapsedLocked(bootNow)
			sw.Running = false
			sw.anchorBoot = 0
			sw.hasAnchor = false
			sw.startedWallRef = time.Time{}
		}

	case "lap":
		elapsed := s.currentStopwatchElapsedLocked(bootNow)
		lapDur := elapsed - sw.lapStartAccum
		if lapDur < 0 {
			lapDur = 0
		}
		var deltaMs int64
		if len(sw.Laps) > 0 {
			deltaMs = lapDur.Milliseconds() - sw.Laps[len(sw.Laps)-1].LapMs
		}
		sw.Laps = append(sw.Laps, StopwatchLap{
			Index:   len(sw.Laps) + 1,
			LapMs:   lapDur.Milliseconds(),
			TotalMs: elapsed.Milliseconds(),
			DeltaMs: deltaMs,
		})
		sw.lapStartAccum = elapsed
		sw.Laps = TagLapExtrema(sw.Laps)

	case "reset":
		sw.Running = false
		sw.accumulated = 0
		sw.lapStartAccum = 0
		sw.anchorBoot = 0
		sw.hasAnchor = false
		sw.startedWallRef = time.Time{}
		sw.Laps = []StopwatchLap{}

	default:
		return s.snapshotStopwatchLocked(bootNow), fmt.Errorf("unknown stopwatch action: %s", action)
	}
	return s.snapshotStopwatchLocked(bootNow), nil
}
