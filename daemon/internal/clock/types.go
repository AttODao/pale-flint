// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import "time"

// HolidayChecker matches daemon/internal/calendar.HolidayChecker without creating a circular import.
type HolidayChecker interface {
	IsHoliday(dateYYYYMMDD string) (bool, string)
}

// FocusLogger matches daemon/internal/calendar.Service.LogFocusBlock.
type FocusLogger interface {
	LogFocusBlock(summary string, start, end time.Time, sourceID string) error
}

// Capabilities reports hardware suspend-wake capability and live charging wake-lock state.
type Capabilities struct {
	WakeFromSuspendSupported bool   `json:"wakeFromSuspendSupported"` // false on attopad, true on attodesk
	DeviceProfile            string `json:"deviceProfile"`            // "attopad" | "desktop"
	OnExternalPower          bool   `json:"onExternalPower"`          // USB-C / AC connected
	ChargingWakeLockEnabled  bool   `json:"chargingWakeLockEnabled"`  // user setting
	SleepInhibitorActive     bool   `json:"sleepInhibitorActive"`     // live logind fd held
}

// WorldCity represents a saved timezone entry in the World Clock workspace.
type WorldCity struct {
	ID        string `json:"id"`
	TZID      string `json:"tzid"`
	LabelJa   string `json:"labelJa"`
	LabelEn   string `json:"labelEn"`
	SortOrder int    `json:"sortOrder"`
	OffsetMin int    `json:"offsetMin"`
	TzAbbr    string `json:"tzAbbr,omitempty"`
	IsDst     bool   `json:"isDst"`
}

// Alarm represents a persistent recurring or one-shot alarm with holiday-skip support.
type Alarm struct {
	ID                 string `json:"id"`
	Enabled            bool   `json:"enabled"`
	Hour               int    `json:"hour"`
	Minute             int    `json:"minute"`
	DaysBitmask        int    `json:"daysBitmask"` // bit0=Sun .. bit6=Sat; 0 = one-shot
	Label              string `json:"label"`
	SnoozeMin          int    `json:"snoozeMin"`
	FadeSec            int    `json:"fadeSec"`
	SoundID            string `json:"soundId"`
	SkipJpHolidays     bool   `json:"skipJpHolidays"`
	SkipOnceDate       string `json:"skipOnceDate,omitempty"` // YYYY-MM-DD
	SnoozedUntilUtc    int64  `json:"snoozedUntilUtc,omitempty"`
	UpdatedUtc         int64  `json:"updatedUtc"`
	NextOccurrenceUtc  int64  `json:"nextOccurrenceUtc,omitempty"`
	NextOccurrenceDate string `json:"nextOccurrenceDate,omitempty"`
	SkippedHolidayDate string `json:"skippedHolidayDate,omitempty"`
	SkippedHolidayName string `json:"skippedHolidayName,omitempty"`
	Ringing            bool   `json:"ringing,omitempty"`
	Snoozed            bool   `json:"snoozed,omitempty"`
}

// AlarmSummary is a compact representation included in StatusSnapshot.
type AlarmSummary struct {
	ID                 string `json:"id"`
	Label              string `json:"label"`
	Hour               int    `json:"hour"`
	Minute             int    `json:"minute"`
	NextOccurrenceUtc  int64  `json:"nextOccurrenceUtc"`
	Snoozed            bool   `json:"snoozed,omitempty"`
	SnoozedUntilUtc    int64  `json:"snoozedUntilUtc,omitempty"`
	SkippedHolidayName string `json:"skippedHolidayName,omitempty"`
	SkipOnceDate       string `json:"skipOnceDate,omitempty"`
}

