// SPDX-License-Identifier: GPL-3.0-or-later
package sensor

import "testing"

func TestNormalizeOrientation(t *testing.T) {
	cases := []struct {
		in   string
		want string
		ok   bool
	}{
		{"normal", "normal", true},
		{"right-up", "right-up", true},
		{"bottom-up", "bottom-up", true},
		{"left-up", "left-up", true},
		{"undefined", "", false},
		{"", "", false},
	}
	for _, tc := range cases {
		got, ok := NormalizeOrientation(tc.in)
		if got != tc.want || ok != tc.ok {
			t.Fatalf("NormalizeOrientation(%q) = (%q, %v), want (%q, %v)", tc.in, got, ok, tc.want, tc.ok)
		}
	}
}
