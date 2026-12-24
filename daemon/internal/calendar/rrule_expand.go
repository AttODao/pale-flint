// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"sort"
	"strconv"
	"strings"
	"time"
)

type byDaySpec struct {
	Ord     int // 0 means any occurrence in month/year
	Weekday time.Weekday
}

type parsedRRule struct {
	Freq       string // "DAILY" | "WEEKLY" | "MONTHLY" | "YEARLY"
	Interval   int
	Count      int // 0 means unbounded
	HasCount   bool
	Until      time.Time
	HasUntil   bool
	ByDay      []byDaySpec
	ByMonthDay []int
	ByMonth    []int
	Wkst       time.Weekday
}

var icsWeekdayMap = map[string]time.Weekday{
	"SU": time.Sunday,
	"MO": time.Monday,
	"TU": time.Tuesday,
	"WE": time.Wednesday,
	"TH": time.Thursday,
	"FR": time.Friday,
	"SA": time.Saturday,
}

func parseRRule(raw string) (parsedRRule, bool) {
	r := parsedRRule{
		Interval: 1,
		Wkst:     time.Monday,
	}
	if hasControlChars(raw) {
		return r, false
	}
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return r, false
	}
	trimmed = strings.TrimPrefix(strings.ToUpper(trimmed), "RRULE:")
	trimmed = strings.TrimSuffix(trimmed, ";")
	if trimmed == "" {
		return r, false
	}
	parts := strings.Split(trimmed, ";")
	for _, part := range parts {
		part = strings.TrimSpace(part)
		if part == "" {
			return r, false
		}
		kv := strings.SplitN(part, "=", 2)
		if len(kv) != 2 || kv[0] == "" || kv[1] == "" {
			return r, false
		}
		k, v := kv[0], kv[1]
		switch k {
		case "FREQ":
			switch v {
			case "DAILY", "WEEKLY", "MONTHLY", "YEARLY":
				r.Freq = v
			default:
				return r, false
			}
		case "INTERVAL":
			n, err := strconv.Atoi(v)
			if err != nil || n <= 0 {
				return r, false
			}
			r.Interval = n
		case "COUNT":
			n, err := strconv.Atoi(v)
			if err != nil || n <= 0 {
				return r, false
			}
			r.Count = n
			r.HasCount = true
		case "UNTIL":
			if len(v) == 8 && isAllDigits(v) {
				t, err := time.ParseInLocation("20060102", v, time.UTC)
				if err != nil {
					return r, false
				}
				r.Until = t.Add(23*time.Hour + 59*time.Minute + 59*time.Second)
				r.HasUntil = true
			} else if strings.HasSuffix(v, "Z") {
				t, err := time.ParseInLocation("20060102T150405Z", v, time.UTC)
				if err != nil {
					return r, false
				}
				r.Until = t
				r.HasUntil = true
			} else {
				t, err := time.ParseInLocation("20060102T150405", v, time.UTC)
				if err != nil {
					return r, false
				}
				r.Until = t
				r.HasUntil = true
			}
		case "BYDAY":
			for _, tok := range strings.Split(v, ",") {
				tok = strings.TrimSpace(tok)
				if len(tok) < 2 {
					return r, false
				}
				wd, ok := icsWeekdayMap[tok[len(tok)-2:]]
				if !ok {
					return r, false
				}
				ord := 0
				if len(tok) > 2 {
					n, err := strconv.Atoi(tok[:len(tok)-2])
					if err != nil || n == 0 || n < -53 || n > 53 {
						return r, false
					}
					ord = n
				}
				r.ByDay = append(r.ByDay, byDaySpec{Ord: ord, Weekday: wd})
			}
		case "BYMONTHDAY":
			for _, tok := range strings.Split(v, ",") {
				n, err := strconv.Atoi(strings.TrimSpace(tok))
				if err != nil || n == 0 || n < -31 || n > 31 {
					return r, false
				}
				r.ByMonthDay = append(r.ByMonthDay, n)
			}
		case "BYMONTH":
			for _, tok := range strings.Split(v, ",") {
				n, err := strconv.Atoi(strings.TrimSpace(tok))
				if err != nil || n < 1 || n > 12 {
					return r, false
				}
				r.ByMonth = append(r.ByMonth, n)
			}
		case "WKST":
			wd, ok := icsWeekdayMap[v]
			if !ok {
				return r, false
			}
			r.Wkst = wd
		default:
			return r, false
		}
	}
	if r.Freq == "" {
		return r, false
	}
	return r, true
}

