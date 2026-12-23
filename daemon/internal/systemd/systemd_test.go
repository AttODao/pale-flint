// SPDX-License-Identifier: GPL-3.0-or-later
package systemd

import "testing"

func TestEscapeUnitPath(t *testing.T) {
	got := EscapeUnitPath("waydroid-container.service")
	want := "/org/freedesktop/systemd1/unit/waydroid_2dcontainer_2eservice"
	if got != want {
		t.Fatalf("EscapeUnitPath = %q, want %q", got, want)
	}
	if !IsActiveState("active") || !IsActiveState("activating") || IsActiveState("inactive") {
		t.Fatalf("IsActiveState mismatch")
	}
}
