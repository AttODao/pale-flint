// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"time"
)

var (
	reISODate     = regexp.MustCompile(`(?:^|[^\d])(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:$|[^\d])`)
	reJPMonthDay  = regexp.MustCompile(`(\d{1,2})月(\d{1,2})日`)
	reSlashDate   = regexp.MustCompile(`(?:^|[\s,、])(\d{1,2})/(\d{1,2})(?:$|[\s,、])`)
	reTimeRange   = regexp.MustCompile(`(\d{1,2}):(\d{2})\s*(?:[-–—~〜]|to)\s*(\d{1,2}):(\d{2})`)
	reSingleTime  = regexp.MustCompile(`(?:^|[\s,、])(\d{1,2}):(\d{2})(?:$|[\s,、])`)
	reDurationMix = regexp.MustCompile(`(?:^|[\s,、])(\d+)h(\d+)m(?:$|[\s,、])`)
	reDurationEn  = regexp.MustCompile(`(?:^|[\s,、])(\d+(?:\.\d+)?)(h|hr|hrs|m|min|mins)(?:$|[\s,、])`)
	reDurationJP  = regexp.MustCompile(`(\d+)時間(?:(\d+)分)?|(\d+)分`)
	reReminder    = regexp.MustCompile(`!(\d+)(m|min|h|hr|d|分|時間|日)`)
	reLocationQ   = regexp.MustCompile(`@"([^"]+)"`)
	reLocation    = regexp.MustCompile(`@([^\s#!@]+)`)
	reCalTag      = regexp.MustCompile(`#([^\s#!@]+)`)
	reENTomorrow  = regexp.MustCompile(`(?i)\btomorrow\b`)
	reENToday     = regexp.MustCompile(`(?i)\btoday\b`)
	reJPWeekday   = regexp.MustCompile(`(来週|今週)?([月火水木金土日])(?:曜日|曜)`)
	reJPWeekdaySh = regexp.MustCompile(`(?:^|[\s,、])(来週)?([月火水木金土日])(?:$|[\s,、])`)
	reENWeekday   = regexp.MustCompile(`(?i)\b(?:(next|this)\s+)?(monday|mon|tuesday|tue|wednesday|wed|thursday|thu|friday|fri|saturday|sat|sunday|sun)\b`)
	reSpaces      = regexp.MustCompile(`\s+`)
)

