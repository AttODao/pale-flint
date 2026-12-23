// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"fmt"
	"sort"
	"time"
)

const (
	AlarmGraceWindow = 15 * time.Minute
	WakeLockHorizon  = 14 * time.Hour
)

// ComputeNextOccurrence computes the next firing wall-clock time for alarm at or after now.
// Respects DaysBitmask (bit0=Sun..bit6=Sat; 0=one-shot), SkipOnceDate, and SkipJpHolidays.
// If a Japanese holiday causes an occurrence to be skipped (or falls within the next 10 days
// on a matching weekday), skippedHolidayDate and skippedHolidayName are populated.
func ComputeNextOccurrence(alarm Alarm, now time.Time, loc *time.Location, hc HolidayChecker) (next time.Time, skippedDate, skippedName string, ok bool) {
	if loc == nil {
		loc = time.Local
	}
	nowL := now.In(loc)

	if !alarm.Enabled {
		return time.Time{}, "", "", false
	}

	// If snoozed into the future, snooze time is the immediate next firing.
	if alarm.SnoozedUntilUtc > now.UTC().Unix() {
		snz := time.Unix(alarm.SnoozedUntilUtc, 0).In(loc)
		return snz, "", "", true
	}

	today := time.Date(nowL.Year(), nowL.Month(), nowL.Day(), alarm.Hour, alarm.Minute, 0, 0, loc)
	for offset := 0; offset <= 366; offset++ {
		cand := today.AddDate(0, 0, offset)
		// Must be strictly in the future (or within the current minute boundary only if not passed).
		if !cand.After(nowL) {
			continue
		}
		if alarm.DaysBitmask != 0 {
			bit := 1 << uint(cand.Weekday())
			if (alarm.DaysBitmask & bit) == 0 {
				continue
			}
		}
		dateKey := cand.Format("2006-01-02")
		if alarm.SkipOnceDate != "" && alarm.SkipOnceDate == dateKey {
			if alarm.DaysBitmask == 0 {
				return time.Time{}, "", "", false
			}
			continue
		}
		if alarm.SkipJpHolidays && hc != nil {
			if isHol, holName := hc.IsHoliday(dateKey); isHol {
				if skippedDate == "" {
					skippedDate = dateKey
					skippedName = holName
				}
				if alarm.DaysBitmask == 0 {
					return time.Time{}, skippedDate, skippedName, false
				}
				continue
			}
		}
		// Proactive 10-day lookahead for recurring alarms so UI can display upcoming holiday skips.
		if skippedDate == "" && alarm.SkipJpHolidays && alarm.DaysBitmask != 0 && hc != nil {
			for d := 1; d <= 10; d++ {
				look := today.AddDate(0, 0, offset+d)
				bit := 1 << uint(look.Weekday())
				if (alarm.DaysBitmask & bit) == 0 {
					continue
				}
				lk := look.Format("2006-01-02")
				if isHol, holName := hc.IsHoliday(lk); isHol {
					skippedDate = lk
					skippedName = holName
					break
				}
			}
		}
		return cand, skippedDate, skippedName, true
	}
	return time.Time{}, skippedDate, skippedName, false
}

func decorateAlarm(a Alarm, ringingID string, now time.Time, loc *time.Location, hc HolidayChecker) Alarm {
	if a.SnoozeMin <= 0 {
		a.SnoozeMin = 9
	}
	if a.FadeSec < 0 {
		a.FadeSec = 30
	}
	if a.SoundID == "" {
		a.SoundID = "mineral-pulse"
	}
	a.Ringing = (ringingID != "" && a.ID == ringingID)
	a.Snoozed = a.SnoozedUntilUtc > now.UTC().Unix()

	// Auto-clear expired skipOnceDate on display copy (persisted cleanup occurs in scheduler).
	if a.SkipOnceDate != "" {
		todayKey := now.In(loc).Format("2006-01-02")
		if a.SkipOnceDate < todayKey {
			a.SkipOnceDate = ""
		}
	}

	next, skDate, skName, ok := ComputeNextOccurrence(a, now, loc, hc)
	if ok {
		a.NextOccurrenceUtc = next.UTC().Unix()
		a.NextOccurrenceDate = next.In(loc).Format("2006-01-02")
	} else {
		a.NextOccurrenceUtc = 0
		a.NextOccurrenceDate = ""
	}
	a.SkippedHolidayDate = skDate
	a.SkippedHolidayName = skName
	return a
}

func pickNextAlarmSummary(alarms []Alarm, ringingID string, now time.Time, loc *time.Location, hc HolidayChecker) *AlarmSummary {
	decorated := make([]Alarm, 0, len(alarms))
	for _, a := range alarms {
		da := decorateAlarm(a, ringingID, now, loc, hc)
		if da.Enabled && da.NextOccurrenceUtc > 0 {
			decorated = append(decorated, da)
		}
	}
	if len(decorated) == 0 {
		return nil
	}
	sort.Slice(decorated, func(i, j int) bool {
		return decorated[i].NextOccurrenceUtc < decorated[j].NextOccurrenceUtc
	})
	first := decorated[0]
	return &AlarmSummary{
		ID:                 first.ID,
		Label:              first.Label,
		Hour:               first.Hour,
		Minute:             first.Minute,
		NextOccurrenceUtc:  first.NextOccurrenceUtc,
		Snoozed:            first.Snoozed,
		SnoozedUntilUtc:    first.SnoozedUntilUtc,
		SkippedHolidayName: first.SkippedHolidayName,
		SkipOnceDate:       first.SkipOnceDate,
	}
}

func newAlarmID(seq int64) string {
	return fmt.Sprintf("alm_%d", seq)
}

func clearPassedSkipOnce(alarms []Alarm, now time.Time, loc *time.Location) bool {
	changed := false
	nowL := now.In(loc)
	todayKey := nowL.Format("2006-01-02")
	for i := range alarms {
		sk := alarms[i].SkipOnceDate
		if sk == "" {
			continue
		}
		if sk < todayKey {
			alarms[i].SkipOnceDate = ""
			changed = true
			continue
		}
		if sk == todayKey {
			fireAt := time.Date(nowL.Year(), nowL.Month(), nowL.Day(), alarms[i].Hour, alarms[i].Minute, 0, 0, loc)
			if !nowL.Before(fireAt) {
				alarms[i].SkipOnceDate = ""
				changed = true
			}
		}
	}
	return changed
}
