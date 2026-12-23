// SPDX-License-Identifier: GPL-3.0-or-later
package clipboard

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
	"unicode/utf8"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

func TestClipboardDedupSecretAndPersistence(t *testing.T) {
	dir := t.TempDir()
	st := NewStore(dir, 3, 64, 128)

	// 1. Secret MIME filtering
	added, err := st.AddText("s3cr3t-password", []string{"text/plain", "x-kde-passwordManagerHint"}, 1000)
	if err != nil || added {
		t.Fatalf("expected secret MIME payload to be skipped, added=%v err=%v", added, err)
	}

	// 2. Oversized text rejected
	added, err = st.AddText(strings.Repeat("a", 100), []string{"text/plain"}, 1001)
	if err != nil || added {
		t.Fatalf("expected oversized text to be skipped")
	}

	// 3. Normal add & deduplication
	if ok, err := st.AddText("alpha", []string{"text/plain"}, 1000); !ok || err != nil {
		t.Fatalf("add alpha failed: %v", err)
	}
	if ok, err := st.AddText("beta", []string{"text/plain"}, 2000); !ok || err != nil {
		t.Fatalf("add beta failed: %v", err)
	}
	if ok, err := st.AddText("alpha", []string{"text/plain"}, 3000); !ok || err != nil {
		t.Fatalf("dedup alpha failed: %v", err)
	}

	list := st.List()
	if len(list) != 2 || list[0].Text != "alpha" || list[0].Timestamp != 3000 || list[1].Text != "beta" {
		t.Fatalf("expected deduplicated [alpha@3000, beta@2000], got %+v", list)
	}

	// 4. Pin and clear unpinned
	alphaID := list[0].ID
	if !st.TogglePin(alphaID) {
		t.Fatalf("expected alpha pinned")
	}
	st.Clear(false)
	list = st.List()
	if len(list) != 1 || list[0].ID != alphaID {
		t.Fatalf("expected pinned entry preserved after Clear(false), got %+v", list)
	}

	// 5. Persistence & 0600 permissions
	dbPath := filepath.Join(dir, "clipboard.json")
	info, err := os.Stat(dbPath)
	if err != nil {
		t.Fatalf("stat db: %v", err)
	}
	if info.Mode().Perm() != 0o600 {
		t.Fatalf("expected 0600 db perms, got %o", info.Mode().Perm())
	}

	reloaded := NewStore(dir, 3, 64, 128)
	if len(reloaded.List()) != 1 || reloaded.List()[0].Text != "alpha" {
		t.Fatalf("expected reloaded store to contain alpha, got %+v", reloaded.List())
	}
}

func TestMakePreviewUTF8(t *testing.T) {
	// 1. Japanese text <= 120 runes (even though > 120 bytes) must not be truncated.
	jpShort := strings.Repeat("あ", 50) // 150 bytes, 50 runes
	if got := makePreview(jpShort); got != jpShort {
		t.Fatalf("expected 50-rune Japanese text not truncated, got %q", got)
	}

	// 2. Japanese text > 120 runes must slice cleanly on rune boundary and stay valid UTF-8.
	jpLong := strings.Repeat("日本語テスト", 30) // 180 runes
	gotJP := makePreview(jpLong)
	if !utf8.ValidString(gotJP) {
		t.Fatalf("Japanese preview is invalid UTF-8: %q", gotJP)
	}
	if !strings.HasSuffix(gotJP, "…") {
		t.Fatalf("expected ellipsis suffix on truncated Japanese preview: %q", gotJP)
	}
	if rc := utf8.RuneCountInString(gotJP); rc != 121 {
		t.Fatalf("expected 121 runes (120 + ellipsis), got %d", rc)
	}

	// 3. Mixed ASCII + 4-byte emoji crossing the 120-byte mark must remain valid UTF-8.
	emojiLong := strings.Repeat("a", 118) + strings.Repeat("🎉🚀🧪", 10) // 148 runes
	gotEmoji := makePreview(emojiLong)
	if !utf8.ValidString(gotEmoji) {
		t.Fatalf("emoji preview is invalid UTF-8: %q", gotEmoji)
	}
	if rc := utf8.RuneCountInString(gotEmoji); rc != 121 {
		t.Fatalf("expected 121 runes for emoji preview, got %d", rc)
	}
	if !strings.HasSuffix(gotEmoji, "…") {
		t.Fatalf("expected ellipsis suffix on truncated emoji preview: %q", gotEmoji)
	}
}

func TestRunBackoffOnImmediateExit(t *testing.T) {
	binDir := t.TempDir()
	logFile := filepath.Join(binDir, "invocations.log")
	wlPastePath := filepath.Join(binDir, "wl-paste")
	script := "#!/bin/sh\necho tick >> '" + logFile + "'\nexit 0\n"
	if err := os.WriteFile(wlPastePath, []byte(script), 0o755); err != nil {
		t.Fatalf("write fake wl-paste: %v", err)
	}

	t.Setenv("WAYLAND_DISPLAY", "wayland-test")
	t.Setenv("PATH", binDir+":"+os.Getenv("PATH"))

	srv := server.New(filepath.Join(t.TempDir(), "pale-flintd.sock"))
	svc := New(srv, t.TempDir())
	ctx, cancel := context.WithTimeout(context.Background(), 250*time.Millisecond)
	defer cancel()

	done := make(chan struct{})
	go func() {
		defer close(done)
		svc.Run(ctx)
	}()

	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatalf("clipboard Run did not exit promptly on context cancel")
	}

	raw, err := os.ReadFile(logFile)
	if err != nil {
		t.Fatalf("read invocations log: %v", err)
	}
	lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
	if len(lines) != 1 {
		t.Fatalf("expected wl-paste to run once before 1s backoff, got %d invocations", len(lines))
	}
}