// ParseQuickAdd runs deterministic bilingual (Japanese & English) Quick-Add parsing.
// It never mutates the store. Pass available sources to resolve `#tag` calendar selectors.
func ParseQuickAdd(input string, now time.Time, tzid string, sources []Source) QuickAddResult {
	if strings.TrimSpace(tzid) == "" {
		tzid = DefaultTZID
	}
	loc := resolveLocation(tzid)
	nowLocal := now.In(loc)
	today := time.Date(nowLocal.Year(), nowLocal.Month(), nowLocal.Day(), 0, 0, 0, 0, loc)

	work := strings.TrimSpace(input)
	var tokens []QuickAddToken

	dateFound := false
	targetDate := today

	setDate := func(d time.Time, raw, label string) {
		targetDate = time.Date(d.Year(), d.Month(), d.Day(), 0, 0, 0, 0, loc)
		dateFound = true
		tokens = append(tokens, QuickAddToken{
			Kind:  "date",
			Raw:   raw,
			Value: targetDate.Format("2006-01-02"),
			Label: label,
		})
	}

	removeSpan := func(s, target string) string {
		idx := strings.Index(s, target)
		if idx < 0 {
			return s
		}
		return strings.TrimSpace(s[:idx] + " " + s[idx+len(target):])
	}

	// 1. Reminder (!15m, !1h, !1d, !30分, !1時間, !1日)
	var alarms []int
	for {
		m := reReminder.FindStringSubmatchIndex(work)
		if m == nil {
			break
		}
		raw := work[m[0]:m[1]]
		num, _ := strconv.Atoi(work[m[2]:m[3]])
		unit := strings.ToLower(work[m[4]:m[5]])
		var sec int
		var label string
		switch unit {
		case "m", "min", "分":
			sec = -num * 60
			label = fmt.Sprintf("%d分前", num)
		case "h", "hr", "時間":
			sec = -num * 3600
			label = fmt.Sprintf("%d時間前", num)
		case "d", "日":
			sec = -num * 86400
			label = fmt.Sprintf("%d日前", num)
		}
		if sec != 0 {
			alarms = append(alarms, sec)
			tokens = append(tokens, QuickAddToken{
				Kind:  "reminder",
				Raw:   raw,
				Value: strconv.Itoa(sec),
				Label: label,
			})
		}
		work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
	}

	// 2. Calendar tag (#個人, #Work, #Focus)
	selectedSourceID := ""
	matchedSourceName := ""
	if m := reCalTag.FindStringSubmatchIndex(work); m != nil {
		raw := work[m[0]:m[1]]
		tag := strings.TrimSpace(work[m[2]:m[3]])
		src, ok := matchSourceTag(tag, sources)
		if ok {
			selectedSourceID = src.ID
			matchedSourceName = src.Name
			tokens = append(tokens, QuickAddToken{
				Kind:  "calendar",
				Raw:   raw,
				Value: src.ID,
				Label: src.Name,
			})
		} else {
			tokens = append(tokens, QuickAddToken{
				Kind:  "calendar",
				Raw:   raw,
				Value: tag,
				Label: "#" + tag,
			})
		}
		work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
	}

	// 3. Location (@"..." or @渋谷)
	location := ""
	if m := reLocationQ.FindStringSubmatchIndex(work); m != nil {
		raw := work[m[0]:m[1]]
		location = strings.TrimSpace(work[m[2]:m[3]])
		tokens = append(tokens, QuickAddToken{
			Kind:  "location",
			Raw:   raw,
			Value: location,
			Label: location,
		})
		work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
	} else if m := reLocation.FindStringSubmatchIndex(work); m != nil {
		raw := work[m[0]:m[1]]
		location = strings.TrimSpace(work[m[2]:m[3]])
		tokens = append(tokens, QuickAddToken{
			Kind:  "location",
			Raw:   raw,
			Value: location,
			Label: location,
		})
		work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
	}

	// 4. Relative & absolute dates
	if m := reISODate.FindStringSubmatchIndex(work); m != nil {
		raw := strings.TrimSpace(work[m[2]:m[3]] + "-" + work[m[4]:m[5]] + "-" + work[m[6]:m[7]])
		y, _ := strconv.Atoi(work[m[2]:m[3]])
		mo, _ := strconv.Atoi(work[m[4]:m[5]])
		d, _ := strconv.Atoi(work[m[6]:m[7]])
		if mo >= 1 && mo <= 12 && d >= 1 && d <= 31 {
			dt := time.Date(y, time.Month(mo), d, 0, 0, 0, 0, loc)
			setDate(dt, raw, dt.Format("2006-01-02"))
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		}
	}

	if !dateFound {
		lower := strings.ToLower(work)
		switch {
		case strings.Contains(work, "明後日"):
			d := today.AddDate(0, 0, 2)
			setDate(d, "明後日", d.Format("01/02"))
			work = removeSpan(work, "明後日")
		case strings.Contains(lower, "day after tomorrow"):
			idx := strings.Index(lower, "day after tomorrow")
			raw := work[idx : idx+len("day after tomorrow")]
			d := today.AddDate(0, 0, 2)
			setDate(d, raw, d.Format("01/02"))
			work = strings.TrimSpace(work[:idx] + " " + work[idx+len(raw):])
		case strings.Contains(work, "明日"):
			d := today.AddDate(0, 0, 1)
			setDate(d, "明日", d.Format("01/02"))
			work = removeSpan(work, "明日")
		case strings.Contains(work, "今日"):
			setDate(today, "今日", today.Format("01/02"))
			work = removeSpan(work, "今日")
		case reENTomorrow.MatchString(work):
			locIdx := reENTomorrow.FindStringIndex(work)
			raw := work[locIdx[0]:locIdx[1]]
			d := today.AddDate(0, 0, 1)
			setDate(d, raw, d.Format("01/02"))
			work = strings.TrimSpace(work[:locIdx[0]] + " " + work[locIdx[1]:])
		case reENToday.MatchString(work):
			locIdx := reENToday.FindStringIndex(work)
			raw := work[locIdx[0]:locIdx[1]]
			setDate(today, raw, today.Format("01/02"))
			work = strings.TrimSpace(work[:locIdx[0]] + " " + work[locIdx[1]:])
		}
	}

	if !dateFound {
		if m := reJPMonthDay.FindStringSubmatchIndex(work); m != nil {
			raw := work[m[0]:m[1]]
			mo, _ := strconv.Atoi(work[m[2]:m[3]])
			d, _ := strconv.Atoi(work[m[4]:m[5]])
			if mo >= 1 && mo <= 12 && d >= 1 && d <= 31 {
				dt := resolveMonthDay(today, mo, d, loc)
				setDate(dt, raw, dt.Format("01/02"))
				work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
			}
		} else if m := reSlashDate.FindStringSubmatchIndex(work); m != nil {
			mo, _ := strconv.Atoi(work[m[2]:m[3]])
			d, _ := strconv.Atoi(work[m[4]:m[5]])
			if mo >= 1 && mo <= 12 && d >= 1 && d <= 31 {
				raw := strings.TrimSpace(work[m[0]:m[1]])
				dt := resolveMonthDay(today, mo, d, loc)
				setDate(dt, raw, dt.Format("01/02"))
				work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
			}
		}
	}

	if !dateFound {
		if m := reENWeekday.FindStringSubmatchIndex(work); m != nil {
			raw := work[m[0]:m[1]]
			mod := ""
			if m[2] >= 0 {
				mod = strings.ToLower(work[m[2]:m[3]])
			}
			wd := parseENWeekday(work[m[4]:m[5]])
			dt := resolveNextWeekday(today, wd, mod == "next")
			setDate(dt, raw, dt.Format("01/02"))
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		} else if m := reJPWeekday.FindStringSubmatchIndex(work); m != nil {
			raw := work[m[0]:m[1]]
			mod := ""
			if m[2] >= 0 {
				mod = work[m[2]:m[3]]
			}
			wd := parseJPWeekday(work[m[4]:m[5]])
			dt := resolveNextWeekday(today, wd, mod == "来週")
			setDate(dt, raw, dt.Format("01/02"))
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		} else if m := reJPWeekdaySh.FindStringSubmatchIndex(work); m != nil {
			raw := strings.TrimSpace(work[m[0]:m[1]])
			mod := ""
			if m[2] >= 0 {
				mod = work[m[2]:m[3]]
			}
			wd := parseJPWeekday(work[m[4]:m[5]])
			dt := resolveNextWeekday(today, wd, mod == "来週")
			setDate(dt, raw, dt.Format("01/02"))
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		}
	}

	// 5. Time range (14:00-15:00) or single start time (14:00) + optional duration
	hasTime := false
	startHour, startMin := 0, 0
	endHour, endMin := 0, 0
	durationMin := 0
	hasExplicitEnd := false

	if m := reTimeRange.FindStringSubmatchIndex(work); m != nil {
		raw := work[m[0]:m[1]]
		sh, _ := strconv.Atoi(work[m[2]:m[3]])
		sm, _ := strconv.Atoi(work[m[4]:m[5]])
		eh, _ := strconv.Atoi(work[m[6]:m[7]])
		em, _ := strconv.Atoi(work[m[8]:m[9]])
		if sh <= 23 && sm <= 59 && eh <= 23 && em <= 59 {
			startHour, startMin = sh, sm
			endHour, endMin = eh, em
			hasTime = true
			hasExplicitEnd = true
			tokens = append(tokens, QuickAddToken{
				Kind:  "time",
				Raw:   raw,
				Value: fmt.Sprintf("%02d:%02d-%02d:%02d", sh, sm, eh, em),
				Label: fmt.Sprintf("%02d:%02d–%02d:%02d", sh, sm, eh, em),
			})
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		}
	} else if m := reSingleTime.FindStringSubmatchIndex(work); m != nil {
		raw := strings.TrimSpace(work[m[0]:m[1]])
		sh, _ := strconv.Atoi(work[m[2]:m[3]])
		sm, _ := strconv.Atoi(work[m[4]:m[5]])
		if sh <= 23 && sm <= 59 {
			startHour, startMin = sh, sm
			hasTime = true
			tokens = append(tokens, QuickAddToken{
				Kind:  "time",
				Raw:   raw,
				Value: fmt.Sprintf("%02d:%02d", sh, sm),
				Label: fmt.Sprintf("%02d:%02d", sh, sm),
			})
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		}
	}

	if hasTime && !hasExplicitEnd {
		if m := reDurationMix.FindStringSubmatchIndex(work); m != nil {
			raw := strings.TrimSpace(work[m[0]:m[1]])
			hh, _ := strconv.Atoi(work[m[2]:m[3]])
			mm, _ := strconv.Atoi(work[m[4]:m[5]])
			durationMin = hh*60 + mm
			tokens = append(tokens, QuickAddToken{
				Kind:  "duration",
				Raw:   raw,
				Value: strconv.Itoa(durationMin),
				Label: raw,
			})
			work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
		} else if m := reDurationEn.FindStringSubmatchIndex(work); m != nil {
			raw := strings.TrimSpace(work[m[0]:m[1]])
			val, _ := strconv.ParseFloat(work[m[2]:m[3]], 64)
			unit := strings.ToLower(work[m[4]:m[5]])
			if strings.HasPrefix(unit, "h") {
				durationMin = int(val * 60)
			} else {
				durationMin = int(val)
			}
			if durationMin > 0 {
				tokens = append(tokens, QuickAddToken{
					Kind:  "duration",
					Raw:   raw,
					Value: strconv.Itoa(durationMin),
					Label: raw,
				})
				work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
			}
		} else if m := reDurationJP.FindStringSubmatchIndex(work); m != nil {
			raw := work[m[0]:m[1]]
			if m[2] >= 0 {
				hh, _ := strconv.Atoi(work[m[2]:m[3]])
				durationMin += hh * 60
				if m[4] >= 0 {
					mm, _ := strconv.Atoi(work[m[4]:m[5]])
					durationMin += mm
				}
			} else if m[6] >= 0 {
				mm, _ := strconv.Atoi(work[m[6]:m[7]])
				durationMin += mm
			}
			if durationMin > 0 {
				tokens = append(tokens, QuickAddToken{
					Kind:  "duration",
					Raw:   raw,
					Value: strconv.Itoa(durationMin),
					Label: raw,
				})
				work = strings.TrimSpace(work[:m[0]] + " " + work[m[1]:])
			}
		}
	}

	summary := strings.TrimSpace(reSpaces.ReplaceAllString(work, " "))
	if summary != "" {
		tokens = append(tokens, QuickAddToken{
			Kind:  "title",
			Raw:   summary,
			Value: summary,
			Label: summary,
		})
	}

	var startT, endT time.Time
	allDay := !hasTime
	if allDay {
		startT = targetDate
		endT = targetDate.AddDate(0, 0, 1)
	} else {
		startT = time.Date(targetDate.Year(), targetDate.Month(), targetDate.Day(), startHour, startMin, 0, 0, loc)
		if hasExplicitEnd {
			endT = time.Date(targetDate.Year(), targetDate.Month(), targetDate.Day(), endHour, endMin, 0, 0, loc)
			if !endT.After(startT) {
				endT = endT.AddDate(0, 0, 1)
			}
		} else {
			if durationMin <= 0 {
				durationMin = 60
			}
			endT = startT.Add(time.Duration(durationMin) * time.Minute)
		}
	}

	if selectedSourceID == "" {
		selectedSourceID = defaultWritableSourceID(sources)
	}

	draft := Event{
		SourceID:    selectedSourceID,
		Summary:     summary,
		Location:    location,
		DTStartUtc:  startT.Unix(),
		DTEndUtc:    endT.Unix(),
		TZID:        tzid,
		AllDay:      allDay,
		Transp:      "OPAQUE",
		VAlarms:     alarms,
		DirtyState:  "",
		UpdatedUtc:  now.UTC().Unix(),
	}

	return QuickAddResult{
		Input:             input,
		Tokens:            tokens,
		DraftEvent:        draft,
		Committed:         false,
		MatchedSourceName: matchedSourceName,
	}
}

