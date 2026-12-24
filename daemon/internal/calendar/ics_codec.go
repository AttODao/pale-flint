// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"fmt"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	DefaultTZID = "Asia/Tokyo"
)

var windowsToIANA = map[string]string{
	"tokyo standard time":          "Asia/Tokyo",
	"pacific standard time":        "America/Los_Angeles",
	"eastern standard time":        "America/New_York",
	"gmt standard time":            "Europe/London",
	"utc":                          "Etc/UTC",
	"coordinated universal time":   "Etc/UTC",
	"central standard time":        "America/Chicago",
	"mountain standard time":       "America/Denver",
	"korea standard time":          "Asia/Seoul",
	"china standard time":          "Asia/Shanghai",
	"singapore standard time":      "Asia/Singapore",
	"taipei standard time":         "Asia/Taipei",
	"w. europe standard time":      "Europe/Berlin",
	"romance standard time":        "Europe/Paris",
	"central europe standard time": "Europe/Budapest",
	"aus eastern standard time":    "Australia/Sydney",
	"india standard time":          "Asia/Kolkata",
}

// NormalizeTZID maps common Windows timezone names to IANA TZIDs.
func NormalizeTZID(raw string) string {
	tz := strings.TrimSpace(raw)
	if tz == "" {
		return ""
	}
	if iana, ok := windowsToIANA[strings.ToLower(tz)]; ok {
		return iana
	}
	return tz
}

func hasControlChars(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] < 0x20 || s[i] == 0x7f {
			return true
		}
	}
	return false
}

func stripControlChars(s string) string {
	return strings.Map(func(r rune) rune {
		if r < 0x20 || r == 0x7f {
			return -1
		}
		return r
	}, s)
}

func validateEventFields(ev Event) error {
	if hasControlChars(ev.UID) {
		return fmt.Errorf("invalid control character in UID")
	}
	if hasControlChars(ev.TZID) {
		return fmt.Errorf("invalid control character in TZID")
	}
	if hasControlChars(ev.RecurrenceID) {
		return fmt.Errorf("invalid control character in RECURRENCE-ID")
	}
	if hasControlChars(ev.RRULE) {
		return fmt.Errorf("invalid control character in RRULE")
	}
	if strings.TrimSpace(ev.RRULE) != "" {
		if _, ok := parseRRule(ev.RRULE); !ok {
			return fmt.Errorf("invalid RRULE: %q", ev.RRULE)
		}
	}
	return nil
}

// resolveLocation loads an IANA (or mapped Windows) timezone with deterministic fallbacks for minimal containers.
func resolveLocation(tzid string) *time.Location {
	tz := NormalizeTZID(tzid)
	if tz == "" || strings.EqualFold(tz, "UTC") || strings.EqualFold(tz, "Etc/UTC") || strings.EqualFold(tz, "Z") {
		return time.UTC
	}
	if loc, err := time.LoadLocation(tz); err == nil {
		return loc
	}
	switch tz {
	case "Asia/Tokyo", "JST", "Japan":
		return time.FixedZone("JST", 9*3600)
	case "Europe/London":
		return time.FixedZone("GMT", 0)
	case "America/New_York":
		return time.FixedZone("EST", -5*3600)
	case "America/Los_Angeles":
		return time.FixedZone("PST", -8*3600)
	case "America/Chicago":
		return time.FixedZone("CST", -6*3600)
	case "America/Denver":
		return time.FixedZone("MST", -7*3600)
	case "Asia/Seoul":
		return time.FixedZone("KST", 9*3600)
	case "Asia/Shanghai", "Asia/Singapore", "Asia/Taipei":
		return time.FixedZone("CST", 8*3600)
	case "Asia/Kolkata":
		return time.FixedZone("IST", 5*3600+1800)
	case "Australia/Sydney":
		return time.FixedZone("AEST", 10*3600)
	case "Europe/Berlin", "Europe/Paris", "Europe/Budapest":
		return time.FixedZone("CET", 1*3600)
	default:
		return time.UTC
	}
}