func eventDuration(ev Event) int64 {
	if ev.DTEndUtc > ev.DTStartUtc {
		return ev.DTEndUtc - ev.DTStartUtc
	}
	if ev.AllDay {
		return 86400
	}
	return 3600
}

func matchesExDate(start time.Time, allDay bool, exSet map[string]struct{}, exDates map[string]struct{}) bool {
	if len(exSet) == 0 && len(exDates) == 0 {
		return false
	}
	utcKey := start.UTC().Format("20060102T150405Z")
	if _, ok := exSet[utcKey]; ok {
		return true
	}
	dateKey := start.Format("2006-01-02")
	if allDay {
		if _, ok := exDates[dateKey]; ok {
			return true
		}
	}
	if _, ok := exDates[dateKey]; ok {
		// Also handle date-only EXDATE matching a timed event on that date.
		return true
	}
	return false
}

func buildExDateSets(exdates []string) (exactUTC map[string]struct{}, dateOnly map[string]struct{}) {
	exactUTC = make(map[string]struct{})
	dateOnly = make(map[string]struct{})
	for _, ex := range exdates {
		ex = strings.TrimSpace(ex)
		if ex == "" {
			continue
		}
		if len(ex) == 10 && ex[4] == '-' && ex[7] == '-' {
			dateOnly[ex] = struct{}{}
			continue
		}
		if len(ex) == 8 && isAllDigits(ex) {
			dateOnly[ex[:4]+"-"+ex[4:6]+"-"+ex[6:8]] = struct{}{}
			continue
		}
		if t, _, allDay, ok := ParseICSDateTime(ex, nil); ok {
			if allDay {
				dateOnly[t.Format("2006-01-02")] = struct{}{}
			} else {
				exactUTC[t.UTC().Format("20060102T150405Z")] = struct{}{}
			}
		} else {
			exactUTC[ex] = struct{}{}
		}
	}
	return exactUTC, dateOnly
}

func occurrenceToDTO(ev Event, colorToken string, startUtc, endUtc int64) Occurrence {
	tzid := ev.TZID
	if tzid == "" {
		tzid = DefaultTZID
	}
	loc := resolveLocation(tzid)
	sLocal := time.Unix(startUtc, 0).In(loc)
	eLocal := time.Unix(endUtc, 0).In(loc)

	dateStr := sLocal.Format("2006-01-02")
	endDateStr := dateStr
	startTimeStr := ""
	endTimeStr := ""
	if ev.AllDay {
		// DTEND is exclusive for RFC 5545 VALUE=DATE; show inclusive end date.
		inclusiveEnd := eLocal.AddDate(0, 0, -1)
		if !inclusiveEnd.Before(sLocal) {
			endDateStr = inclusiveEnd.Format("2006-01-02")
		}
	} else {
		endDateStr = eLocal.Format("2006-01-02")
		startTimeStr = sLocal.Format("15:04")
		endTimeStr = eLocal.Format("15:04")
	}

	return Occurrence{
		SourceID:     ev.SourceID,
		UID:          ev.UID,
		RecurrenceID: ev.RecurrenceID,
		Summary:      ev.Summary,
		Location:     ev.Location,
		Description:  ev.Description,
		ColorToken:   NormalizeColorToken(colorToken, "steelBlue"),
		StartUtc:     startUtc,
		EndUtc:       endUtc,
		TZID:         tzid,
		AllDay:       ev.AllDay,
		Date:         dateStr,
		EndDate:      endDateStr,
		StartTime:    startTimeStr,
		EndTime:      endTimeStr,
		Transp:       ev.Transp,
		DirtyState:   ev.DirtyState,
		HasConflict:  ev.DirtyState == "conflict",
		RRULE:        ev.RRULE,
		VAlarms:      ev.VAlarms,
	}
}

func intersectsRange(occStart, occEnd, rangeStart, rangeEnd int64) bool {
	if occEnd <= occStart {
		return occStart >= rangeStart && occStart < rangeEnd
	}
	return occEnd > rangeStart && occStart < rangeEnd
}

