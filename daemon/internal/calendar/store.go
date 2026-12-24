// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
)

const (
	defaultCacheBeforeDays = 90
	defaultCacheAfterDays  = 400
)

type shellConfigFile struct {
	Integrations struct {
		CalDAV struct {
			Enabled         bool                `json:"enabled"`
			PollIntervalSec int                 `json:"pollIntervalSec"`
			Sources         []shellCalDAVSource `json:"sources"`
		} `json:"caldav"`
	} `json:"integrations"`
}

type shellCalDAVSource struct {
	Name              string `json:"name"`
	Color             string `json:"color"`
	URL               string `json:"url"`
	Username          string `json:"username"`
	PasswordFile      string `json:"passwordFile"`
	AllowInsecureHttp bool   `json:"allowInsecureHttp"`
}

// EventKey uniquely identifies a stored VEVENT master or RECURRENCE-ID override.
type EventKey struct {
	SourceID     string
	UID          string
	RecurrenceID string
}

// Store manages atomic 0600 JSON + raw RFC 5545 ICS storage under <stateDir>/clock-calendar/
// with an in-memory materialized occurrence index over [now-90d, now+400d].
type Store struct {
	mu            sync.RWMutex
	dir           string
	sourcesPath   string
	eventsPath    string
	sources       []Source
	events        map[EventKey]Event
	occCache      []Occurrence
	cacheStartUtc int64
	cacheEndUtc   int64
	nowFn         func() time.Time
}

// NewStore creates and loads a calendar Store backed by <stateDir>/clock-calendar/.
func NewStore(stateDir, configPath string, nowFn func() time.Time) *Store {
	if nowFn == nil {
		nowFn = time.Now
	}
	dir := filepath.Join(stateDir, "clock-calendar")
	s := &Store{
		dir:         dir,
		sourcesPath: filepath.Join(dir, "sources.json"),
		eventsPath:  filepath.Join(dir, "events.json"),
		events:      make(map[EventKey]Event),
		nowFn:       nowFn,
	}
	s.loadLocked()
	s.seedDefaultsLocked()
	if configPath != "" {
		s.importShellConfigLocked(configPath)
	}
	s.rebuildCacheLocked()
	return s
}

func (s *Store) loadLocked() {
	if data, err := os.ReadFile(s.sourcesPath); err == nil {
		var list []Source
		if json.Unmarshal(data, &list) == nil {
			for i := range list {
				list[i].ColorToken = NormalizeColorToken(list[i].ColorToken, "steelBlue")
			}
			s.sources = list
		}
	}
	if data, err := os.ReadFile(s.eventsPath); err == nil {
		var list []Event
		if json.Unmarshal(data, &list) == nil {
			for _, ev := range list {
				if ev.UID == "" || ev.SourceID == "" {
					continue
				}
				if ev.TZID == "" {
					ev.TZID = DefaultTZID
				}
				if ev.Transp == "" {
					ev.Transp = "OPAQUE"
				}
				if ev.DirtyState == "" {
					ev.DirtyState = "clean"
				}
				s.events[EventKey{ev.SourceID, ev.UID, ev.RecurrenceID}] = ev
			}
		}
	}
}

func (s *Store) saveSourcesLocked() error {
	return remote.AtomicWriteJSON(s.sourcesPath, s.sources)
}

func (s *Store) saveEventsLocked() error {
	list := make([]Event, 0, len(s.events))
	for _, ev := range s.events {
		list = append(list, ev)
	}
	sort.Slice(list, func(i, j int) bool {
		if list[i].SourceID != list[j].SourceID {
			return list[i].SourceID < list[j].SourceID
		}
		if list[i].UID != list[j].UID {
			return list[i].UID < list[j].UID
		}
		return list[i].RecurrenceID < list[j].RecurrenceID
	})
	return remote.AtomicWriteJSON(s.eventsPath, list)
}

