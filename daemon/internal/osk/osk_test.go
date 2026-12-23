// SPDX-License-Identifier: GPL-3.0-or-later
package osk

import "testing"

func TestParseFcitxDebugInfo(t *testing.T) {
	// Shell's own IC should be ignored
	shellOnly := `Group [default]:
  IC [abc] program:/nix/store/xyz/bin/.quickshell-wrapped frontend:wayland focus:1
`
	if ParseFcitxDebugInfo(shellOnly) {
		t.Fatalf("expected quickshell IC to be ignored")
	}

	// External app IC focused
	extFocused := `Group [default]:
  IC [abc] program:firefox frontend:wayland focus:1
`
	if !ParseFcitxDebugInfo(extFocused) {
		t.Fatalf("expected firefox IC to report focused=true")
	}

	// Wayland frontend without program name
	waylandAnon := `  IC [def] program: frontend:waylandv2 focus:1`
	if !ParseFcitxDebugInfo(waylandAnon) {
		t.Fatalf("expected anonymous wayland IC to report focused=true")
	}

	// Unfocused
	unfocused := `  IC [abc] program:firefox frontend:wayland focus:0`
	if ParseFcitxDebugInfo(unfocused) {
		t.Fatalf("expected focus:0 to report focused=false")
	}
}