func resolveMonthDay(today time.Time, month, day int, loc *time.Location) time.Time {
	cand := time.Date(today.Year(), time.Month(month), day, 0, 0, 0, 0, loc)
	// If the requested month/day already passed relative to today (e.g. "1/5" typed on Dec 24), advance year.
	if cand.Before(today) {
		cand = time.Date(today.Year()+1, time.Month(month), day, 0, 0, 0, 0, loc)
	}
	return cand
}

func resolveNextWeekday(today time.Time, wd time.Weekday, nextWeek bool) time.Time {
	diff := (int(wd) - int(today.Weekday()) + 7) % 7
	if diff == 0 && nextWeek {
		diff = 7
	} else if nextWeek {
		// "next Mon" / "来週月曜" moves into next calendar week if target is still this week.
		diff += 7
	}
	return today.AddDate(0, 0, diff)
}

func parseENWeekday(s string) time.Weekday {
	switch strings.ToLower(s) {
	case "sun", "sunday":
		return time.Sunday
	case "mon", "monday":
		return time.Monday
	case "tue", "tuesday":
		return time.Tuesday
	case "wed", "wednesday":
		return time.Wednesday
	case "thu", "thursday":
		return time.Thursday
	case "fri", "friday":
		return time.Friday
	default:
		return time.Saturday
	}
}

