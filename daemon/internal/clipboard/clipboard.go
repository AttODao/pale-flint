// SPDX-License-Identifier: GPL-3.0-or-later
package clipboard

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

const (
	DefaultMaxItems      = 100
	DefaultMaxTextBytes  = 262144
	DefaultMaxImageBytes = 10485760
)

// Entry matches ClipboardService's history entry schema.
type Entry struct {
	ID        string `json:"id"`
	Type      string `json:"type"` // "text" | "image"
	Mime      string `json:"mime"`
	Text      string `json:"text"`
	Preview   string `json:"preview"`
	ImagePath string `json:"imagePath"`
	Timestamp int64  `json:"timestamp"`
	Pinned    bool   `json:"pinned,omitempty"`
}

// IsSecretMimeList returns true if any MIME type indicates a password manager or secret payload.
func IsSecretMimeList(mimeTypes []string) bool {
	for _, m := range mimeTypes {
		low := strings.ToLower(strings.TrimSpace(m))
		if strings.Contains(low, "x-kde-passwordmanagerhint") ||
			strings.Contains(low, "x-anjutahint") ||
			strings.Contains(low, "password") ||
			strings.Contains(low, "secret") {
			return true
		}
	}
	return false
}

// Store manages in-memory deduplicated clipboard history with atomic JSON persistence.
type Store struct {
	mu            sync.Mutex
	stateDir      string
	dbPath        string
	imgDir        string
	maxItems      int
	maxTextBytes  int
	maxImageBytes int
	entries       []Entry
	pinned        map[string]bool
	seq           uint64
}

// NewStore initializes a clipboard Store backed by stateDir.
func NewStore(stateDir string, maxItems, maxTextBytes, maxImageBytes int) *Store {
	if maxItems <= 0 {
		maxItems = DefaultMaxItems
	}
	if maxTextBytes <= 0 {
		maxTextBytes = DefaultMaxTextBytes
	}
	if maxImageBytes <= 0 {
		maxImageBytes = DefaultMaxImageBytes
	}
	s := &Store{
		stateDir:      stateDir,
		dbPath:        filepath.Join(stateDir, "clipboard.json"),
		imgDir:        filepath.Join(stateDir, "images"),
		maxItems:      maxItems,
		maxTextBytes:  maxTextBytes,
		maxImageBytes: maxImageBytes,
		entries:       []Entry{},
		pinned:        make(map[string]bool),
	}
	s.loadLocked()
	return s
}

func (s *Store) loadLocked() {
	if s.stateDir == "" {
		return
	}
	_ = os.MkdirAll(s.imgDir, 0o700)
	b, err := os.ReadFile(s.dbPath)
	if err != nil {
		return
	}
	var list []Entry
	if json.Unmarshal(b, &list) == nil {
		s.entries = list
		for _, e := range list {
			if e.Pinned {
				s.pinned[e.ID] = true
			}
		}
	}
}

func (s *Store) saveLocked() error {
	if s.stateDir == "" {
		return nil
	}
	if err := os.MkdirAll(s.stateDir, 0o700); err != nil {
		return err
	}
	b, err := json.Marshal(s.entries)
	if err != nil {
		return err
	}
	b = append(b, '\n')
	tmp, err := os.CreateTemp(s.stateDir, ".clipboard-*.tmp")
	if err != nil {
		return err
	}
	tmpPath := tmp.Name()
	if _, err := tmp.Write(b); err != nil {
		_ = tmp.Close()
		_ = os.Remove(tmpPath)
		return err
	}
	if err := tmp.Chmod(0o600); err != nil {
		_ = tmp.Close()
		_ = os.Remove(tmpPath)
		return err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return err
	}
	return os.Rename(tmpPath, s.dbPath)
}

func makePreview(text string) string {
	clean := strings.Join(strings.Fields(text), " ")
	runes := []rune(clean)
	if len(runes) > 120 {
		return string(runes[:120]) + "…"
	}
	return clean
}

// AddText inserts or deduplicates a text clipboard item, enforcing size and secret-MIME filters.
func (s *Store) AddText(text string, mimeTypes []string, nowMs int64) (bool, error) {
	if IsSecretMimeList(mimeTypes) {
		return false, nil
	}
	if len(text) == 0 || len(text) > s.maxTextBytes {
		return false, nil
	}
	if strings.TrimSpace(text) == "" {
		return false, nil
	}
	if nowMs <= 0 {
		nowMs = time.Now().UnixMilli()
	}

	s.mu.Lock()
	defer s.mu.Unlock()

	// Deduplicate: if exact text exists, promote it to the front preserving ID & pin status.
	for i, e := range s.entries {
		if e.Type == "text" && e.Text == text {
			e.Timestamp = nowMs
			s.entries = append([]Entry{e}, append(s.entries[:i], s.entries[i+1:]...)...)
			return true, s.saveLocked()
		}
	}

	s.seq++
	id := fmt.Sprintf("clip-%d-%d", nowMs, s.seq)
	entry := Entry{
		ID:        id,
		Type:      "text",
		Mime:      "text/plain",
		Text:      text,
		Preview:   makePreview(text),
		Timestamp: nowMs,
	}
	s.entries = append([]Entry{entry}, s.entries...)
	s.pruneLocked()
	return true, s.saveLocked()
}

