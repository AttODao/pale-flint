// SPDX-License-Identifier: GPL-3.0-or-later
//go:build linux

package clock

import (
	"time"

	"golang.org/x/sys/unix"
)

var fallbackBootEpoch = time.Now()

func readBootTime() time.Duration {
	var ts unix.Timespec
	if err := unix.ClockGettime(unix.CLOCK_BOOTTIME, &ts); err != nil {
		return time.Since(fallbackBootEpoch)
	}
	return time.Duration(ts.Sec)*time.Second + time.Duration(ts.Nsec)*time.Nanosecond
}
