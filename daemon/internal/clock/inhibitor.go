// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/godbus/dbus/v5"
)

const (
	sysfsCacheTTL         = 1 * time.Second
	inhibitorLogindLocks  = "sleep:handle-lid-switch"
	defaultInhibitorLabel = "Armed alarm / timer / Bedside StandBy"
)

var inhibitorBackoffSchedule = []time.Duration{
	5 * time.Second,
	15 * time.Second,
	30 * time.Second,
}

// InhibitorController manages hardware capability inspection and systemd-logind sleep/lid inhibitors.
type InhibitorController struct {
	mu            sync.Mutex
	sysfsRoot     string
	acquireFunc   func(who, why string) (int, error)
	nowFn         func() time.Time
	heldFD        int // -1 when inactive
	failCount     int
	nextRetryAt   time.Time
	cacheValid    bool
	cachedAt      time.Time
	cachedWakeOK  bool
	cachedProfile string
	cachedOnAC    bool
}

// NewInhibitorController creates a controller inspecting sysfsRoot (default "/sys").
func NewInhibitorController(sysfsRoot string, acquireFunc func(who, why string) (int, error)) *InhibitorController {
	if strings.TrimSpace(sysfsRoot) == "" {
		sysfsRoot = "/sys"
	}
	if acquireFunc == nil {
		acquireFunc = acquireLogindSleepInhibitor
	}
	return &InhibitorController{
		sysfsRoot:   sysfsRoot,
		acquireFunc: acquireFunc,
		nowFn:       time.Now,
		heldFD:      -1,
	}
}

// SetNowFn overrides the clock used for sysfs caching and retry backoff (for deterministic tests).
func (c *InhibitorController) SetNowFn(fn func() time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if fn == nil {
		c.nowFn = time.Now
	} else {
		c.nowFn = fn
	}
	c.cacheValid = false
	c.nextRetryAt = time.Time{}
}

func acquireLogindSleepInhibitor(who, why string) (int, error) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return -1, err
	}
	defer conn.Close()

	obj := conn.Object("org.freedesktop.login1", dbus.ObjectPath("/org/freedesktop/login1"))
	var fd dbus.UnixFD
	if err := obj.Call("org.freedesktop.login1.Manager.Inhibit", 0, inhibitorLogindLocks, who, why, "block").Store(&fd); err != nil {
		return -1, err
	}
	return int(fd), nil
}

// DetectWakeSupport inspects rtc-pm8xxx wakeup flags and /sys/class/rtc/rtc0/wakealarm.
// Returns (wakeSupported, deviceProfile).
func DetectWakeSupport(sysfsRoot string) (bool, string) {
	if strings.TrimSpace(sysfsRoot) == "" {
		sysfsRoot = "/sys"
	}
	pm8xxxMatches, _ := filepath.Glob(filepath.Join(sysfsRoot, "bus", "platform", "drivers", "rtc-pm8xxx", "*", "power", "wakeup"))
	if len(pm8xxxMatches) > 0 {
		anyEnabled := false
		for _, p := range pm8xxxMatches {
			b, err := os.ReadFile(p)
			if err != nil {
				continue
			}
			val := strings.ToLower(strings.TrimSpace(string(b)))
			if val == "enabled" {
				anyEnabled = true
				break
			}
		}
		if !anyEnabled {
			return false, "attopad"
		}
		return true, "attopad"
	}

	wakealarmPath := filepath.Join(sysfsRoot, "class", "rtc", "rtc0", "wakealarm")
	if info, err := os.Stat(wakealarmPath); err == nil && !info.IsDir() {
		// Check whether rtc0 wakeup explicitly reports disabled.
		rtcWakePath := filepath.Join(sysfsRoot, "class", "rtc", "rtc0", "device", "power", "wakeup")
		if b, rErr := os.ReadFile(rtcWakePath); rErr == nil {
			if strings.ToLower(strings.TrimSpace(string(b))) == "disabled" {
				return false, "desktop"
			}
		}
		return true, "desktop"
	}

	return false, "desktop"
}

// DetectExternalPower reports whether any non-Battery power_supply reports online == "1".
func DetectExternalPower(sysfsRoot string) bool {
	if strings.TrimSpace(sysfsRoot) == "" {
		sysfsRoot = "/sys"
	}
	entries, err := os.ReadDir(filepath.Join(sysfsRoot, "class", "power_supply"))
	if err != nil {
		return false
	}
	for _, entry := range entries {
		base := filepath.Join(sysfsRoot, "class", "power_supply", entry.Name())
		typeBytes, err := os.ReadFile(filepath.Join(base, "type"))
		if err == nil && strings.EqualFold(strings.TrimSpace(string(typeBytes)), "Battery") {
			continue
		}
		onlineBytes, err := os.ReadFile(filepath.Join(base, "online"))
		if err == nil && strings.TrimSpace(string(onlineBytes)) == "1" {
			return true
		}
	}
	return false
}

// Capabilities builds a snapshot combining cached hardware detection (1s TTL) with live inhibitor state.
func (c *InhibitorController) Capabilities(chargingWakeLockEnabled bool) Capabilities {
	c.mu.Lock()
	defer c.mu.Unlock()

	now := c.nowFn()
	if !c.cacheValid || now.Sub(c.cachedAt) >= sysfsCacheTTL || now.Before(c.cachedAt) {
		c.cachedWakeOK, c.cachedProfile = DetectWakeSupport(c.sysfsRoot)
		c.cachedOnAC = DetectExternalPower(c.sysfsRoot)
		c.cachedAt = now
		c.cacheValid = true
	}

	return Capabilities{
		WakeFromSuspendSupported: c.cachedWakeOK,
		DeviceProfile:            c.cachedProfile,
		OnExternalPower:          c.cachedOnAC,
		ChargingWakeLockEnabled:  chargingWakeLockEnabled,
		SleepInhibitorActive:     c.heldFD >= 0,
	}
}

// Sync acquires (with 5s/15s/30s failure backoff) or immediately releases the systemd-logind inhibitor fd.
func (c *InhibitorController) Sync(wantHold bool) bool {
	c.mu.Lock()
	defer c.mu.Unlock()

	if wantHold {
		if c.heldFD >= 0 {
			return true
		}
		now := c.nowFn()
		if !c.nextRetryAt.IsZero() && now.Before(c.nextRetryAt) {
			return false
		}
		fd, err := c.acquireFunc("pale-flintd", defaultInhibitorLabel)
		if err != nil || fd < 0 {
			idx := c.failCount
			if idx >= len(inhibitorBackoffSchedule) {
				idx = len(inhibitorBackoffSchedule) - 1
			}
			c.nextRetryAt = now.Add(inhibitorBackoffSchedule[idx])
			c.failCount++
			return false
		}
		c.heldFD = fd
		c.failCount = 0
		c.nextRetryAt = time.Time{}
		return true
	}

	c.failCount = 0
	c.nextRetryAt = time.Time{}
	if c.heldFD >= 0 {
		_ = syscall.Close(c.heldFD)
		c.heldFD = -1
	}
	return false
}

// Close releases any held sleep inhibitor descriptor.
func (c *InhibitorController) Close() {
	c.Sync(false)
}
