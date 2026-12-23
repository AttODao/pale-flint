// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import "strings"

// MineralColorTokens lists the 6 approved Architectural Mineral v2 calendar accent tokens.
var MineralColorTokens = []string{
	"sparkAmber",
	"steelBlue",
	"safeChalk",
	"dangerOxide",
	"chalkSurface",
	"flintTextMuted",
}

var mineralHexMap = map[string]string{
	"#e0a35c": "sparkAmber",
	"#5a462f": "sparkAmber",
	"#8fb1d4": "steelBlue",
	"#33485e": "steelBlue",
	"#9ec4a6": "safeChalk",
	"#2e4635": "safeChalk",
	"#e68373": "dangerOxide",
	"#9e3b2e": "dangerOxide",
	"#e6e5e0": "chalkSurface",
	"#eae9e4": "chalkSurface",
	"#9aa2ae": "flintTextMuted",
}

// ValidColorToken reports whether token is one of the 6 allowed Mineral tokens.
func ValidColorToken(token string) bool {
	for _, t := range MineralColorTokens {
		if t == token {
			return true
		}
	}
	return false
}

// NormalizeColorToken coerces a token name or hex string into one of the 6 Mineral tokens.
func NormalizeColorToken(raw, fallback string) string {
	trimmed := strings.TrimSpace(raw)
	if ValidColorToken(trimmed) {
		return trimmed
	}
	if mapped, ok := mineralHexMap[strings.ToLower(trimmed)]; ok {
		return mapped
	}
	if ValidColorToken(fallback) {
		return fallback
	}
	return "steelBlue"
}

// HolidayChecker is used by clock alarms to auto-skip Japanese national holidays.
type HolidayChecker interface {
	IsHoliday(dateYYYYMMDD string) (bool, string)
}

// Source represents a calendar source (local, CalDAV, webcal subscription, or built-in holidays).
type Source struct {
	ID              string `json:"id"`
	Kind            string `json:"kind"` // "local" | "caldav" | "webcal" | "builtin_holidays"
	Name            string `json:"name"`
	ColorToken      string `json:"colorToken"`
	Visible         bool   `json:"visible"`
	ReadOnly        bool   `json:"readOnly"`
	URL             string `json:"url,omitempty"`
	Username        string `json:"username,omitempty"`
	SecretRef       string `json:"secretRef,omitempty"` // path:<file> or keyring:<kind>:<account>
	AllowInsecure   bool   `json:"allowInsecure,omitempty"`
	CTag            string `json:"ctag,omitempty"`
	SyncToken       string `json:"syncToken,omitempty"`
	PollIntervalSec int    `json:"pollIntervalSec"`
	LastSyncUtc     int64  `json:"lastSyncUtc"`
	LastError       string `json:"lastError,omitempty"`
}

// Event represents a stored RFC 5545 VEVENT (master or RECURRENCE-ID override).
type Event struct {
	UID               string   `json:"uid"`
	RecurrenceID      string   `json:"recurrenceId,omitempty"`
	SourceID          string   `json:"sourceId"`
	Href              string   `json:"href,omitempty"`
	ETag              string   `json:"etag,omitempty"`
	ICS               string   `json:"ics"`
	Summary           string   `json:"summary"`
	Location          string   `json:"location,omitempty"`
	Description       string   `json:"description,omitempty"`
	DTStartUtc        int64    `json:"dtstartUtc"`
	DTEndUtc          int64    `json:"dtendUtc"`
	TZID              string   `json:"tzid"`
	AllDay            bool     `json:"allDay"`
	RRULE             string   `json:"rrule,omitempty"`
	ExDates           []string `json:"exdates,omitempty"`
	Transp            string   `json:"transp"` // "OPAQUE" | "TRANSPARENT"
	VAlarms           []int    `json:"valarms,omitempty"`
	DirtyState        string   `json:"dirtyState"` // "clean" | "upsert" | "delete" | "conflict"
	ConflictRemoteICS string   `json:"conflictRemoteIcs,omitempty"`
	UpdatedUtc        int64    `json:"updatedUtc"`
}

// Occurrence is a materialized single event instance returned by listRange.
type Occurrence struct {
	SourceID     string `json:"sourceId"`
	UID          string `json:"uid"`
	RecurrenceID string `json:"recurrenceId,omitempty"`
	Summary      string `json:"summary"`
	Location     string `json:"location,omitempty"`
	Description  string `json:"description,omitempty"`
	ColorToken   string `json:"colorToken"`
	StartUtc     int64  `json:"startUtc"`
	EndUtc       int64  `json:"endUtc"`
	TZID         string `json:"tzid"`
	AllDay       bool   `json:"allDay"`
	Date         string `json:"date"`      // YYYY-MM-DD in TZID
	EndDate      string `json:"endDate"`   // inclusive YYYY-MM-DD for all-day spans
	StartTime    string `json:"startTime"` // HH:MM or "" when all-day
	EndTime      string `json:"endTime"`   // HH:MM or "" when all-day
	Transp       string `json:"transp"`
	IsHoliday    bool   `json:"isHoliday,omitempty"`
	HolidayName  string `json:"holidayName,omitempty"`
	DirtyState   string `json:"dirtyState"`
	HasConflict  bool   `json:"hasConflict,omitempty"`
	RRULE        string `json:"rrule,omitempty"`
	VAlarms      []int  `json:"valarms,omitempty"`
}

// QuickAddToken represents one parsed chip for bilingual Quick-Add live preview.
type QuickAddToken struct {
	Kind  string `json:"kind"` // "date" | "time" | "duration" | "location" | "reminder" | "calendar" | "title"
	Raw   string `json:"raw"`
	Value string `json:"value"`
	Label string `json:"label"`
}

// QuickAddResult holds the parsed tokens, draft event, and optional committed event.
type QuickAddResult struct {
	Input             string          `json:"input"`
	Tokens            []QuickAddToken `json:"tokens"`
	DraftEvent        Event           `json:"draftEvent"`
	Committed         bool            `json:"committed"`
	Event             *Event          `json:"event,omitempty"`
	MatchedSourceName string          `json:"matchedSourceName,omitempty"`
}

// SyncStatus summarizes sync state for a source.
type SyncStatus struct {
	SourceID      string `json:"sourceId"`
	State         string `json:"state"` // "idle" | "syncing" | "ok" | "error" | "conflict"
	LastSyncUtc   int64  `json:"lastSyncUtc"`
	LastError     string `json:"lastError,omitempty"`
	ConflictCount int    `json:"conflictCount"`
	PendingCount  int    `json:"pendingCount"`
	UpdatedCount  int    `json:"updatedCount"`
	DeletedCount  int    `json:"deletedCount"`
}

// HolidayInfo describes a single Japanese National Holiday.
type HolidayInfo struct {
	Date   string `json:"date"` // YYYY-MM-DD
	Name   string `json:"name"`
	NameEn string `json:"nameEn"`
	Kind   string `json:"kind"` // "fixed" | "happy_monday" | "equinox" | "substitute" | "sandwich"
}