func (s *Store) seedDefaultsLocked() {
	has := func(id string) bool {
		for _, src := range s.sources {
			if src.ID == id {
				return true
			}
		}
		return false
	}
	changed := false
	defaults := []Source{
		{
			ID:         "local-personal",
			Kind:       "local",
			Name:       "個人",
			ColorToken: "sparkAmber",
			Visible:    true,
			ReadOnly:   false,
		},
		{
			ID:         "local-focus",
			Kind:       "local",
			Name:       "Focus",
			ColorToken: "safeChalk",
			Visible:    true,
			ReadOnly:   false,
		},
		{
			ID:         "builtin-jp-holidays",
			Kind:       "builtin_holidays",
			Name:       "日本の祝日",
			ColorToken: "dangerOxide",
			Visible:    true,
			ReadOnly:   true,
		},
	}
	for _, d := range defaults {
		if !has(d.ID) {
			s.sources = append(s.sources, d)
			changed = true
		}
	}
	if changed {
		_ = s.saveSourcesLocked()
	}
}

func normalizeURLKey(raw string) string {
	return strings.TrimRight(strings.TrimSpace(raw), "/")
}

func (s *Store) importShellConfigLocked(configPath string) {
	data, err := os.ReadFile(configPath)
	if err != nil {
		return
	}
	var cfg shellConfigFile
	if err := json.Unmarshal(data, &cfg); err != nil {
		return
	}
	existing := make(map[string]bool, len(s.sources))
	for _, src := range s.sources {
		if u := normalizeURLKey(src.URL); u != "" {
			existing[u] = true
		}
	}
	poll := cfg.Integrations.CalDAV.PollIntervalSec
	if poll <= 0 {
		poll = 300
	}
	changed := false
	for i, cs := range cfg.Integrations.CalDAV.Sources {
		urlKey := normalizeURLKey(cs.URL)
		if urlKey == "" || existing[urlKey] {
			continue
		}
		existing[urlKey] = true
		name := strings.TrimSpace(cs.Name)
		if name == "" {
			name = fmt.Sprintf("CalDAV %d", i+1)
		}
		secretRef := ""
		if strings.TrimSpace(cs.PasswordFile) != "" {
			secretRef = "path:" + strings.TrimSpace(cs.PasswordFile)
		}
		kind := "caldav"
		readOnly := false
		if strings.HasPrefix(strings.ToLower(urlKey), "webcal://") || strings.HasSuffix(strings.ToLower(urlKey), ".ics") {
			kind = "webcal"
			readOnly = true
		}
		s.sources = append(s.sources, Source{
			ID:              "cfg-" + slugID(name, i),
			Kind:            kind,
			Name:            name,
			ColorToken:      NormalizeColorToken(cs.Color, "steelBlue"),
			Visible:         true,
			ReadOnly:        readOnly,
			URL:             strings.TrimSpace(cs.URL),
			Username:        strings.TrimSpace(cs.Username),
			SecretRef:       secretRef,
			AllowInsecure:   cs.AllowInsecureHttp,
			PollIntervalSec: poll,
		})
		changed = true
	}
	if changed {
		_ = s.saveSourcesLocked()
	}
}

func slugID(name string, idx int) string {
	var b strings.Builder
	for _, r := range strings.ToLower(name) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
		} else if r == ' ' || r == '-' || r == '/' || r == '_' {
			if b.Len() > 0 && b.String()[b.Len()-1] != '-' {
				b.WriteByte('-')
			}
		}
	}
	res := strings.Trim(b.String(), "-")
	if res == "" {
		return fmt.Sprintf("src-%d", idx+1)
	}
	return fmt.Sprintf("%s-%d", res, idx+1)
}

func newUID() string {
	var b [8]byte
	_, _ = rand.Read(b[:])
	return fmt.Sprintf("pf-%d-%s@pale-flint", time.Now().UTC().Unix(), hex.EncodeToString(b[:]))
}

func (s *Store) rebuildCacheLocked() {
	now := s.nowFn().UTC()
	s.cacheStartUtc = now.AddDate(0, 0, -defaultCacheBeforeDays).Unix()
	s.cacheEndUtc = now.AddDate(0, 0, defaultCacheAfterDays).Unix()
	s.occCache = s.expandRangeLocked(s.cacheStartUtc, s.cacheEndUtc, true)
}

