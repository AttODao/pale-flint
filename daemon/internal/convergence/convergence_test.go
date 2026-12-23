// SPDX-License-Identifier: GPL-3.0-or-later
package convergence

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

func writeInputDev(t *testing.T, root, id, name, keyMask, relMask string) {
	t.Helper()
	devDir := filepath.Join(root, "class", "input", id)
	capDir := filepath.Join(devDir, "capabilities")
	if err := os.MkdirAll(capDir, 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}
	if err := os.WriteFile(filepath.Join(devDir, "name"), []byte(name+"\n"), 0o644); err != nil {
		t.Fatalf("write name: %v", err)
	}
	if keyMask != "" {
		if err := os.WriteFile(filepath.Join(capDir, "key"), []byte(keyMask+"\n"), 0o644); err != nil {
			t.Fatalf("write key: %v", err)
		}
	}
	if relMask != "" {
		if err := os.WriteFile(filepath.Join(capDir, "rel"), []byte(relMask+"\n"), 0o644); err != nil {
			t.Fatalf("write rel: %v", err)
		}
	}
}

func TestScanSysfsClassification(t *testing.T) {
	root := t.TempDir()

	// Real USB keyboard (alpha bits set: 16, 18, 30 => 0x40050000)
	writeInputDev(t, root, "input0", "Keychron K3 Pro", "120013 0 0 0 40050000", "")
	// Ignored futaba virtual keyboard
	writeInputDev(t, root, "input1", "futaba virtual keyboard", "40050000", "")
	// Ignored power button
	writeInputDev(t, root, "input2", "pmic_pwrkey", "40050000", "")
	// Real mouse (REL_X + REL_Y = 0x3)
	writeInputDev(t, root, "input3", "Logitech MX Master 3", "", "103")
	// Ignored touchscreen
	writeInputDev(t, root, "input4", "Goodix Capacitive TouchScreen", "", "3")

	st := ScanSysfs(root)
	if !st.HardwareInputAttached {
		t.Fatalf("expected hardwareInputAttached=true")
	}
	if st.PhysicalKeyboardCount != 1 || st.Keyboards[0] != "Keychron K3 Pro" {
		t.Fatalf("unexpected keyboards: %+v", st.Keyboards)
	}
	if st.PhysicalPointerCount != 1 || st.Pointers[0] != "Logitech MX Master 3" {
		t.Fatalf("unexpected pointers: %+v", st.Pointers)
	}
}

func TestIsInputHotplugUevent(t *testing.T) {
	addInput := []byte("add@/devices/pci0000/input/input5\x00ACTION=add\x00SUBSYSTEM=input\x00")
	if !IsInputHotplugUevent(addInput) {
		t.Fatalf("expected add input uevent to match")
	}
	removeInput := []byte("remove@/devices/pci0000/input/input5\x00ACTION=remove\x00SUBSYSTEM=input\x00")
	if !IsInputHotplugUevent(removeInput) {
		t.Fatalf("expected remove input uevent to match")
	}
	usbOther := []byte("add@/devices/pci0000/usb1\x00ACTION=add\x00SUBSYSTEM=usb\x00")
	if IsInputHotplugUevent(usbOther) {
		t.Fatalf("expected usb uevent not to match")
	}
}

func TestWatcherShutdownOnCancel(t *testing.T) {
	srv := server.New(filepath.Join(t.TempDir(), "test.sock"))
	w := New(srv, t.TempDir())
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() {
		defer close(done)
		w.Run(ctx)
	}()
	time.Sleep(50 * time.Millisecond)
	cancel()
	select {
	case <-done:
	case <-time.After(1 * time.Second):
		t.Fatalf("convergence watcher did not exit promptly after context cancel")
	}
}
