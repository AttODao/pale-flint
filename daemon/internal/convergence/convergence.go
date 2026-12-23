// SPDX-License-Identifier: GPL-3.0-or-later
package convergence

import (
	"bytes"
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"golang.org/x/sys/unix"
)

var ignoredKeyboardPatterns = []string{
	"futaba",
	"virtual",
	"power button",
	"sleep button",
	"video bus",
	"gpio-keys",
	"pmic_pon",
	"qpnp_pon",
	"pmic_pwrkey",
	"pmic_resin",
	"pwrkey",
	"resin",
	"lid-sleep",
	"yupei-lid-sleep",
	"headset",
	"avrcp",
	"(avrcp)",
	"-(avrcp)",
	"(mcs)",
	"-(mcs)",
	"(mcp)",
	"-(mcp)",
	"media control",
	"media-control",
	"media_control",
	"consumer control",
	"system control",
	"ydotool",
	"wtype",
	"dotool",
	"uinput",
}

var ignoredPointerPatterns = []string{
	"futaba",
	"virtual",
	"touchscreen",
	"goodix",
	"focaltech",
	"synaptics_dsx",
}

// State represents the classified hardware input attachment snapshot.
type State struct {
	PhysicalKeyboardCount int      `json:"physicalKeyboardCount"`
	PhysicalPointerCount  int      `json:"physicalPointerCount"`
	HardwareInputAttached bool     `json:"hardwareInputAttached"`
	Keyboards             []string `json:"keyboards"`
	Pointers              []string `json:"pointers"`
}

func matchesAny(name string, patterns []string) bool {
	lower := strings.ToLower(strings.TrimSpace(name))
	if lower == "" {
		return false
	}
	for _, p := range patterns {
		if strings.Contains(lower, p) {
			return true
		}
	}
	return false
}

// hasAlphaKeys checks whether a Linux sysfs capabilities/key bitmask includes
// standard alphanumeric keys (KEY_Q..KEY_P, bits 16..25 in the lowest 64-bit word).
func hasAlphaKeys(keyMask string) bool {
	fields := strings.Fields(strings.TrimSpace(keyMask))
	if len(fields) == 0 {
		return false
	}
	// Lowest word is the last hex token in Linux sysfs bitmap format.
	lowHex := fields[len(fields)-1]
	v, err := strconv.ParseUint(lowHex, 16, 64)
	if err != nil {
		return false
	}
	// Require at least KEY_Q (16) and KEY_E (18) and KEY_A (30) to filter out simple button arrays.
	const alphaMask = (uint64(1) << 16) | (uint64(1) << 18) | (uint64(1) << 30)
	return (v & alphaMask) == alphaMask
}

// hasRelativeAxes checks whether a Linux sysfs capabilities/rel bitmask includes REL_X (0) and REL_Y (1).
func hasRelativeAxes(relMask string) bool {
	fields := strings.Fields(strings.TrimSpace(relMask))
	if len(fields) == 0 {
		return false
	}
	lowHex := fields[len(fields)-1]
	v, err := strconv.ParseUint(lowHex, 16, 64)
	if err != nil {
		return false
	}
	return (v & 0x3) == 0x3
}

// ScanSysfs scans <sysRoot>/class/input/input* and classifies physical keyboards and pointers.
func ScanSysfs(sysRoot string) State {
	st := State{
		Keyboards: []string{},
		Pointers:  []string{},
	}
	entries, err := filepath.Glob(filepath.Join(sysRoot, "class", "input", "input*"))
	if err != nil {
		return st
	}
	sort.Strings(entries)

	for _, dir := range entries {
		nameBytes, err := os.ReadFile(filepath.Join(dir, "name"))
		if err != nil {
			continue
		}
		name := strings.TrimSpace(string(nameBytes))
		if name == "" {
			continue
		}

		// Ignore virtual/uinput devices whose sysfs path is under /devices/virtual/
		if resolved, err := filepath.EvalSymlinks(dir); err == nil {
			if strings.Contains(resolved, "/devices/virtual/") {
				continue
			}
		}

		keyMaskBytes, _ := os.ReadFile(filepath.Join(dir, "capabilities", "key"))
		relMaskBytes, _ := os.ReadFile(filepath.Join(dir, "capabilities", "rel"))

		if hasAlphaKeys(string(keyMaskBytes)) && !matchesAny(name, ignoredKeyboardPatterns) {
			st.Keyboards = append(st.Keyboards, name)
		}
		if hasRelativeAxes(string(relMaskBytes)) && !matchesAny(name, ignoredPointerPatterns) {
			st.Pointers = append(st.Pointers, name)
		}
	}

	st.PhysicalKeyboardCount = len(st.Keyboards)
	st.PhysicalPointerCount = len(st.Pointers)
	st.HardwareInputAttached = st.PhysicalKeyboardCount > 0 || st.PhysicalPointerCount > 0
	return st
}