func (s *Store) expandRangeLocked(startUtc, endUtc int64, includeHidden bool) []Occurrence {
	srcByID := make(map[string]Source, len(s.sources))
	for _, src := range s.sources {
		srcByID[src.ID] = src
	}

	// Group events by (sourceId, uid) separating master vs RECURRENCE-ID overrides.
	type groupKey struct {
		SourceID string
		UID      string
	}
	masters := make(map[groupKey]Event)
	overrides := make(map[groupKey][]Event)
	for _, ev := range s.events {
		src, ok := srcByID[ev.SourceID]
		if !ok {
			continue
		}
		if !includeHidden && !src.Visible {
			continue
		}
		gk := groupKey{ev.SourceID, ev.UID}
		if ev.RecurrenceID == "" {
			masters[gk] = ev
		} else {
			overrides[gk] = append(overrides[gk], ev)
		}
	}

	var out []Occurrence
	for gk, master := range masters {
		src := srcByID[gk.SourceID]
		out = append(out, ExpandEventOccurrences(master, overrides[gk], src.ColorToken, startUtc, endUtc)...)
	}
	// Handle orphaned overrides whose master wasn't stored.
	for gk, ovs := range overrides {
		if _, hasMaster := masters[gk]; hasMaster {
			continue
		}
		src := srcByID[gk.SourceID]
		for _, ov := range ovs {
			if ov.DirtyState == "delete" {
				continue
			}
			out = append(out, ExpandEventOccurrences(ov, nil, src.ColorToken, startUtc, endUtc)...)
		}
	}

	// Inject built-in Japanese National Holidays if source exists (and visible if !includeHidden).
	if hSrc, ok := srcByID["builtin-jp-holidays"]; ok && (includeHidden || hSrc.Visible) {
		loc := resolveLocation(DefaultTZID)
		startDate := time.Unix(startUtc, 0).In(loc).Format("2006-01-02")
		endDate := time.Unix(endUtc, 0).In(loc).Format("2006-01-02")
		for _, h := range HolidaysInRange(startDate, endDate) {
			dayStart, err := time.ParseInLocation("2006-01-02", h.Date, loc)
			if err != nil {
				continue
			}
			dayEnd := dayStart.AddDate(0, 0, 1)
			if !intersectsRange(dayStart.Unix(), dayEnd.Unix(), startUtc, endUtc) {
				continue
			}
			out = append(out, Occurrence{
				SourceID:    hSrc.ID,
				UID:         "jp-holiday-" + h.Date,
				Summary:     h.Name,
				Description: h.NameEn,
				ColorToken:  hSrc.ColorToken,
				StartUtc:    dayStart.Unix(),
				EndUtc:      dayEnd.Unix(),
				TZID:        DefaultTZID,
				AllDay:      true,
				Date:        h.Date,
				EndDate:     h.Date,
				Transp:      "TRANSPARENT",
				IsHoliday:   true,
				HolidayName: h.Name,
				DirtyState:  "clean",
			})
		}
	}

	sort.Slice(out, func(i, j int) bool {
		if out[i].StartUtc != out[j].StartUtc {
			return out[i].StartUtc < out[j].StartUtc
		}
		if out[i].AllDay != out[j].AllDay {
			return out[i].AllDay
		}
		if out[i].IsHoliday != out[j].IsHoliday {
			return out[i].IsHoliday
		}
		return out[i].Summary < out[j].Summary
	})
	return out
}

// ListSources returns a copy of all calendar sources.
func (s *Store) ListSources() []Source {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]Source, len(s.sources))
	copy(out, s.sources)
	return out
}

// GetSource returns a source by ID.
func (s *Store) GetSource(id string) (Source, bool) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	for _, src := range s.sources {
		if src.ID == id {
			return src, true
		}
	}
	return Source{}, false
}

// GenerateSourceID returns a collision-free source ID prefixed by kind.
func (s *Store) GenerateSourceID(kind, name string) string {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.generateSourceIDLocked(kind, name)
}

func (s *Store) generateSourceIDLocked(kind, name string) string {
	prefix := "src-"
	switch kind {
	case "caldav":
		prefix = "caldav-"
	case "webcal":
		prefix = "webcal-"
	case "local":
		prefix = "local-"
	}
	existing := make(map[string]bool, len(s.sources))
	for _, src := range s.sources {
		existing[src.ID] = true
	}
	base := prefix + slugID(name, len(s.sources))
	if !existing[base] {
		return base
	}
	for n := 2; ; n++ {
		cand := fmt.Sprintf("%s-%d", base, n)
		if !existing[cand] {
			return cand
		}
	}
}

