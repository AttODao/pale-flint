// SPDX-License-Identifier: GPL-3.0-or-later
//go:build !linux

package clock

import "time"

var fallbackBootEpoch = time.Now()

func readBootTime() time.Duration {
	return time.Since(fallbackBootEpoch)
}