// IsInputHotplugUevent inspects a raw Linux NETLINK_KOBJECT_UEVENT datagram
// and returns true if it represents an input subsystem add/remove/bind/unbind event.
func IsInputHotplugUevent(msg []byte) bool {
	var action, subsystem string
	for _, part := range bytes.Split(msg, []byte{0}) {
		s := string(part)
		if strings.HasPrefix(s, "ACTION=") {
			action = s[len("ACTION="):]
		} else if strings.HasPrefix(s, "SUBSYSTEM=") {
			subsystem = s[len("SUBSYSTEM="):]
		}
	}
	if subsystem != "input" {
		return false
	}
	switch action {
	case "add", "remove", "bind", "unbind", "change":
		return true
	default:
		return false
	}
}

func statesEqual(a, b State) bool {
	if a.PhysicalKeyboardCount != b.PhysicalKeyboardCount ||
		a.PhysicalPointerCount != b.PhysicalPointerCount ||
		a.HardwareInputAttached != b.HardwareInputAttached ||
		len(a.Keyboards) != len(b.Keyboards) ||
		len(a.Pointers) != len(b.Pointers) {
		return false
	}
	for i := range a.Keyboards {
		if a.Keyboards[i] != b.Keyboards[i] {
			return false
		}
	}
	for i := range a.Pointers {
		if a.Pointers[i] != b.Pointers[i] {
			return false
		}
	}
	return true
}

// Watcher monitors Linux NETLINK_KOBJECT_UEVENT for physical keyboard/pointer attach/detach.
type Watcher struct {
	srv     *server.Server
	sysRoot string

	mu    sync.RWMutex
	state State
}

// New creates a new netlink convergence watcher.
func New(srv *server.Server, sysRoot string) *Watcher {
	if sysRoot == "" {
		sysRoot = "/sys"
	}
	w := &Watcher{
		srv:     srv,
		sysRoot: sysRoot,
	}
	srv.RegisterMethod("convergence.status", w.handleStatus)
	return w
}

func (w *Watcher) handleStatus(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	st := ScanSysfs(w.sysRoot)
	w.mu.Lock()
	w.state = st
	w.mu.Unlock()
	w.srv.Publish("convergence", st, true)
	return st, nil
}

// Run performs an initial sysfs scan and then blocks on NETLINK_KOBJECT_UEVENT (zero polling).
func (w *Watcher) Run(ctx context.Context) {
	initial := ScanSysfs(w.sysRoot)
	w.mu.Lock()
	w.state = initial
	w.mu.Unlock()
	w.srv.Publish("convergence", initial, true)

	fd, err := unix.Socket(unix.AF_NETLINK, unix.SOCK_RAW|unix.SOCK_CLOEXEC|unix.SOCK_NONBLOCK, unix.NETLINK_KOBJECT_UEVENT)
	if err != nil {
		return
	}
	if err := unix.Bind(fd, &unix.SockaddrNetlink{
		Family: unix.AF_NETLINK,
		Groups: 1, // KOBJECT_UEVENT kernel broadcast group
	}); err != nil {
		_ = unix.Close(fd)
		return
	}

	// Register non-blocking netlink fd with Go's runtime epoll netpoller so
	// SetReadDeadline + Close wakes Read immediately on SIGTERM/context cancel.
	f := os.NewFile(uintptr(fd), "netlink-uevent")
	defer f.Close()

	go func() {
		<-ctx.Done()
		_ = f.SetReadDeadline(time.Now())
		_ = f.Close()
	}()

	buf := make([]byte, 8192)
	for {
		n, err := f.Read(buf)
		if err != nil {
			if ctx.Err() != nil {
				return
			}
			return
		}
		if n <= 0 || !IsInputHotplugUevent(buf[:n]) {
			continue
		}
		next := ScanSysfs(w.sysRoot)
		w.mu.Lock()
		changed := !statesEqual(w.state, next)
		if changed {
			w.state = next
		}
		w.mu.Unlock()
		if changed {
			w.srv.Publish("convergence", next, true)
		}
	}
}