// UpsertSource creates or updates a source and persists sources.json.
func (s *Store) UpsertSource(src Source) (Source, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if src.Kind == "" {
		src.Kind = "local"
	}
	if strings.TrimSpace(src.ID) == "" {
		src.ID = s.generateSourceIDLocked(src.Kind, src.Name)
	}
	src.ColorToken = NormalizeColorToken(src.ColorToken, "steelBlue")
	if src.Kind == "builtin_holidays" {
		src.ReadOnly = true
	}
	if src.Kind == "webcal" {
		src.ReadOnly = true
	}
	if src.PollIntervalSec < 0 {
		src.PollIntervalSec = 300
	}

	found := false
	for i := range s.sources {
		if s.sources[i].ID == src.ID {
			s.sources[i] = src
			found = true
			break
		}
	}
	if !found {
		s.sources = append(s.sources, src)
	}
	if err := s.saveSourcesLocked(); err != nil {
		return src, err
	}
	s.rebuildCacheLocked()
	return src, nil
}

// DeleteSource removes a non-protected user source and its events.
func (s *Store) DeleteSource(id string) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if id == "builtin-jp-holidays" || id == "local-personal" {
		return false, fmt.Errorf("cannot delete protected calendar source: %s", id)
	}
	idx := -1
	for i := range s.sources {
		if s.sources[i].ID == id {
			idx = i
			break
		}
	}
	if idx < 0 {
		return false, nil
	}
	s.sources = append(s.sources[:idx], s.sources[idx+1:]...)
	for k := range s.events {
		if k.SourceID == id {
			delete(s.events, k)
		}
	}
	if err := s.saveSourcesLocked(); err != nil {
		return false, err
	}
	if err := s.saveEventsLocked(); err != nil {
		return false, err
	}
	s.rebuildCacheLocked()
	return true, nil
}

// SetSourceVisible updates visibility for a calendar source.
func (s *Store) SetSourceVisible(id string, visible bool) (Source, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.sources {
		if s.sources[i].ID == id {
			s.sources[i].Visible = visible
			if err := s.saveSourcesLocked(); err != nil {
				return Source{}, err
			}
			s.rebuildCacheLocked()
			return s.sources[i], nil
		}
	}
	return Source{}, fmt.Errorf("source not found: %s", id)
}

// UpdateSyncMeta updates only sync metadata fields without clobbering concurrent edits
// to source Visible, Name, ColorToken, URL, or PollIntervalSec.
func (s *Store) UpdateSyncMeta(id, ctag, syncToken string, lastSyncUtc int64, lastError string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.sources {
		if s.sources[i].ID == id {
			if ctag != "" {
				s.sources[i].CTag = ctag
			}
			if syncToken != "" {
				s.sources[i].SyncToken = syncToken
			}
			if lastSyncUtc > 0 {
				s.sources[i].LastSyncUtc = lastSyncUtc
			}
			s.sources[i].LastError = lastError
			return s.saveSourcesLocked()
		}
	}
	return fmt.Errorf("source not found: %s", id)
}

// ListRange returns sorted occurrences intersecting [startUtc, endUtc).
// Uses the in-memory materialized cache whenever the query falls inside it.
func (s *Store) ListRange(startUtc, endUtc int64, includeHidden bool) []Occurrence {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if endUtc <= startUtc {
		return []Occurrence{}
	}
	if startUtc >= s.cacheStartUtc && endUtc <= s.cacheEndUtc {
		visible := make(map[string]bool, len(s.sources))
		for _, src := range s.sources {
			visible[src.ID] = src.Visible
		}
		out := make([]Occurrence, 0)
		for _, occ := range s.occCache {
			if !includeHidden && !visible[occ.SourceID] {
				continue
			}
			if intersectsRange(occ.StartUtc, occ.EndUtc, startUtc, endUtc) {
				out = append(out, occ)
			}
		}
		return out
	}
	out := s.expandRangeLocked(startUtc, endUtc, includeHidden)
	if out == nil {
		return []Occurrence{}
	}
	return out
}

// GetEvent returns a stored event by key.
func (s *Store) GetEvent(sourceID, uid, recurrenceID string) (Event, bool) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	ev, ok := s.events[EventKey{sourceID, uid, recurrenceID}]
	return ev, ok
}

// EventsForSource returns all stored events belonging to sourceID.
func (s *Store) EventsForSource(sourceID string) []Event {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var out []Event
	for _, ev := range s.events {
		if ev.SourceID == sourceID {
			out = append(out, ev)
		}
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].UID != out[j].UID {
			return out[i].UID < out[j].UID
		}
		return out[i].RecurrenceID < out[j].RecurrenceID
	})
	return out
}