// AddImage stores an image payload under imgDir, enforcing size and secret-MIME filters.
func (s *Store) AddImage(mime string, data []byte, mimeTypes []string, nowMs int64) (bool, error) {
	if IsSecretMimeList(mimeTypes) {
		return false, nil
	}
	if len(data) == 0 || len(data) > s.maxImageBytes {
		return false, nil
	}
	if nowMs <= 0 {
		nowMs = time.Now().UnixMilli()
	}

	ext := "png"
	switch mime {
	case "image/jpeg":
		ext = "jpg"
	case "image/webp":
		ext = "webp"
	}

	s.mu.Lock()
	defer s.mu.Unlock()

	s.seq++
	id := fmt.Sprintf("clip-%d-%d", nowMs, s.seq)
	imgPath := ""
	if s.imgDir != "" {
		_ = os.MkdirAll(s.imgDir, 0o700)
		imgPath = filepath.Join(s.imgDir, id+"."+ext)
		if err := os.WriteFile(imgPath, data, 0o600); err != nil {
			return false, err
		}
	}

	entry := Entry{
		ID:        id,
		Type:      "image",
		Mime:      mime,
		Preview:   fmt.Sprintf("Image (%s, %d B)", mime, len(data)),
		ImagePath: imgPath,
		Timestamp: nowMs,
	}
	s.entries = append([]Entry{entry}, s.entries...)
	s.pruneLocked()
	return true, s.saveLocked()
}

func (s *Store) pruneLocked() {
	if len(s.entries) <= s.maxItems {
		return
	}
	// Keep pinned entries plus newest unpinned up to maxItems.
	kept := make([]Entry, 0, s.maxItems)
	pruned := make([]Entry, 0)
	for _, e := range s.entries {
		if len(kept) < s.maxItems || e.Pinned || s.pinned[e.ID] {
			kept = append(kept, e)
		} else {
			pruned = append(pruned, e)
		}
	}
	s.entries = kept
	for _, p := range pruned {
		if p.Type == "image" && p.ImagePath != "" && strings.HasPrefix(p.ImagePath, s.imgDir+string(os.PathSeparator)) {
			_ = os.Remove(p.ImagePath)
		}
	}
}

// List returns a snapshot copy of all entries.
func (s *Store) List() []Entry {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([]Entry, len(s.entries))
	copy(out, s.entries)
	return out
}

// Delete removes an entry by ID and cleans up any associated image file.
func (s *Store) Delete(id string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i, e := range s.entries {
		if e.ID == id {
			if e.Type == "image" && e.ImagePath != "" && strings.HasPrefix(e.ImagePath, s.imgDir+string(os.PathSeparator)) {
				_ = os.Remove(e.ImagePath)
			}
			delete(s.pinned, id)
			s.entries = append(s.entries[:i], s.entries[i+1:]...)
			_ = s.saveLocked()
			return true
		}
	}
	return false
}

// Clear removes all entries (or only unpinned entries when includePinned is false).
func (s *Store) Clear(includePinned bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	kept := make([]Entry, 0)
	for _, e := range s.entries {
		if !includePinned && (e.Pinned || s.pinned[e.ID]) {
			kept = append(kept, e)
		} else if e.Type == "image" && e.ImagePath != "" && strings.HasPrefix(e.ImagePath, s.imgDir+string(os.PathSeparator)) {
			_ = os.Remove(e.ImagePath)
		}
	}
	if includePinned {
		s.pinned = make(map[string]bool)
	}
	s.entries = kept
	_ = s.saveLocked()
}

// TogglePin toggles the pinned flag for an entry ID and returns the new pinned state.
func (s *Store) TogglePin(id string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	next := !s.pinned[id]
	if next {
		s.pinned[id] = true
	} else {
		delete(s.pinned, id)
	}
	for i := range s.entries {
		if s.entries[i].ID == id {
			s.entries[i].Pinned = next
			break
		}
	}
	_ = s.saveLocked()
	return next
}

// Service supervises a single long-lived `wl-paste --watch` child and exposes clipboard RPCs.
type Service struct {
	srv   *server.Server
	store *Store
}

// New creates a new clipboard service backed by stateDir.
func New(srv *server.Server, stateDir string) *Service {
	s := &Service{
		srv:   srv,
		store: NewStore(stateDir, DefaultMaxItems, DefaultMaxTextBytes, DefaultMaxImageBytes),
	}
	srv.RegisterMethod("clipboard.list", s.handleList)
	srv.RegisterMethod("clipboard.delete", s.handleDelete)
	srv.RegisterMethod("clipboard.clear", s.handleClear)
	srv.RegisterMethod("clipboard.pin", s.handlePin)
	srv.RegisterMethod("clipboard.copy", s.handleCopy)
	return s
}

