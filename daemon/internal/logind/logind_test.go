// SPDX-License-Identifier: GPL-3.0-or-later
package logind

import (
	"os"
	"path/filepath"
	"testing"
)

func TestBuildSleepEvent(t *testing.T) {
	ev := BuildSleepEvent(true, "")
	if !ev.Sleeping {
		t.Fatalf("expected sleeping=true")
	}

	dir := t.TempDir()
	reasonFile := filepath.Join(dir, "wake-reason")

	if err := os.WriteFile(reasonFile, []byte("WoWLAN\n"), 0o600); err != nil {
		t.Fatalf("write reason: %v", err)
	}
	ev = BuildSleepEvent(false, reasonFile)
	if ev.Sleeping || !ev.Dark || ev.Reason != "wowlan" {
		t.Fatalf("expected dark wowlan wake, got %+v", ev)
	}

	if err := os.WriteFile(reasonFile, []byte("power_button\n"), 0o600); err != nil {
		t.Fatalf("write reason: %v", err)
	}
	ev = BuildSleepEvent(false, reasonFile)
	if ev.Sleeping || ev.Dark || ev.Reason != "user" {
		t.Fatalf("expected user wake, got %+v", ev)
	}
}
