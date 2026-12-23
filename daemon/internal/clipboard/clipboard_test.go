// SPDX-License-Identifier: GPL-3.0-or-later
package clipboard

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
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