// Timer represents a concurrent countdown timer backed by CLOCK_BOOTTIME / wall-clock deadlines.
type Timer struct {
	ID           string `json:"id"`
	Label        string `json:"label"`
	DurationMs   int64  `json:"durationMs"`
	RemainingMs  int64  `json:"remainingMs"`
	EndsWallMs   int64  `json:"endsWallMs,omitempty"` // wall-clock completion unix ms when running
	State        string `json:"state"`                // "idle" | "running" | "paused" | "ringing"
	IsPreset     bool   `json:"isPreset,omitempty"`
	SortOrder    int    `json:"sortOrder"`
	deadlineBoot time.Duration
	hasDeadline  bool
}

// FocusState represents the integrated Pomodoro Focus session state.
type FocusState struct {
	TaskLabel         string `json:"taskLabel"`
	Phase             string `json:"phase"` // "idle" | "work" | "short_break" | "long_break"
	WorkMin           int    `json:"workMin"`
	ShortBreakMin     int    `json:"shortBreakMin"`
	LongBreakMin      int    `json:"longBreakMin"`
	CycleIndex        int    `json:"cycleIndex"`
	CycleTarget       int    `json:"cycleTarget"`
	PhaseStartedUtc   int64  `json:"phaseStartedUtc,omitempty"`
	EndsWallMs        int64  `json:"endsWallMs,omitempty"`
	RemainingMs       int64  `json:"remainingMs"`
	TotalMs           int64  `json:"totalMs"`
	Paused            bool   `json:"paused"`
	AutoDnd           bool   `json:"autoDnd"`
	FocusDndActive    bool   `json:"focusDndActive"`
	AutoLog           bool   `json:"autoLog"`
	AutoLogSourceID   string `json:"autoLogSourceId"`
	TodayDate         string `json:"todayDate"`
	TodayFocusMinutes int    `json:"todayFocusMinutes"`
	TodayFocusBlocks  int    `json:"todayFocusBlocks"`
	phaseStartWall    time.Time
	deadlineBoot      time.Duration
	hasDeadline       bool
}

// StopwatchLap records a single completed lap entry.
type StopwatchLap struct {
	Index     int   `json:"index"`
	LapMs     int64 `json:"lapMs"`
	TotalMs   int64 `json:"totalMs"`
	DeltaMs   int64 `json:"deltaMs"`
	IsFastest bool  `json:"isFastest,omitempty"`
	IsSlowest bool  `json:"isSlowest,omitempty"`
}

// StopwatchState captures the CLOCK_BOOTTIME chronograph and lap ledger.
type StopwatchState struct {
	Running        bool           `json:"running"`
	ElapsedMs      int64          `json:"elapsedMs"`
	ActiveLapMs    int64          `json:"activeLapMs"`
	StartedWallMs  int64          `json:"startedWallMs,omitempty"`
	Laps           []StopwatchLap `json:"laps"`
	accumulated    time.Duration
	lapStartAccum  time.Duration
	anchorBoot     time.Duration
	hasAnchor      bool
	startedWallRef time.Time
}

// StatusSnapshot is returned by clock.getStatus and emitted on clock.statusChanged.
type StatusSnapshot struct {
	Capabilities      Capabilities   `json:"capabilities"`
	LocalTz           string         `json:"localTz"`
	LocalOffsetMin    int            `json:"localOffsetMin"`
	WorldCities       []WorldCity    `json:"worldCities,omitempty"`
	NextAlarm         *AlarmSummary  `json:"nextAlarm,omitempty"`
	RingingAlarmID    string         `json:"ringingAlarmId,omitempty"`
	RingingAlarmLabel string         `json:"ringingAlarmLabel,omitempty"`
	ActiveTimers      []Timer        `json:"activeTimers"`
	Focus             FocusState     `json:"focus"`
	Stopwatch         StopwatchState `json:"stopwatch"`
	StandByActive     bool           `json:"standByActive"`
	NightDim          bool           `json:"nightDim"`
	FocusDndActive    bool           `json:"focusDndActive"`
	ServerNowUtcMs    int64          `json:"serverNowUtcMs"`
}