// AllEvents returns all stored events across all sources.
func (s *Store) AllEvents() []Event {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]Event, 0, len(s.events))
	for _, ev := range s.events {
		out = append(out, ev)
	}
	return out
}

// UpsertEvent saves a local or remote event, updating ICS and rebuilding occurrence cache.
func (s *Store) UpsertEvent(ev Event, scope string) (Event, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.upsertEventLocked(ev, scope)
}

func (s *Store) upsertEventLocked(ev Event, scope string) (Event, error) {
	if ev.SourceID == "" {
		ev.SourceID = "local-personal"
	}
	var src Source
	foundSrc := false
	for _, candidate := range s.sources {
		if candidate.ID == ev.SourceID {
			src = candidate
			foundSrc = true
			break
		}
	}
	if !foundSrc {
		return Event{}, fmt.Errorf("unknown calendar source: %s", ev.SourceID)
	}
	if src.ReadOnly {
		return Event{}, fmt.Errorf("calendar source %q is read-only", src.ID)
	}
	if ev.UID == "" {
		ev.UID = newUID()
	}
	if ev.TZID == "" {
		ev.TZID = DefaultTZID
	} else {
		ev.TZID = NormalizeTZID(ev.TZID)
	}
	if err := validateEventFields(ev); err != nil {
		return Event{}, err
	}
	if ev.Transp == "" {
		ev.Transp = "OPAQUE"
	}
	if ev.DTEndUtc <= ev.DTStartUtc {
		if ev.AllDay {
			ev.DTEndUtc = ev.DTStartUtc + 86400
		} else {
			ev.DTEndUtc = ev.DTStartUtc + 3600
		}
	}
	if ev.UpdatedUtc <= 0 {
		ev.UpdatedUtc = s.nowFn().UTC().Unix()
	}
	if ev.DirtyState == "" {
		if src.Kind == "caldav" {
			ev.DirtyState = "upsert"
		} else {
			ev.DirtyState = "clean"
		}
	}

	// Preserve existing metadata (href/etag/ics X-* props) when updating the same event locally.
	k := EventKey{ev.SourceID, ev.UID, ev.RecurrenceID}
	if existing, ok := s.events[k]; ok {
		if ev.Href == "" {
			ev.Href = existing.Href
		}
		if ev.ETag == "" {
			ev.ETag = existing.ETag
		}
		if strings.TrimSpace(ev.ICS) == "" {
			ev.ICS = existing.ICS
		}
		if ev.ConflictRemoteICS == "" && ev.DirtyState == "conflict" {
			ev.ConflictRemoteICS = existing.ConflictRemoteICS
		}
	}

	// Handle "future" scope split on a recurring series.
	if scope == "future" && ev.RecurrenceID != "" {
		masterKey := EventKey{ev.SourceID, ev.UID, ""}
		if master, ok := s.events[masterKey]; ok && master.RRULE != "" {
			cutTime := time.Unix(ev.DTStartUtc, 0).UTC().Add(-time.Second)
			master.RRULE = setRRuleUntil(master.RRULE, cutTime)
			master.ICS = SerializeEvent(master)
			if src.Kind == "caldav" {
				master.DirtyState = "upsert"
			}
			master.UpdatedUtc = ev.UpdatedUtc
			s.events[masterKey] = master
		}
		ev.UID = newUID()
		ev.RecurrenceID = ""
		ev.Href = ""
		ev.ETag = ""
	}

	ev.ICS = SerializeEvent(ev)
	s.events[EventKey{ev.SourceID, ev.UID, ev.RecurrenceID}] = ev
	if err := s.saveEventsLocked(); err != nil {
		return Event{}, err
	}
	s.rebuildCacheLocked()
	return ev, nil
}

