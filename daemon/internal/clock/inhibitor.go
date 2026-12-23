// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"

	"github.com/godbus/dbus/v5"
)

// InhibitorController manages hardware capability inspection and systemd-logind sleep inhibitors.
type InhibitorController struct {
	mu          sync.Mutex
	sysfsRoot   string
	acquireFunc func(who, why string) (int, error)
	heldFD      int // -1 when inactive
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
		heldFD:      -1,
	}
}

func acquireLogindSleepInhibitor(who, why string) (int, error) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return -1, err
	}
	defer conn.Close()

	obj := conn.Object("org.freedesktop.login1", dbus.ObjectPath("/org/freedesktop/login1"))
	var fd dbus.UnixFD
	if err := obj.Call("org.freedesktop.login1.Manager.Inhibit", 0, "sleep", who, why, "block").Store(&fd); err != nil {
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

// Capabilities builds a snapshot combining hardware detection with live inhibitor state.
func (c *InhibitorController) Capabilities(chargingWakeLockEnabled bool) Capabilities {
	wakeOK, profile := DetectWakeSupport(c.sysfsRoot)
	onAC := DetectExternalPower(c.sysfsRoot)
	c.mu.Lock()
	active := c.heldFD >= 0
	c.mu.Unlock()
	return Capabilities{
		WakeFromSuspendSupported: wakeOK,
		DeviceProfile:            profile,
		OnExternalPower:          onAC,
		ChargingWakeLockEnabled:  chargingWakeLockEnabled,
		SleepInhibitorActive:     active,
	}
}

// Sync acquires or immediately releases the systemd-logind sleep inhibitor fd.
func (c *InhibitorController) Sync(wantHold bool) bool {
	c.mu.Lock()
	defer c.mu.Unlock()

	if wantHold {
		if c.heldFD >= 0 {
			return true
		}
		fd, err := c.acquireFunc("pale-flintd", "Armed alarm / Bedside StandBy")
		if err != nil || fd < 0 {
			return false
		}
		c.heldFD = fd
		return true
	}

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