func parseJPWeekday(s string) time.Weekday {
	switch s {
	case "日":
		return time.Sunday
	case "月":
		return time.Monday
	case "火":
		return time.Tuesday
	case "水":
		return time.Wednesday
	case "木":
		return time.Thursday
	case "金":
		return time.Friday
	default:
		return time.Saturday
	}
}

func matchSourceTag(tag string, sources []Source) (Source, bool) {
	low := strings.ToLower(strings.TrimSpace(tag))
	if low == "" {
		return Source{}, false
	}
	// Exact ID or Name match first (skip read-only sources).
	for _, s := range sources {
		if s.ReadOnly {
			continue
		}
		if strings.EqualFold(s.ID, low) || strings.EqualFold(s.Name, low) {
			return s, true
		}
	}
	// Partial/alias match (e.g. #personal -> 個人, #work -> Work (Radicale)).
	aliases := map[string][]string{
		"personal": {"個人", "local-personal"},
		"個人":       {"personal", "local-personal"},
		"focus":    {"集中", "local-focus"},
		"集中":       {"focus", "local-focus"},
		"work":     {"仕事", "radicale"},
		"仕事":       {"work", "radicale"},
		"holiday":  {"祝日", "日本の祝日", "builtin-jp-holidays"},
		"祝日":       {"holiday", "builtin-jp-holidays"},
	}
	for _, s := range sources {
		if s.ReadOnly {
			continue
		}
		sName := strings.ToLower(s.Name)
		sID := strings.ToLower(s.ID)
		if strings.Contains(sName, low) || strings.Contains(sID, low) {
			return s, true
		}
		if alts, ok := aliases[low]; ok {
			for _, a := range alts {
				if strings.Contains(sName, strings.ToLower(a)) || strings.EqualFold(sID, a) {
					return s, true
				}
			}
		}
	}
	return Source{}, false
}

func defaultWritableSourceID(sources []Source) string {
	for _, s := range sources {
		if s.ID == "local-personal" && !s.ReadOnly {
			return s.ID
		}
	}
	for _, s := range sources {
		if !s.ReadOnly {
			return s.ID
		}
	}
	return "local-personal"
}