// DeleteEvent removes an event (or marks dirtyState="delete" for CalDAV sync).
// Supports scope: "single" (adds EXDATE to recurring master), "future" (truncates UNTIL), or "all".
func (s *Store) DeleteEvent(sourceID, uid, recurrenceID, scope string) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	srcKind := "local"
	for _, src := range s.sources {
		if src.ID == sourceID {
			if src.ReadOnly {
				return false, fmt.Errorf("calendar source %q is read-only", src.ID)
			}
			srcKind = src.Kind
			break
		}
	}
	if scope == "" {
		scope = "all"
	}

	masterKey := EventKey{sourceID, uid, ""}
	if scope == "single" && recurrenceID != "" {
		// Remove override if one existed, and add EXDATE to master.
		ovKey := EventKey{sourceID, uid, recurrenceID}
		delete(s.events, ovKey)
		if master, ok := s.events[masterKey]; ok {
			master.ExDates = dedupStrings(append(master.ExDates, recurrenceID))
			master.UpdatedUtc = s.nowFn().UTC().Unix()
			master.ICS = SerializeEvent(master)
			if srcKind == "caldav" {
				master.DirtyState = "upsert"
			}
			s.events[masterKey] = master
			if err := s.saveEventsLocked(); err != nil {
				return false, err
			}
			s.rebuildCacheLocked()
			return true, nil
		}
	}

	if scope == "future" && recurrenceID != "" {
		if master, ok := s.events[masterKey]; ok && master.RRULE != "" {
			t, _, _, parsed := ParseICSDateTime(recurrenceID, nil)
			if !parsed {
				if d, err := time.Parse("2006-01-02", recurrenceID); err == nil {
					t = d
					parsed = true
				}
			}
			if parsed {
				master.RRULE = setRRuleUntil(master.RRULE, t.UTC().Add(-time.Second))
				master.UpdatedUtc = s.nowFn().UTC().Unix()
				master.ICS = SerializeEvent(master)
				if srcKind == "caldav" {
					master.DirtyState = "upsert"
				}
				s.events[masterKey] = master
				// Drop overrides at/after recurrenceID.
				for k := range s.events {
					if k.SourceID == sourceID && k.UID == uid && k.RecurrenceID != "" && k.RecurrenceID >= recurrenceID {
						delete(s.events, k)
					}
				}
				if err := s.saveEventsLocked(); err != nil {
					return false, err
				}
				s.rebuildCacheLocked()
				return true, nil
			}
		}
	}

	// Default ("all" or non-recurring delete).
	removed := false
	for k, ev := range s.events {
		if k.SourceID != sourceID || k.UID != uid {
			continue
		}
		if recurrenceID != "" && scope == "single" && k.RecurrenceID != recurrenceID {
			continue
		}
		if srcKind == "caldav" && ev.Href != "" {
			ev.DirtyState = "delete"
			ev.UpdatedUtc = s.nowFn().UTC().Unix()
			s.events[k] = ev
		} else {
			delete(s.events, k)
		}
		removed = true
	}
	if !removed {
		return false, nil
	}
	if err := s.saveEventsLocked(); err != nil {
		return false, err
	}
	s.rebuildCacheLocked()
	return true, nil
}

// PutEventDirect writes an event record directly (used by CalDAV sync engine without altering DirtyState).
func (s *Store) PutEventDirect(ev Event) error {
	return s.ApplySyncBatch([]Event{ev}, nil)
}

// PutEventsBatch writes multiple event records in a single save and occurrence cache rebuild.
func (s *Store) PutEventsBatch(upserts []Event) error {
	return s.ApplySyncBatch(upserts, nil)
}

// ApplySyncBatch applies all upserts and deletions with a single events.json write and cache rebuild.
func (s *Store) ApplySyncBatch(upserts []Event, deletes []EventKey) error {
	if len(upserts) == 0 && len(deletes) == 0 {
		return nil
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, ev := range upserts {
		s.events[EventKey{ev.SourceID, ev.UID, ev.RecurrenceID}] = ev
	}
	for _, k := range deletes {
		delete(s.events, k)
	}
	if err := s.saveEventsLocked(); err != nil {
		return err
	}
	s.rebuildCacheLocked()
	return nil
}

// RemoveEventDirect deletes an event record directly (used after confirmed remote DELETE).
func (s *Store) RemoveEventDirect(sourceID, uid, recurrenceID string) error {
	return s.ApplySyncBatch(nil, []EventKey{{sourceID, uid, recurrenceID}})
}

// SourceSyncCounts counts dirty/conflict items for a source.
func (s *Store) SourceSyncCounts(sourceID string) (pending, conflicts int) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	for _, ev := range s.events {
		if ev.SourceID != sourceID {
			continue
		}
		switch ev.DirtyState {
		case "upsert", "delete":
			pending++
		case "conflict":
			conflicts++
		}
	}
	return pending, conflicts
}