// ExpandEventOccurrences expands a master Event (plus any RECURRENCE-ID overrides for the same UID)
// into concrete Occurrence entries intersecting [rangeStartUtc, rangeEndUtc).
func ExpandEventOccurrences(master Event, overrides []Event, colorToken string, rangeStartUtc, rangeEndUtc int64) []Occurrence {
	if rangeEndUtc <= rangeStartUtc {
		return nil
	}
	overrideByKey := make(map[string]Event, len(overrides))
	for _, ov := range overrides {
		overrideByKey[ov.RecurrenceID] = ov
	}
	usedOverrides := make(map[string]bool, len(overrides))

	appendOverride := func(out []Occurrence, ov Event) []Occurrence {
		if ov.DirtyState == "delete" {
			return out
		}
		ovEnd := ov.DTEndUtc
		if ovEnd <= ov.DTStartUtc {
			ovEnd = ov.DTStartUtc + eventDuration(ov)
		}
		if intersectsRange(ov.DTStartUtc, ovEnd, rangeStartUtc, rangeEndUtc) {
			out = append(out, occurrenceToDTO(ov, colorToken, ov.DTStartUtc, ovEnd))
		}
		return out
	}

	var out []Occurrence
	if master.DirtyState == "delete" {
		return nil
	}

	dur := eventDuration(master)
	if strings.TrimSpace(master.RRULE) == "" {
		if intersectsRange(master.DTStartUtc, master.DTStartUtc+dur, rangeStartUtc, rangeEndUtc) {
			out = append(out, occurrenceToDTO(master, colorToken, master.DTStartUtc, master.DTStartUtc+dur))
		}
		for _, ov := range overrides {
			out = appendOverride(out, ov)
		}
		return out
	}

	rule, ok := parseRRule(master.RRULE)
	if !ok {
		if intersectsRange(master.DTStartUtc, master.DTStartUtc+dur, rangeStartUtc, rangeEndUtc) {
			out = append(out, occurrenceToDTO(master, colorToken, master.DTStartUtc, master.DTStartUtc+dur))
		}
		return out
	}

	loc := resolveLocation(master.TZID)
	dtStart := time.Unix(master.DTStartUtc, 0).In(loc)
	exactEx, dateEx := buildExDateSets(master.ExDates)

	const maxIterations = 10000
	emittedCount := 0 // counts non-excluded generated instances for COUNT

	checkCandidate := func(cand time.Time) bool {
		// Returns true when expansion should terminate (COUNT or UNTIL reached or past rangeEnd).
		if rule.HasUntil && cand.UTC().After(rule.Until.UTC()) {
			return true
		}
		if cand.Unix() >= rangeEndUtc {
			return true
		}
		if rule.HasCount && emittedCount >= rule.Count {
			return true
		}
		if cand.Before(dtStart) {
			return false
		}
		emittedCount++

		if matchesExDate(cand, master.AllDay, exactEx, dateEx) {
			return false
		}

		utcKey := cand.UTC().Format("20060102T150405Z")
		dateKey := cand.Format("2006-01-02")
		if ov, exists := overrideByKey[utcKey]; exists {
			usedOverrides[ov.RecurrenceID] = true
			out = appendOverride(out, ov)
			return false
		}
		if ov, exists := overrideByKey[dateKey]; exists {
			usedOverrides[ov.RecurrenceID] = true
			out = appendOverride(out, ov)
			return false
		}

		occStart := cand.Unix()
		occEnd := occStart + dur
		if intersectsRange(occStart, occEnd, rangeStartUtc, rangeEndUtc) {
			out = append(out, occurrenceToDTO(master, colorToken, occStart, occEnd))
		}
		return false
	}

	hour, min, sec := dtStart.Clock()
	switch rule.Freq {
	case "DAILY":
		for i := 0; i < maxIterations; i++ {
			cand := time.Date(dtStart.Year(), dtStart.Month(), dtStart.Day()+i*rule.Interval, hour, min, sec, 0, loc)
			if checkCandidate(cand) {
				break
			}
		}

	case "WEEKLY":
		targetDays := make(map[time.Weekday]bool)
		if len(rule.ByDay) == 0 {
			targetDays[dtStart.Weekday()] = true
		} else {
			for _, bd := range rule.ByDay {
				targetDays[bd.Weekday] = true
			}
		}
		// Align weekStart to rule.Wkst.
		weekOffset := (int(dtStart.Weekday()) - int(rule.Wkst) + 7) % 7
		firstWeekStart := time.Date(dtStart.Year(), dtStart.Month(), dtStart.Day()-weekOffset, hour, min, sec, 0, loc)
		stop := false
		for w := 0; w < maxIterations && !stop; w++ {
			ws := firstWeekStart.AddDate(0, 0, w*rule.Interval*7)
			for d := 0; d < 7; d++ {
				cand := time.Date(ws.Year(), ws.Month(), ws.Day()+d, hour, min, sec, 0, loc)
				if !targetDays[cand.Weekday()] {
					continue
				}
				if checkCandidate(cand) {
					stop = true
					break
				}
			}
		}

	case "MONTHLY":
		stop := false
		for m := 0; m < maxIterations && !stop; m++ {
			// Compute target year/month without Go's day-overflow drift (e.g., Jan 31 + 1 month != Mar 3).
			totalMonth := int(dtStart.Month()) - 1 + m*rule.Interval
			y := dtStart.Year() + totalMonth/12
			mo := time.Month(totalMonth%12 + 1)
			daysInMonth := time.Date(y, mo+1, 0, 0, 0, 0, 0, loc).Day()

			var days []int
			switch {
			case len(rule.ByMonthDay) > 0:
				days = resolveMonthDays(daysInMonth, rule.ByMonthDay)
			case len(rule.ByDay) > 0:
				days = resolveByDayInMonth(y, mo, daysInMonth, rule.ByDay, loc)
			default:
				if dtStart.Day() <= daysInMonth {
					days = []int{dtStart.Day()}
				}
			}
			for _, day := range days {
				cand := time.Date(y, mo, day, hour, min, sec, 0, loc)
				if checkCandidate(cand) {
					stop = true
					break
				}
			}
			if time.Date(y, mo, 1, 0, 0, 0, 0, loc).Unix() >= rangeEndUtc {
				break
			}
		}

	case "YEARLY":
		stop := false
		for yi := 0; yi < maxIterations && !stop; yi++ {
			y := dtStart.Year() + yi*rule.Interval
			months := rule.ByMonth
			if len(months) == 0 {
				months = []int{int(dtStart.Month())}
			}
			sort.Ints(months)
			for _, moInt := range months {
				mo := time.Month(moInt)
				daysInMonth := time.Date(y, mo+1, 0, 0, 0, 0, 0, loc).Day()
				var days []int
				switch {
				case len(rule.ByMonthDay) > 0:
					days = resolveMonthDays(daysInMonth, rule.ByMonthDay)
				case len(rule.ByDay) > 0:
					days = resolveByDayInMonth(y, mo, daysInMonth, rule.ByDay, loc)
				default:
					if dtStart.Day() <= daysInMonth {
						days = []int{dtStart.Day()}
					}
				}
				for _, day := range days {
					cand := time.Date(y, mo, day, hour, min, sec, 0, loc)
					if checkCandidate(cand) {
						stop = true
						break
					}
				}
				if stop {
					break
				}
			}
			if time.Date(y, time.January, 1, 0, 0, 0, 0, loc).Unix() >= rangeEndUtc {
				break
			}
		}
	}

	// Emit any override whose original instance wasn't matched (e.g., original outside rangeEnd, moved into range).
	for _, ov := range overrides {
		if !usedOverrides[ov.RecurrenceID] {
			out = appendOverride(out, ov)
		}
	}

	sort.Slice(out, func(i, j int) bool {
		if out[i].StartUtc != out[j].StartUtc {
			return out[i].StartUtc < out[j].StartUtc
		}
		if out[i].AllDay != out[j].AllDay {
			return out[i].AllDay
		}
		return out[i].Summary < out[j].Summary
	})
	return out
}

