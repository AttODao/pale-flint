// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

// Config configures the calendar daemon service.
type Config struct {
	StateDir    string
	ConfigPath  string // defaults to PALE_FLINT_CONFIG or ~/.config/pale-flint/config.json
	SecretStore *remote.SecretStore
	HTTPClient  *http.Client
	NowFn       func() time.Time
}

// Service owns offline calendar storage, Japanese holidays, CalDAV sync, reminders, and RPCs.
type Service struct {
	srv     *server.Server
	store   *Store
	client  *CalDAVClient
	secrets *remote.SecretStore
	nowFn   func() time.Time

	remMu             sync.Mutex
	firedAlarms       map[string]time.Time
	lastReminderCheck time.Time
	lastPollTime      map[string]time.Time
	syncInFlight      map[string]bool
}

func defaultConfigPath() string {
	if p := os.Getenv("PALE_FLINT_CONFIG"); p != "" {
		return p
	}
	if xdg := os.Getenv("XDG_CONFIG_HOME"); xdg != "" {
		return filepath.Join(xdg, "pale-flint", "config.json")
	}
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		return filepath.Join(home, ".config", "pale-flint", "config.json")
	}
	return ""
}

// New creates a calendar Service and registers all calendar.* RPC handlers on srv.
func New(srv *server.Server, cfg Config) *Service {
	nowFn := cfg.NowFn
	if nowFn == nil {
		nowFn = time.Now
	}
	cfgPath := cfg.ConfigPath
	if cfgPath == "" {
		cfgPath = defaultConfigPath()
	}
	client := NewCalDAVClient(cfg.SecretStore, cfg.HTTPClient)
	s := &Service{
		srv:          srv,
		store:        NewStore(cfg.StateDir, cfgPath, nowFn),
		client:       client,
		secrets:      client.secrets,
		nowFn:        nowFn,
		firedAlarms:  make(map[string]time.Time),
		lastPollTime: make(map[string]time.Time),
		syncInFlight: make(map[string]bool),
	}
	if srv != nil {
		s.registerRPCs()
	}
	return s
}

// Store exposes the underlying calendar Store for unit tests.
func (s *Service) Store() *Store {
	return s.store
}

// IsHoliday implements HolidayChecker for daemon/internal/clock alarms.
// Always evaluates package-level Japanese national holidays regardless of UI visibility.
func (s *Service) IsHoliday(dateYYYYMMDD string) (bool, string) {
	return IsHoliday(dateYYYYMMDD)
}

// LogFocusBlock writes a completed Focus work block as a VEVENT into sourceID (default "local-focus").
func (s *Service) LogFocusBlock(summary string, start, end time.Time, sourceID string) error {
	if sourceID == "" {
		sourceID = "local-focus"
	}
	if src, ok := s.store.GetSource(sourceID); !ok || src.ReadOnly {
		sourceID = "local-focus"
	}
	title := summary
	if title == "" {
		title = "Focus Session"
	}
	ev := Event{
		SourceID:   sourceID,
		Summary:    "[Focus] " + title,
		DTStartUtc: start.UTC().Unix(),
		DTEndUtc:   end.UTC().Unix(),
		TZID:       DefaultTZID,
		AllDay:     false,
		Transp:     "OPAQUE",
		UpdatedUtc: s.nowFn().UTC().Unix(),
	}
	saved, err := s.store.UpsertEvent(ev, "all")
	if err != nil {
		return err
	}
	s.emitEventsChanged("focus_log", saved.SourceID)
	return nil
}

func (s *Service) registerRPCs() {
	s.srv.RegisterMethod("calendar.source.list", s.rpcSourceList)
	s.srv.RegisterMethod("calendar.source.upsert", s.rpcSourceUpsert)
	s.srv.RegisterMethod("calendar.source.delete", s.rpcSourceDelete)
	s.srv.RegisterMethod("calendar.source.setVisible", s.rpcSourceSetVisible)
	s.srv.RegisterMethod("calendar.source.syncNow", s.rpcSourceSyncNow)

	s.srv.RegisterMethod("calendar.event.listRange", s.rpcEventListRange)
	s.srv.RegisterMethod("calendar.event.quickAdd", s.rpcEventQuickAdd)
	s.srv.RegisterMethod("calendar.event.upsert", s.rpcEventUpsert)
	s.srv.RegisterMethod("calendar.event.delete", s.rpcEventDelete)
	s.srv.RegisterMethod("calendar.event.resolveConflict", s.rpcEventResolveConflict)

	s.srv.RegisterMethod("calendar.ics.import", s.rpcICSImport)
	s.srv.RegisterMethod("calendar.ics.export", s.rpcICSExport)
}

