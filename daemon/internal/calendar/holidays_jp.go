// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"fmt"
	"math"
	"sort"
	"time"
)

// nthWeekdayOfMonth returns the day-of-month of the nth (1-based) target weekday in (year, month).
func nthWeekdayOfMonth(year int, month time.Month, target time.Weekday, nth int) int {
	first := time.Date(year, month, 1, 0, 0, 0, 0, time.UTC)
	offset := (int(target) - int(first.Weekday()) + 7) % 7
	return 1 + offset + (nth-1)*7
}

func vernalEquinoxDay(year int) int {
	// Official NAOJ approximation valid for 1980-2099.
	return int(math.Floor(20.8431 + 0.242194*float64(year-1980) - math.Floor(float64(year-1980)/4.0)))
}

func autumnalEquinoxDay(year int) int {
	// Official NAOJ approximation valid for 1980-2099.
	return int(math.Floor(23.2488 + 0.242194*float64(year-1980) - math.Floor(float64(year-1980)/4.0)))
}

// HolidaysForYear computes deterministic Japanese National Holidays for year (accurate for 2020-2040).
func HolidaysForYear(year int) []HolidayInfo {
	byDate := make(map[string]HolidayInfo, 24)
	add := func(month time.Month, day int, name, nameEn, kind string) {
		key := fmt.Sprintf("%04d-%02d-%02d", year, int(month), day)
		byDate[key] = HolidayInfo{
			Date:   key,
			Name:   name,
			NameEn: nameEn,
			Kind:   kind,
		}
	}

	// Fixed holidays (post-2020 law baseline).
	add(time.January, 1, "元日", "New Year's Day", "fixed")
	add(time.February, 11, "建国記念の日", "National Foundation Day", "fixed")
	if year >= 2020 {
		add(time.February, 23, "天皇誕生日", "Emperor's Birthday", "fixed")
	}
	add(time.April, 29, "昭和の日", "Showa Day", "fixed")
	add(time.May, 3, "憲法記念日", "Constitution Memorial Day", "fixed")
	add(time.May, 4, "みどりの日", "Greenery Day", "fixed")
	add(time.May, 5, "こどもの日", "Children's Day", "fixed")
	add(time.November, 3, "文化の日", "Culture Day", "fixed")
	add(time.November, 23, "勤労感謝の日", "Labor Thanksgiving Day", "fixed")

	// Happy Mondays & 2020/2021 Olympic overrides.
	add(time.January, nthWeekdayOfMonth(year, time.January, time.Monday, 2), "成人の日", "Coming of Age Day", "happy_monday")
	switch year {
	case 2020:
		add(time.July, 23, "海の日", "Marine Day", "fixed")
		add(time.July, 24, "スポーツの日", "Sports Day", "fixed")
		add(time.August, 10, "山の日", "Mountain Day", "fixed")
	case 2021:
		add(time.July, 22, "海の日", "Marine Day", "fixed")
		add(time.July, 23, "スポーツの日", "Sports Day", "fixed")
		add(time.August, 8, "山の日", "Mountain Day", "fixed")
	default:
		add(time.July, nthWeekdayOfMonth(year, time.July, time.Monday, 3), "海の日", "Marine Day", "happy_monday")
		add(time.August, 11, "山の日", "Mountain Day", "fixed")
		add(time.October, nthWeekdayOfMonth(year, time.October, time.Monday, 2), "スポーツの日", "Sports Day", "happy_monday")
	}
	add(time.September, nthWeekdayOfMonth(year, time.September, time.Monday, 3), "敬老の日", "Respect for the Aged Day", "happy_monday")

	// Equinox holidays.
	add(time.March, vernalEquinoxDay(year), "春分の日", "Vernal Equinox Day", "equinox")
	add(time.September, autumnalEquinoxDay(year), "秋分の日", "Autumnal Equinox Day", "equinox")

	// 国民の休日 (Citizens' Holiday / sandwich holiday):
	// Any weekday (not Sunday) sandwiched immediately between two national holidays.
	start := time.Date(year, time.January, 2, 0, 0, 0, 0, time.UTC)
	end := time.Date(year, time.December, 30, 0, 0, 0, 0, time.UTC)
	var sandwiches []string
	for d := start; !d.After(end); d = d.AddDate(0, 0, 1) {
		if d.Weekday() == time.Sunday {
			continue
		}
		key := d.Format("2006-01-02")
		if _, exists := byDate[key]; exists {
			continue
		}
		prevKey := d.AddDate(0, 0, -1).Format("2006-01-02")
		nextKey := d.AddDate(0, 0, 1).Format("2006-01-02")
		if _, pOK := byDate[prevKey]; pOK {
			if _, nOK := byDate[nextKey]; nOK {
				sandwiches = append(sandwiches, key)
			}
		}
	}
	for _, key := range sandwiches {
		byDate[key] = HolidayInfo{
			Date:   key,
			Name:   "国民の休日",
			NameEn: "Citizens' Holiday",
			Kind:   "sandwich",
		}
	}

	// 振替休日 (Substitute Holiday):
	// If a national holiday falls on Sunday, the next subsequent non-holiday day becomes a holiday.
	baseKeys := make([]string, 0, len(byDate))
	for k := range byDate {
		baseKeys = append(baseKeys, k)
	}
	sort.Strings(baseKeys)
	for _, key := range baseKeys {
		d, err := time.Parse("2006-01-02", key)
		if err != nil || d.Weekday() != time.Sunday {
			continue
		}
		cand := d.AddDate(0, 0, 1)
		for cand.Year() == year {
			ck := cand.Format("2006-01-02")
			if _, exists := byDate[ck]; !exists {
				byDate[ck] = HolidayInfo{
					Date:   ck,
					Name:   "振替休日",
					NameEn: "Substitute Holiday",
					Kind:   "substitute",
				}
				break
			}
			cand = cand.AddDate(0, 0, 1)
		}
	}

	out := make([]HolidayInfo, 0, len(byDate))
	for _, h := range byDate {
		out = append(out, h)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].Date < out[j].Date
	})
	return out
}

// HolidaysInRange returns all Japanese National Holidays within [startDate, endDate] inclusive (YYYY-MM-DD).
func HolidaysInRange(startDate, endDate string) []HolidayInfo {
	s, err := time.Parse("2006-01-02", startDate)
	if err != nil {
		return nil
	}
	e, err := time.Parse("2006-01-02", endDate)
	if err != nil || e.Before(s) {
		return nil
	}
	var out []HolidayInfo
	for y := s.Year(); y <= e.Year(); y++ {
		for _, h := range HolidaysForYear(y) {
			if h.Date >= startDate && h.Date <= endDate {
				out = append(out, h)
			}
		}
	}
	return out
}

// IsHoliday reports whether dateYYYYMMDD ("YYYY-MM-DD") is a Japanese National Holiday.
func IsHoliday(dateYYYYMMDD string) (bool, string) {
	if len(dateYYYYMMDD) != 10 {
		return false, ""
	}
	d, err := time.Parse("2006-01-02", dateYYYYMMDD)
	if err != nil {
		return false, ""
	}
	for _, h := range HolidaysForYear(d.Year()) {
		if h.Date == dateYYYYMMDD {
			return true, h.Name
		}
	}
	return false, ""
}