func resolveMonthDays(daysInMonth int, specs []int) []int {
	seen := make(map[int]bool)
	var out []int
	for _, s := range specs {
		var d int
		if s > 0 {
			d = s
		} else {
			d = daysInMonth + 1 + s
		}
		if d >= 1 && d <= daysInMonth && !seen[d] {
			seen[d] = true
			out = append(out, d)
		}
	}
	sort.Ints(out)
	return out
}

func resolveByDayInMonth(year int, month time.Month, daysInMonth int, specs []byDaySpec, loc *time.Location) []int {
	seen := make(map[int]bool)
	var out []int
	for _, sp := range specs {
		var matches []int
		for d := 1; d <= daysInMonth; d++ {
			if time.Date(year, month, d, 0, 0, 0, 0, loc).Weekday() == sp.Weekday {
				matches = append(matches, d)
			}
		}
		if sp.Ord == 0 {
			for _, d := range matches {
				if !seen[d] {
					seen[d] = true
					out = append(out, d)
				}
			}
		} else if sp.Ord > 0 && sp.Ord <= len(matches) {
			d := matches[sp.Ord-1]
			if !seen[d] {
				seen[d] = true
				out = append(out, d)
			}
		} else if sp.Ord < 0 && -sp.Ord <= len(matches) {
			d := matches[len(matches)+sp.Ord]
			if !seen[d] {
				seen[d] = true
				out = append(out, d)
			}
		}
	}
	sort.Ints(out)
	return out
}