func (s *Service) emitEventsChanged(reason, sourceID string) {
	if s.srv == nil {
		return
	}
	s.srv.Publish("calendar.eventsChanged", map[string]any{
		"reason":     reason,
		"sourceId":   sourceID,
		"updatedUtc": s.nowFn().UTC().Unix(),
	}, false)
}

func (s *Service) emitSyncState(st SyncStatus) {
	if s.srv == nil {
		return
	}
	s.srv.Publish("calendar.syncStateChanged", st, true)
}

// Run supervises periodic VALARM reminder dispatch and non-blocking CalDAV/webcal polling.
func (s *Service) Run(ctx context.Context) {
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case now := <-ticker.C:
			s.checkReminders(now)
			s.pollDueSources(ctx, now)
		}
	}
}

const reminderRetention = 48 * time.Hour

func (s *Service) checkReminders(now time.Time) {
	if s.srv == nil {
		return
	}
	nowUtc := now.UTC().Unix()
	s.remMu.Lock()
	windowStart := s.lastReminderCheck
	if windowStart.IsZero() {
		windowStart = now.Add(-60 * time.Second)
	}
	windowStartUtc := windowStart.UTC().Unix()
	s.lastReminderCheck = now
	s.remMu.Unlock()

	occs := s.store.ListRange(windowStartUtc-3600, nowUtc+86400*7, false)
	s.remMu.Lock()
	defer s.remMu.Unlock()
	for _, occ := range occs {
		if len(occ.VAlarms) == 0 {
			continue
		}
		for _, off := range occ.VAlarms {
			fireAt := occ.StartUtc + int64(off)
			if fireAt <= windowStartUtc || fireAt > nowUtc {
				continue
			}
			key := fmt.Sprintf("%s|%s|%d|%d", occ.SourceID, occ.UID, occ.StartUtc, off)
			if _, seen := s.firedAlarms[key]; seen {
				continue
			}
			s.firedAlarms[key] = now
			s.srv.Publish("calendar.reminderFired", map[string]any{
				"sourceId":  occ.SourceID,
				"uid":       occ.UID,
				"summary":   occ.Summary,
				"location":  occ.Location,
				"startUtc":  occ.StartUtc,
				"offsetSec": off,
			}, false)
		}
	}
	for k, firedAt := range s.firedAlarms {
		if now.Sub(firedAt) > reminderRetention {
			delete(s.firedAlarms, k)
		}
	}
}

func (s *Service) syncSourceAsync(ctx context.Context, src Source, emitSyncing bool) {
	s.remMu.Lock()
	if s.syncInFlight[src.ID] {
		s.remMu.Unlock()
		return
	}
	s.syncInFlight[src.ID] = true
	s.remMu.Unlock()

	if emitSyncing {
		s.emitSyncState(SyncStatus{SourceID: src.ID, State: "syncing"})
	}
	go func() {
		defer func() {
			s.remMu.Lock()
			delete(s.syncInFlight, src.ID)
			s.remMu.Unlock()
		}()
		st := s.client.SyncSource(ctx, s.store, src)
		s.emitSyncState(st)
		if st.UpdatedCount > 0 || st.DeletedCount > 0 || st.ConflictCount > 0 {
			s.emitEventsChanged("sync", src.ID)
		}
	}()
}

func (s *Service) pollDueSources(ctx context.Context, now time.Time) {
	for _, src := range s.store.ListSources() {
		if (src.Kind != "caldav" && src.Kind != "webcal") || src.URL == "" || src.PollIntervalSec <= 0 {
			continue
		}
		s.remMu.Lock()
		last := s.lastPollTime[src.ID]
		inFlight := s.syncInFlight[src.ID]
		due := !inFlight && (last.IsZero() || now.Sub(last) >= time.Duration(src.PollIntervalSec)*time.Second)
		if due {
			s.lastPollTime[src.ID] = now
		}
		s.remMu.Unlock()
		if !due {
			continue
		}
		s.syncSourceAsync(ctx, src, false)
	}
}

func (s *Service) rpcSourceList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	sources := s.store.ListSources()
	return map[string]any{"sources": sources}, nil
}