// UnfoldICS unfolds RFC 5545 folded content lines (CRLF/LF followed by SP or HTAB).
func UnfoldICS(raw string) []string {
	normalized := strings.ReplaceAll(raw, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")
	rawLines := strings.Split(normalized, "\n")
	out := make([]string, 0, len(rawLines))
	for _, line := range rawLines {
		if len(line) > 0 && (line[0] == ' ' || line[0] == '\t') && len(out) > 0 {
			out[len(out)-1] += line[1:]
		} else {
			out = append(out, line)
		}
	}
	return out
}

// FoldICSLine folds a single content line to <= 75 UTF-8 octets per RFC 5545 without splitting runes.
func FoldICSLine(line string) string {
	const maxOctets = 75
	if len(line) <= maxOctets {
		return line
	}
	var b strings.Builder
	curBytes := 0
	first := true
	for _, r := range line {
		rLen := utf8.RuneLen(r)
		if rLen < 0 {
			rLen = 1
		}
		limit := maxOctets
		if !first {
			limit = maxOctets - 1 // leading continuation space
		}
		if curBytes > 0 && curBytes+rLen > limit {
			b.WriteString("\r\n ")
			curBytes = 0
			first = false
		}
		b.WriteRune(r)
		curBytes += rLen
	}
	return b.String()
}

// EscapeICSText escapes RFC 5545 TEXT values.
func EscapeICSText(s string) string {
	s = strings.ReplaceAll(s, `\`, `\\`)
	s = strings.ReplaceAll(s, "\r\n", `\n`)
	s = strings.ReplaceAll(s, "\r", `\n`)
	s = strings.ReplaceAll(s, "\n", `\n`)
	s = strings.ReplaceAll(s, `;`, `\;`)
	s = strings.ReplaceAll(s, `,`, `\,`)
	return s
}

// UnescapeICSText unescapes RFC 5545 TEXT values.
func UnescapeICSText(s string) string {
	var b strings.Builder
	b.Grow(len(s))
	for i := 0; i < len(s); i++ {
		if s[i] == '\\' && i+1 < len(s) {
			i++
			switch s[i] {
			case 'n', 'N':
				b.WriteByte('\n')
			case '\\', ';', ',':
				b.WriteByte(s[i])
			default:
				b.WriteByte('\\')
				b.WriteByte(s[i])
			}
		} else {
			b.WriteByte(s[i])
		}
	}
	return b.String()
}

type icsProp struct {
	RawLine string
	Name    string
	Params  map[string]string
	Value   string
}

func parseICSLine(line string) (icsProp, bool) {
	inQuotes := false
	colonIdx := -1
	for i := 0; i < len(line); i++ {
		ch := line[i]
		if ch == '"' {
			inQuotes = !inQuotes
		} else if ch == ':' && !inQuotes {
			colonIdx = i
			break
		}
	}
	if colonIdx <= 0 {
		return icsProp{}, false
	}
	left := line[:colonIdx]
	val := line[colonIdx+1:]

	parts := splitOutsideQuotes(left, ';')
	name := strings.ToUpper(strings.TrimSpace(parts[0]))
	params := make(map[string]string)
	for _, p := range parts[1:] {
		eq := strings.IndexByte(p, '=')
		if eq <= 0 {
			continue
		}
		pk := strings.ToUpper(strings.TrimSpace(p[:eq]))
		pv := strings.TrimSpace(p[eq+1:])
		if len(pv) >= 2 && pv[0] == '"' && pv[len(pv)-1] == '"' {
			pv = pv[1 : len(pv)-1]
		}
		params[pk] = pv
	}
	return icsProp{
		RawLine: line,
		Name:    name,
		Params:  params,
		Value:   val,
	}, true
}

func splitOutsideQuotes(s string, sep byte) []string {
	var out []string
	start := 0
	inQuotes := false
	for i := 0; i < len(s); i++ {
		if s[i] == '"' {
			inQuotes = !inQuotes
		} else if s[i] == sep && !inQuotes {
			out = append(out, s[start:i])
			start = i + 1
		}
	}
	out = append(out, s[start:])
	return out
}

// ParseICSDateTime parses an RFC 5545 DATE or DATE-TIME value into (time, tzid, allDay, ok).
func ParseICSDateTime(value string, params map[string]string) (time.Time, string, bool, bool) {
	v := strings.TrimSpace(value)
	if v == "" {
		return time.Time{}, "", false, false
	}
	tzid := ""
	valType := ""
	if params != nil {
		tzid = NormalizeTZID(params["TZID"])
		valType = strings.ToUpper(strings.TrimSpace(params["VALUE"]))
	}

	if valType == "DATE" || (len(v) == 8 && isAllDigits(v)) {
		if len(v) < 8 {
			return time.Time{}, "", false, false
		}
		loc := resolveLocation(tzid)
		if tzid == "" {
			tzid = DefaultTZID
			loc = resolveLocation(tzid)
		}
		t, err := time.ParseInLocation("20060102", v[:8], loc)
		if err != nil {
			return time.Time{}, "", false, false
		}
		return t, tzid, true, true
	}

	if strings.HasSuffix(v, "Z") {
		raw := strings.TrimSuffix(v, "Z")
		layout := "20060102T150405"
		if len(raw) == 13 {
			layout = "20060102T1504"
		}
		t, err := time.ParseInLocation(layout, raw, time.UTC)
		if err != nil {
			return time.Time{}, "", false, false
		}
		if tzid == "" {
			tzid = "UTC"
		}
		return t, tzid, false, true
	}

	loc := resolveLocation(tzid)
	if tzid == "" {
		tzid = DefaultTZID
		loc = resolveLocation(tzid)
	}
	layout := "20060102T150405"
	if len(v) == 13 {
		layout = "20060102T1504"
	}
	t, err := time.ParseInLocation(layout, v, loc)
	if err != nil {
		return time.Time{}, "", false, false
	}
	return t, tzid, false, true
}

func isAllDigits(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return len(s) > 0
}

// ParseICSDuration parses an RFC 5545 DURATION string (e.g. "-PT15M", "PT1H30M", "-P1D") into seconds.
func ParseICSDuration(s string) (int, bool) {
	raw := strings.TrimSpace(strings.ToUpper(s))
	if raw == "" {
		return 0, false
	}
	sign := 1
	if strings.HasPrefix(raw, "-") {
		sign = -1
		raw = raw[1:]
	} else if strings.HasPrefix(raw, "+") {
		raw = raw[1:]
	}
	if !strings.HasPrefix(raw, "P") {
		return 0, false
	}
	raw = raw[1:]
	if raw == "" {
		return 0, false
	}

	inTime := false
	numBuf := ""
	total := 0
	seenUnit := false
	for i := 0; i < len(raw); i++ {
		ch := raw[i]
		if ch == 'T' {
			inTime = true
			continue
		}
		if ch >= '0' && ch <= '9' {
			numBuf += string(ch)
			continue
		}
		if numBuf == "" {
			return 0, false
		}
		n, err := strconv.Atoi(numBuf)
		if err != nil {
			return 0, false
		}
		numBuf = ""
		seenUnit = true
		switch ch {
		case 'W':
			if inTime {
				return 0, false
			}
			total += n * 7 * 86400
		case 'D':
			if inTime {
				return 0, false
			}
			total += n * 86400
		case 'H':
			if !inTime {
				return 0, false
			}
			total += n * 3600
		case 'M':
			if !inTime {
				return 0, false
			}
			total += n * 60
		case 'S':
			if !inTime {
				return 0, false
			}
			total += n
		default:
			return 0, false
		}
	}
	if !seenUnit || numBuf != "" {
		return 0, false
	}
	return sign * total, true
}

// FormatICSDuration formats seconds as an RFC 5545 DURATION string (e.g. -900 -> "-PT15M").
func FormatICSDuration(sec int) string {
	if sec == 0 {
		return "PT0S"
	}
	sign := ""
	n := sec
	if n < 0 {
		sign = "-"
		n = -n
	}
	var b strings.Builder
	b.WriteString(sign)
	b.WriteByte('P')
	days := n / 86400
	rem := n % 86400
	if days > 0 {
		b.WriteString(strconv.Itoa(days))
		b.WriteByte('D')
	}
	if rem > 0 {
		b.WriteByte('T')
		hours := rem / 3600
		rem %= 3600
		mins := rem / 60
		secs := rem % 60
		if hours > 0 {
			b.WriteString(strconv.Itoa(hours))
			b.WriteByte('H')
		}
		if mins > 0 {
			b.WriteString(strconv.Itoa(mins))
			b.WriteByte('M')
		}
		if secs > 0 {
			b.WriteString(strconv.Itoa(secs))
			b.WriteByte('S')
		}
	}
	return b.String()
}

// ParseICSEvents parses all VEVENT components inside a raw RFC 5545 VCALENDAR payload.
// Each returned Event retains a self-contained VCALENDAR string in Event.ICS preserving unknown X-* properties.
func ParseICSEvents(raw string, sourceID string) ([]Event, error) {
	lines := UnfoldICS(raw)
	var events []Event

	inEvent := false
	inAlarm := false
	var cur Event
	var curLines []string
	var curAlarms []int
	var exdateSet []string
	hasDTEnd := false
	durationSec := 0
	hasDuration := false

	var validationErr error
	flushEvent := func() {
		if cur.UID == "" {
			return
		}
		if err := validateEventFields(cur); err != nil {
			if validationErr == nil {
				validationErr = err
			}
			return
		}
		if !hasDTEnd {
			if hasDuration && durationSec > 0 {
				cur.DTEndUtc = cur.DTStartUtc + int64(durationSec)
			} else if cur.AllDay {
				cur.DTEndUtc = cur.DTStartUtc + 86400
			} else {
				cur.DTEndUtc = cur.DTStartUtc + 3600
			}
		}
		if cur.TZID == "" {
			cur.TZID = DefaultTZID
		}
		if cur.Transp == "" {
			cur.Transp = "OPAQUE"
		}
		if cur.DirtyState == "" {
			cur.DirtyState = "clean"
		}
		if len(curAlarms) > 0 {
			sort.Ints(curAlarms)
			cur.VAlarms = dedupInts(curAlarms)
		}
		if len(exdateSet) > 0 {
			cur.ExDates = dedupStrings(exdateSet)
		}
		cur.ICS = wrapVCalendar(curLines)
		events = append(events, cur)
	}

	for _, line := range lines {
		trimmed := strings.TrimSpace(line)
		if trimmed == "" {
			continue
		}
		upper := strings.ToUpper(trimmed)
		if upper == "BEGIN:VEVENT" {
			inEvent = true
			inAlarm = false
			cur = Event{
				SourceID:   sourceID,
				TZID:       DefaultTZID,
				Transp:     "OPAQUE",
				DirtyState: "clean",
			}
			curLines = []string{trimmed}
			curAlarms = nil
			exdateSet = nil
			hasDTEnd = false
			hasDuration = false
			durationSec = 0
			continue
		}
		if !inEvent {
			continue
		}
		curLines = append(curLines, line)
		if upper == "END:VEVENT" {
			flushEvent()
			inEvent = false
			inAlarm = false
			continue
		}
		if upper == "BEGIN:VALARM" {
			inAlarm = true
			continue
		}
		if upper == "END:VALARM" {
			inAlarm = false
			continue
		}
		prop, ok := parseICSLine(line)
		if !ok {
			continue
		}
		if inAlarm {
			if prop.Name == "TRIGGER" {
				if sec, ok := ParseICSDuration(prop.Value); ok {
					curAlarms = append(curAlarms, sec)
				}
			}
			continue
		}
		switch prop.Name {
		case "UID":
			cur.UID = UnescapeICSText(strings.TrimSpace(prop.Value))
		case "RECURRENCE-ID":
			cur.RecurrenceID = formatRecurrenceIDToken(prop.Value, prop.Params)
		case "SUMMARY":
			cur.Summary = UnescapeICSText(prop.Value)
		case "LOCATION":
			cur.Location = UnescapeICSText(prop.Value)
		case "DESCRIPTION":
			cur.Description = UnescapeICSText(prop.Value)
		case "TRANSP":
			t := strings.ToUpper(strings.TrimSpace(prop.Value))
			if t == "TRANSPARENT" || t == "OPAQUE" {
				cur.Transp = t
			}
		case "RRULE":
			cur.RRULE = strings.TrimSpace(prop.Value)
		case "DTSTART":
			if t, tz, allDay, ok := ParseICSDateTime(prop.Value, prop.Params); ok {
				cur.DTStartUtc = t.Unix()
				cur.TZID = tz
				cur.AllDay = allDay
			}
		case "DTEND":
			if hasControlChars(prop.Params["TZID"]) && validationErr == nil {
				validationErr = fmt.Errorf("invalid control character in TZID")
			}
			if t, _, _, ok := ParseICSDateTime(prop.Value, prop.Params); ok {
				cur.DTEndUtc = t.Unix()
				hasDTEnd = true
			}
		case "DURATION":
			if sec, ok := ParseICSDuration(prop.Value); ok {
				durationSec = sec
				hasDuration = true
			}
		case "EXDATE":
			for _, part := range strings.Split(prop.Value, ",") {
				token := formatRecurrenceIDToken(part, prop.Params)
				if token != "" {
					exdateSet = append(exdateSet, token)
				}
			}
		}
	}

	if inEvent {
		return nil, fmt.Errorf("unterminated VEVENT in ICS payload")
	}
	if validationErr != nil {
		return nil, validationErr
	}
	return events, nil
}

func formatRecurrenceIDToken(value string, params map[string]string) string {
	v := strings.TrimSpace(value)
	if v == "" {
		return ""
	}
	t, _, allDay, ok := ParseICSDateTime(v, params)
	if !ok {
		return v
	}
	if allDay {
		return t.Format("2006-01-02")
	}
	return t.UTC().Format("20060102T150405Z")
}

func wrapVCalendar(veventLines []string) string {
	var b strings.Builder
	b.WriteString("BEGIN:VCALENDAR\r\n")
	b.WriteString("VERSION:2.0\r\n")
	b.WriteString("PRODID:-//pale-flint//ClockCalendar//EN\r\n")
	for _, line := range veventLines {
		b.WriteString(FoldICSLine(line))
		b.WriteString("\r\n")
	}
	b.WriteString("END:VCALENDAR\r\n")
	return b.String()
}

// SerializeEvent produces a lossless RFC 5545 VCALENDAR string for ev.
// Unknown X-* and unmanaged properties from ev.ICS are preserved verbatim.
func SerializeEvent(ev Event) string {
	tzid := NormalizeTZID(stripControlChars(ev.TZID))
	if tzid == "" {
		tzid = DefaultTZID
	}
	uid := stripControlChars(ev.UID)
	recID := stripControlChars(ev.RecurrenceID)
	rrule := stripControlChars(ev.RRULE)
	loc := resolveLocation(tzid)
	transp := strings.ToUpper(strings.TrimSpace(ev.Transp))
	if transp != "TRANSPARENT" {
		transp = "OPAQUE"
	}

	// Collect unmanaged VEVENT lines (including X-*, ATTENDEE, ORGANIZER, etc.) from existing ICS.
	var preserved []string
	var existingValarms [][]string
	if strings.TrimSpace(ev.ICS) != "" {
		lines := UnfoldICS(ev.ICS)
		inEvent := false
		inAlarm := false
		var alarmLines []string
		for _, line := range lines {
			upper := strings.ToUpper(strings.TrimSpace(line))
			if upper == "BEGIN:VEVENT" {
				inEvent = true
				continue
			}
			if upper == "END:VEVENT" {
				inEvent = false
				continue
			}
			if !inEvent {
				continue
			}
			if upper == "BEGIN:VALARM" {
				inAlarm = true
				alarmLines = []string{"BEGIN:VALARM"}
				continue
			}
			if upper == "END:VALARM" {
				inAlarm = false
				alarmLines = append(alarmLines, "END:VALARM")
				existingValarms = append(existingValarms, alarmLines)
				alarmLines = nil
				continue
			}
			if inAlarm {
				alarmLines = append(alarmLines, line)
				continue
			}
			prop, ok := parseICSLine(line)
			if !ok {
				continue
			}
			switch prop.Name {
			case "UID", "RECURRENCE-ID", "DTSTAMP", "DTSTART", "DTEND", "DURATION",
				"SUMMARY", "LOCATION", "DESCRIPTION", "RRULE", "EXDATE", "TRANSP":
				// Managed explicitly below.
			default:
				preserved = append(preserved, line)
			}
		}
	}

	var vevent []string
	vevent = append(vevent, "BEGIN:VEVENT")
	vevent = append(vevent, "UID:"+uid)
	if recID != "" {
		vevent = append(vevent, formatRecurrenceIDLine(recID, tzid))
	}
	stampUtc := ev.UpdatedUtc
	if stampUtc <= 0 {
		stampUtc = time.Now().UTC().Unix()
	}
	vevent = append(vevent, "DTSTAMP:"+time.Unix(stampUtc, 0).UTC().Format("20060102T150405Z"))

	startT := time.Unix(ev.DTStartUtc, 0)
	endT := time.Unix(ev.DTEndUtc, 0)
	if ev.AllDay {
		sLocal := startT.In(loc)
		eLocal := endT.In(loc)
		if !eLocal.After(sLocal) {
			eLocal = sLocal.AddDate(0, 0, 1)
		}
		vevent = append(vevent, "DTSTART;VALUE=DATE:"+sLocal.Format("20060102"))
		vevent = append(vevent, "DTEND;VALUE=DATE:"+eLocal.Format("20060102"))
	} else if strings.EqualFold(tzid, "UTC") || strings.EqualFold(tzid, "Etc/UTC") {
		vevent = append(vevent, "DTSTART:"+startT.UTC().Format("20060102T150405Z"))
		vevent = append(vevent, "DTEND:"+endT.UTC().Format("20060102T150405Z"))
	} else {
		vevent = append(vevent, "DTSTART;TZID="+tzid+":"+startT.In(loc).Format("20060102T150405"))
		vevent = append(vevent, "DTEND;TZID="+tzid+":"+endT.In(loc).Format("20060102T150405"))
	}

	vevent = append(vevent, "SUMMARY:"+EscapeICSText(ev.Summary))
	if ev.Location != "" {
		vevent = append(vevent, "LOCATION:"+EscapeICSText(ev.Location))
	}
	if ev.Description != "" {
		vevent = append(vevent, "DESCRIPTION:"+EscapeICSText(ev.Description))
	}
	if rrule != "" {
		vevent = append(vevent, "RRULE:"+rrule)
	}
	if len(ev.ExDates) > 0 {
		for _, ex := range dedupStrings(ev.ExDates) {
			vevent = append(vevent, formatExDateLine(ex, tzid))
		}
	}
	vevent = append(vevent, "TRANSP:"+transp)
	vevent = append(vevent, preserved...)

	// Preserve existing VALARM blocks verbatim if triggers match; otherwise synthesize from ev.VAlarms.
	if len(ev.VAlarms) > 0 {
		for _, trig := range dedupInts(ev.VAlarms) {
			vevent = append(vevent, "BEGIN:VALARM")
			vevent = append(vevent, "ACTION:DISPLAY")
			vevent = append(vevent, "DESCRIPTION:"+EscapeICSText(ev.Summary))
			vevent = append(vevent, "TRIGGER:"+FormatICSDuration(trig))
			vevent = append(vevent, "END:VALARM")
		}
	} else if len(existingValarms) > 0 && ev.VAlarms == nil {
		for _, al := range existingValarms {
			vevent = append(vevent, al...)
		}
	}
	vevent = append(vevent, "END:VEVENT")
	return wrapVCalendar(vevent)
}

func formatRecurrenceIDLine(token, tzid string) string {
	if len(token) == 10 && token[4] == '-' && token[7] == '-' {
		return "RECURRENCE-ID;VALUE=DATE:" + strings.ReplaceAll(token, "-", "")
	}
	if strings.HasSuffix(token, "Z") {
		return "RECURRENCE-ID:" + token
	}
	return "RECURRENCE-ID;TZID=" + tzid + ":" + token
}

func formatExDateLine(token, tzid string) string {
	if len(token) == 10 && token[4] == '-' && token[7] == '-' {
		return "EXDATE;VALUE=DATE:" + strings.ReplaceAll(token, "-", "")
	}
	if strings.HasSuffix(token, "Z") {
		return "EXDATE:" + token
	}
	return "EXDATE;TZID=" + tzid + ":" + token
}

// ExportVCALENDAR serializes multiple events into a single RFC 5545 VCALENDAR stream.
func ExportVCALENDAR(events []Event, calName string) string {
	var b strings.Builder
	b.WriteString("BEGIN:VCALENDAR\r\n")
	b.WriteString("VERSION:2.0\r\n")
	b.WriteString("PRODID:-//pale-flint//ClockCalendar//EN\r\n")
	b.WriteString("CALSCALE:GREGORIAN\r\n")
	if strings.TrimSpace(calName) != "" {
		b.WriteString(FoldICSLine("X-WR-CALNAME:" + EscapeICSText(calName)))
		b.WriteString("\r\n")
	}
	for _, ev := range events {
		ics := ev.ICS
		if strings.TrimSpace(ics) == "" {
			ics = SerializeEvent(ev)
		}
		lines := UnfoldICS(ics)
		inEvent := false
		for _, line := range lines {
			upper := strings.ToUpper(strings.TrimSpace(line))
			if upper == "BEGIN:VEVENT" {
				inEvent = true
			}
			if inEvent {
				b.WriteString(FoldICSLine(line))
				b.WriteString("\r\n")
			}
			if upper == "END:VEVENT" {
				inEvent = false
			}
		}
	}
	b.WriteString("END:VCALENDAR\r\n")
	return b.String()
}

func dedupStrings(in []string) []string {
	seen := make(map[string]struct{}, len(in))
	out := make([]string, 0, len(in))
	for _, s := range in {
		if s == "" {
			continue
		}
		if _, ok := seen[s]; ok {
			continue
		}
		seen[s] = struct{}{}
		out = append(out, s)
	}
	sort.Strings(out)
	return out
}

func dedupInts(in []int) []int {
	seen := make(map[int]struct{}, len(in))
	out := make([]int, 0, len(in))
	for _, n := range in {
		if _, ok := seen[n]; ok {
			continue
		}
		seen[n] = struct{}{}
		out = append(out, n)
	}
	sort.Ints(out)
	return out
}