func setRRuleUntil(rrule string, untilUTC time.Time) string {
	untilStr := "UNTIL=" + untilUTC.UTC().Format("20060102T150405Z")
	parts := strings.Split(strings.TrimPrefix(rrule, "RRULE:"), ";")
	out := make([]string, 0, len(parts)+1)
	replaced := false
	for _, p := range parts {
		p = strings.TrimSpace(p)
		if p == "" {
			continue
		}
		up := strings.ToUpper(p)
		if strings.HasPrefix(up, "COUNT=") {
			continue // RFC 5545 forbids COUNT and UNTIL together.
		}
		if strings.HasPrefix(up, "UNTIL=") {
			out = append(out, untilStr)
			replaced = true
			continue
		}
		out = append(out, p)
	}
	if !replaced {
		out = append(out, untilStr)
	}
	return strings.Join(out, ";")
}

// ImportICSFile parses an .ics file and upserts all VEVENTs into targetSourceID.
func (s *Store) ImportICSFile(path, targetSourceID string) (int, error) {
	expanded := expandHome(path)
	data, err := os.ReadFile(expanded)
	if err != nil {
		return 0, err
	}
	return s.ImportICSString(string(data), targetSourceID)
}

// ImportICSString parses raw RFC 5545 ICS text and upserts all VEVENTs into targetSourceID.
func (s *Store) ImportICSString(raw, targetSourceID string) (int, error) {
	if targetSourceID == "" {
		targetSourceID = "local-personal"
	}
	events, err := ParseICSEvents(raw, targetSourceID)
	if err != nil {
		return 0, err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	var src Source
	found := false
	for _, candidate := range s.sources {
		if candidate.ID == targetSourceID {
			src = candidate
			found = true
			break
		}
	}
	if !found {
		return 0, fmt.Errorf("unknown target source: %s", targetSourceID)
	}
	if src.ReadOnly {
		return 0, fmt.Errorf("calendar source %q is read-only", targetSourceID)
	}
	count := 0
	for _, ev := range events {
		if err := validateEventFields(ev); err != nil {
			return 0, err
		}
		if src.Kind == "caldav" {
			ev.DirtyState = "upsert"
		} else {
			ev.DirtyState = "clean"
		}
		ev.UpdatedUtc = s.nowFn().UTC().Unix()
		s.events[EventKey{ev.SourceID, ev.UID, ev.RecurrenceID}] = ev
		count++
	}
	if err := s.saveEventsLocked(); err != nil {
		return 0, err
	}
	s.rebuildCacheLocked()
	return count, nil
}

// ExportICSFile writes events from sourceID (or all non-holiday events when empty) as an .ics file (0600).
func (s *Store) ExportICSFile(path, sourceID string) (int, error) {
	expanded := expandHome(path)
	var events []Event
	calName := "pale-flint"
	if sourceID != "" {
		if src, ok := s.GetSource(sourceID); ok {
			calName = src.Name
		}
		events = s.EventsForSource(sourceID)
	} else {
		events = s.AllEvents()
	}
	filtered := make([]Event, 0, len(events))
	for _, ev := range events {
		if ev.DirtyState == "delete" {
			continue
		}
		filtered = append(filtered, ev)
	}
	ics := ExportVCALENDAR(filtered, calName)
	dir := filepath.Dir(expanded)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return 0, err
	}
	tmp, err := os.CreateTemp(dir, ".export-*.ics")
	if err != nil {
		return 0, err
	}
	tmpName := tmp.Name()
	cleanup := func() {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
	}
	if err := tmp.Chmod(0o600); err != nil {
		cleanup()
		return 0, err
	}
	if _, err := tmp.WriteString(ics); err != nil {
		cleanup()
		return 0, err
	}
	if err := tmp.Sync(); err != nil {
		cleanup()
		return 0, err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return 0, err
	}
	if err := os.Rename(tmpName, expanded); err != nil {
		_ = os.Remove(tmpName)
		return 0, err
	}
	if err := os.Chmod(expanded, 0o600); err != nil {
		return 0, err
	}
	return len(filtered), nil
}

func expandHome(p string) string {
	s := strings.TrimSpace(p)
	if s == "~" {
		if h, err := os.UserHomeDir(); err == nil {
			return h
		}
		return s
	}
	if strings.HasPrefix(s, "~/") {
		if h, err := os.UserHomeDir(); err == nil {
			return filepath.Join(h, s[2:])
		}
	}
	return s
}