func (s *Service) publish() {
	s.srv.Publish("clipboard", map[string]any{
		"entries": s.store.List(),
	}, true)
}

func (s *Service) handleList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	return map[string]any{"entries": s.store.List()}, nil
}

func (s *Service) handleDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	deleted := s.store.Delete(p.ID)
	s.publish()
	return map[string]any{"deleted": deleted, "entries": s.store.List()}, nil
}

func (s *Service) handleClear(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		IncludePinned bool `json:"includePinned"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	s.store.Clear(p.IncludePinned)
	s.publish()
	return map[string]any{"entries": s.store.List()}, nil
}

func (s *Service) handlePin(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	pinned := s.store.TogglePin(p.ID)
	s.publish()
	return map[string]any{"id": p.ID, "pinned": pinned, "entries": s.store.List()}, nil
}

func (s *Service) handleCopy(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID   string `json:"id"`
		Text string `json:"text"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	wlCopy, err := exec.LookPath("wl-copy")
	if err != nil {
		return nil, err
	}
	if p.Text != "" {
		cmd := exec.CommandContext(ctx, wlCopy)
		cmd.Stdin = strings.NewReader(p.Text)
		if err := cmd.Run(); err != nil {
			return nil, err
		}
		return map[string]any{"copied": true}, nil
	}
	for _, e := range s.store.List() {
		if e.ID != p.ID {
			continue
		}
		if e.Type == "image" && e.ImagePath != "" {
			data, err := os.ReadFile(e.ImagePath)
			if err != nil {
				return nil, err
			}
			cmd := exec.CommandContext(ctx, wlCopy, "--type", e.Mime)
			cmd.Stdin = strings.NewReader(string(data))
			if err := cmd.Run(); err != nil {
				return nil, err
			}
			return map[string]any{"copied": true}, nil
		}
		cmd := exec.CommandContext(ctx, wlCopy)
		cmd.Stdin = strings.NewReader(e.Text)
		if err := cmd.Run(); err != nil {
			return nil, err
		}
		return map[string]any{"copied": true}, nil
	}
	return map[string]any{"copied": false}, nil
}

// Run supervises a single long-lived `wl-paste --watch` child over a pipe (0 forks at idle).
func (s *Service) Run(ctx context.Context) {
	s.publish()
	if os.Getenv("WAYLAND_DISPLAY") == "" {
		return
	}
	wlPaste, err := exec.LookPath("wl-paste")
	if err != nil {
		return
	}

	backoff := time.Second
	sleepBackoff := func() bool {
		timer := time.NewTimer(backoff)
		defer timer.Stop()
		select {
		case <-ctx.Done():
			return false
		case <-timer.C:
		}
		if backoff < 30*time.Second {
			backoff *= 2
			if backoff > 30*time.Second {
				backoff = 30 * time.Second
			}
		}
		return true
	}

	for {
		if ctx.Err() != nil {
			return
		}
		started := time.Now()
		cmd := exec.CommandContext(ctx, wlPaste, "--watch", "sh", "-c", "printf 'change\\n'")
		stdout, err := cmd.StdoutPipe()
		if err != nil {
			if !sleepBackoff() {
				return
			}
			continue
		}
		if err := cmd.Start(); err != nil {
			if !sleepBackoff() {
				return
			}
			continue
		}

		sc := bufio.NewScanner(stdout)
		for sc.Scan() {
			s.captureCurrentClipboard(ctx, wlPaste)
		}
		_ = cmd.Wait()
		if ctx.Err() != nil {
			return
		}
		if time.Since(started) >= 2*time.Second {
			backoff = time.Second
			continue
		}
		if !sleepBackoff() {
			return
		}
	}
}

func (s *Service) captureCurrentClipboard(ctx context.Context, wlPaste string) {
	cCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()

	typesOut, err := exec.CommandContext(cCtx, wlPaste, "--list-types").Output()
	if err != nil {
		return
	}
	types := strings.Split(strings.TrimSpace(string(typesOut)), "\n")
	if IsSecretMimeList(types) {
		return
	}

	imgMime := ""
	for _, t := range types {
		switch strings.TrimSpace(t) {
		case "image/png":
			imgMime = "image/png"
		case "image/jpeg":
			if imgMime == "" {
				imgMime = "image/jpeg"
			}
		case "image/webp":
			if imgMime == "" {
				imgMime = "image/webp"
			}
		}
	}

	if imgMime != "" {
		data, err := exec.CommandContext(cCtx, wlPaste, "--type", imgMime).Output()
		if err == nil && len(data) > 0 {
			if changed, _ := s.store.AddImage(imgMime, data, types, time.Now().UnixMilli()); changed {
				s.publish()
			}
		}
		return
	}

	txtOut, err := exec.CommandContext(cCtx, wlPaste, "--no-newline").Output()
	if err != nil || len(txtOut) == 0 {
		return
	}
	if changed, _ := s.store.AddText(string(txtOut), types, time.Now().UnixMilli()); changed {
		s.publish()
	}
}