func (s *Service) rpcSourceUpsert(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var req struct {
		Source
		Visible  *bool  `json:"visible,omitempty"`
		Password string `json:"password,omitempty"`
	}
	if err := json.Unmarshal(params, &req); err != nil {
		return nil, fmt.Errorf("invalid calendar.source.upsert params: %w", err)
	}
	src := req.Source
	src.ID = strings.TrimSpace(src.ID)
	src.Name = strings.TrimSpace(src.Name)
	src.Kind = strings.TrimSpace(src.Kind)
	src.URL = strings.TrimSpace(src.URL)
	src.Username = strings.TrimSpace(src.Username)
	src.SecretRef = strings.TrimSpace(src.SecretRef)

	if src.Kind == "" {
		src.Kind = "local"
	}
	switch src.Kind {
	case "local", "caldav", "webcal", "builtin_holidays":
	default:
		return nil, fmt.Errorf("unsupported calendar source kind: %s", src.Kind)
	}
	if src.Name == "" {
		return nil, fmt.Errorf("calendar source name is required")
	}

	existing, hadExisting := Source{}, false
	if src.ID != "" {
		existing, hadExisting = s.store.GetSource(src.ID)
	}
	if req.Visible != nil {
		src.Visible = *req.Visible
	} else if hadExisting {
		src.Visible = existing.Visible
	} else {
		src.Visible = true
	}

	if src.Kind == "caldav" || src.Kind == "webcal" {
		normalizedURL, err := ValidateCalDAVURL(src.URL, src.AllowInsecure)
		if err != nil {
			return nil, err
		}
		src.URL = normalizedURL
		if src.PollIntervalSec <= 0 {
			src.PollIntervalSec = 300
		}
		if src.Kind == "webcal" {
			src.ReadOnly = true
		}
	}

	if hadExisting {
		if req.Password == "" && src.SecretRef == "" {
			src.SecretRef = existing.SecretRef
		}
		if src.URL == existing.URL {
			if src.CTag == "" {
				src.CTag = existing.CTag
			}
			if src.SyncToken == "" {
				src.SyncToken = existing.SyncToken
			}
			if src.LastSyncUtc == 0 {
				src.LastSyncUtc = existing.LastSyncUtc
			}
		}
	}

	if src.SecretRef != "" && !strings.HasPrefix(src.SecretRef, "path:") && !strings.HasPrefix(src.SecretRef, "keyring:") {
		return nil, fmt.Errorf("unsupported secretRef prefix (expected path: or keyring:)")
	}
	if src.ID == "" {
		src.ID = s.store.GenerateSourceID(src.Kind, src.Name)
	}

	storedNewSecret := false
	if req.Password != "" && (src.Kind == "caldav" || src.Kind == "webcal") {
		if err := s.secrets.Store("caldav", src.ID, req.Password); err != nil {
			return nil, fmt.Errorf("failed to store calendar password in keyring: %w", err)
		}
		src.SecretRef = "keyring:caldav:" + src.ID
		storedNewSecret = !hadExisting
	}

	saved, err := s.store.UpsertSource(src)
	if err != nil {
		if storedNewSecret {
			_ = s.secrets.Clear("caldav", src.ID)
		}
		return nil, err
	}
	s.emitEventsChanged("source_upsert", saved.ID)
	if saved.Kind == "caldav" || saved.Kind == "webcal" {
		s.syncSourceAsync(ctx, saved, true)
	}
	return map[string]any{"source": saved}, nil
}

func (s *Service) rpcSourceDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.source.delete params: %w", err)
	}
	existing, hadExisting := s.store.GetSource(p.ID)
	deleted, err := s.store.DeleteSource(p.ID)
	if err != nil {
		return nil, err
	}
	if deleted {
		if hadExisting && strings.HasPrefix(existing.SecretRef, "keyring:") {
			key := strings.TrimPrefix(existing.SecretRef, "keyring:")
			kind := "caldav"
			account := key
			if idx := strings.IndexByte(key, ':'); idx > 0 {
				kind = key[:idx]
				account = key[idx+1:]
			}
			_ = s.secrets.Clear(kind, account)
		}
		s.emitEventsChanged("source_delete", p.ID)
	}
	return map[string]any{"deleted": deleted}, nil
}

func (s *Service) rpcSourceSetVisible(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID      string `json:"id"`
		Visible bool   `json:"visible"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.source.setVisible params: %w", err)
	}
	src, err := s.store.SetSourceVisible(p.ID, p.Visible)
	if err != nil {
		return nil, err
	}
	s.emitEventsChanged("visibility", src.ID)
	return map[string]any{"source": src}, nil
}

func (s *Service) rpcSourceSyncNow(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		SourceID string `json:"sourceId"`
	}
	if len(params) > 0 {
		if err := json.Unmarshal(params, &p); err != nil {
			return nil, fmt.Errorf("invalid calendar.source.syncNow params: %w", err)
		}
	}
	if p.SourceID == "" || p.SourceID == "all" {
		ids := make([]string, 0)
		for _, src := range s.store.ListSources() {
			if src.Kind != "caldav" && src.Kind != "webcal" {
				continue
			}
			ids = append(ids, src.ID)
			s.syncSourceAsync(ctx, src, true)
		}
		return map[string]any{"started": true, "sourceIds": ids}, nil
	}
	src, ok := s.store.GetSource(p.SourceID)
	if !ok {
		return nil, fmt.Errorf("source not found: %s", p.SourceID)
	}
	s.syncSourceAsync(ctx, src, true)
	return map[string]any{"started": true, "sourceIds": []string{src.ID}}, nil
}

func (s *Service) rpcEventListRange(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		StartUtc      int64 `json:"startUtc"`
		EndUtc        int64 `json:"endUtc"`
		IncludeHidden bool  `json:"includeHidden"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.event.listRange params: %w", err)
	}
	occs := s.store.ListRange(p.StartUtc, p.EndUtc, p.IncludeHidden)
	return map[string]any{"occurrences": occs}, nil
}

func (s *Service) rpcEventQuickAdd(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Input  string `json:"input"`
		Commit bool   `json:"commit"`
		TZID   string `json:"tzid"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.event.quickAdd params: %w", err)
	}
	res := ParseQuickAdd(p.Input, s.nowFn(), p.TZID, s.store.ListSources())
	if p.Commit && res.DraftEvent.Summary != "" {
		saved, err := s.store.UpsertEvent(res.DraftEvent, "all")
		if err != nil {
			return nil, err
		}
		res.Committed = true
		res.Event = &saved
		s.emitEventsChanged("quick_add", saved.SourceID)
	}
	return res, nil
}

func (s *Service) rpcEventUpsert(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Event Event  `json:"event"`
		Scope string `json:"scope"` // "single" | "future" | "all"
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.event.upsert params: %w", err)
	}
	saved, err := s.store.UpsertEvent(p.Event, p.Scope)
	if err != nil {
		return nil, err
	}
	s.emitEventsChanged("upsert", saved.SourceID)
	return map[string]any{"event": saved}, nil
}

func (s *Service) rpcEventDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		SourceID     string `json:"sourceId"`
		UID          string `json:"uid"`
		RecurrenceID string `json:"recurrenceId"`
		Scope        string `json:"scope"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.event.delete params: %w", err)
	}
	deleted, err := s.store.DeleteEvent(p.SourceID, p.UID, p.RecurrenceID, p.Scope)
	if err != nil {
		return nil, err
	}
	if deleted {
		s.emitEventsChanged("delete", p.SourceID)
	}
	return map[string]any{"deleted": deleted}, nil
}

func (s *Service) rpcEventResolveConflict(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		SourceID     string `json:"sourceId"`
		UID          string `json:"uid"`
		RecurrenceID string `json:"recurrenceId"`
		Resolution   string `json:"resolution"` // "keepLocal" | "acceptRemote" | "duplicateLocal"
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.event.resolveConflict params: %w", err)
	}
	ev, err := s.client.ResolveConflict(ctx, s.store, p.SourceID, p.UID, p.RecurrenceID, p.Resolution)
	if err != nil {
		return nil, err
	}
	s.emitEventsChanged("conflict_resolved", p.SourceID)
	return map[string]any{"event": ev}, nil
}

func (s *Service) rpcICSImport(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path           string `json:"path"`
		Content        string `json:"content"`
		TargetSourceID string `json:"targetSourceId"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.ics.import params: %w", err)
	}
	var count int
	var err error
	if p.Content != "" {
		count, err = s.store.ImportICSString(p.Content, p.TargetSourceID)
	} else {
		count, err = s.store.ImportICSFile(p.Path, p.TargetSourceID)
	}
	if err != nil {
		return nil, err
	}
	target := p.TargetSourceID
	if target == "" {
		target = "local-personal"
	}
	s.emitEventsChanged("ics_import", target)
	return map[string]any{"imported": count, "targetSourceId": target}, nil
}

func (s *Service) rpcICSExport(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path     string `json:"path"`
		SourceID string `json:"sourceId"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid calendar.ics.export params: %w", err)
	}
	count, err := s.store.ExportICSFile(p.Path, p.SourceID)
	if err != nil {
		return nil, err
	}
	return map[string]any{"exported": count, "path": expandHome(p.Path)}, nil
}
