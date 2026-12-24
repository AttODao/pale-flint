// SPDX-License-Identifier: GPL-3.0-or-later
package sysmon

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

func writeFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatalf("mkdir %s: %v", path, err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatalf("write %s: %v", path, err)
	}
}

func TestReadProcAndSuspendedHwmonSkip(t *testing.T) {
	procRoot := filepath.Join(t.TempDir(), "proc")
	sysRoot := filepath.Join(t.TempDir(), "sys")

	writeFile(t, filepath.Join(procRoot, "stat"),
		"cpu  100 0 50 850 0 0 0 0 0 0\ncpu0 50 0 25 425 0 0 0 0 0 0\n")
	writeFile(t, filepath.Join(procRoot, "meminfo"),
		"MemTotal:       16384000 kB\nMemFree:         2000000 kB\nMemAvailable:    8192000 kB\nBuffers:          500000 kB\nCached:          3000000 kB\nSwapTotal:       4096000 kB\nSwapFree:        3096000 kB\n")
	writeFile(t, filepath.Join(procRoot, "net", "dev"),
		"Inter-| Receive\n face |bytes\n    lo: 100 0 0 0 0 0 0 0 100 0 0 0 0 0 0 0\n wlan0: 4096 0 0 0 0 0 0 0 2048 0 0 0 0 0 0 0\n")
	writeFile(t, filepath.Join(procRoot, "diskstats"),
		" 259 0 nvme0n1 0 0 100 0 0 0 200 0 0 0 0\n 259 1 nvme0n1p1 0 0 100 0 0 0 200 0 0 0 0\n")

	// Normal CPU hwmon -> MUST be included
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon0", "name"), "k10temp\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon0", "temp1_input"), "54500\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon0", "temp1_label"), "Tctl\n")

	// Runtime-suspended dGPU hwmon -> MUST be skipped
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon1", "device", "power", "runtime_status"), "suspended\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon1", "name"), "amdgpu\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon1", "temp1_input"), "42000\n")

	// NVMe hwmon -> MUST be skipped (commit 041921b)
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon2", "name"), "nvme\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon2", "temp1_input"), "39000\n")

	// drivetemp hwmon -> MUST be skipped
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon3", "name"), "drivetemp\n")
	writeFile(t, filepath.Join(sysRoot, "class", "hwmon", "hwmon3", "temp1_input"), "35000\n")

	srv := server.New(filepath.Join(t.TempDir(), "s.sock"))
	svc := New(srv, procRoot, sysRoot)

	snap := svc.Collect(false)
	if snap.MemPercent != 50 {
		t.Fatalf("expected memPercent=50, got %d", snap.MemPercent)
	}
	if snap.Network.TotalRxBytes != 4096 || snap.Network.TotalTxBytes != 2048 {
		t.Fatalf("unexpected net totals: %+v", snap.Network)
	}
	if snap.DiskIO.ReadBytes != 100*512 || snap.DiskIO.WriteBytes != 200*512 {
		t.Fatalf("expected partition nvme0n1p1 skipped; got %+v", snap.DiskIO)
	}
	if len(snap.Thermals) != 1 || snap.Thermals[0].Label != "k10temp: Tctl" || snap.Thermals[0].TempCelsius != 54.5 {
		t.Fatalf("expected only k10temp thermal zone (suspended/nvme/drivetemp skipped), got %+v", snap.Thermals)
	}

	// Second sample with updated CPU ticks to verify delta %
	writeFile(t, filepath.Join(procRoot, "stat"),
		"cpu  150 0 100 950 0 0 0 0 0 0\ncpu0 75 0 50 475 0 0 0 0 0 0\n")
	snap2 := svc.Collect(false)
	if snap2.CPUPercent != 50 {
		t.Fatalf("expected cpuPercent=50, got %d", snap2.CPUPercent)
	}
}

func shortSocketPath(t *testing.T, name string) string {
	t.Helper()
	dir, err := os.MkdirTemp("", "pf-")
	if err != nil {
		t.Fatalf("mkdir temp socket dir: %v", err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	return filepath.Join(dir, name)
}

func TestSysmonDpmsAndDisconnectStopTicker(t *testing.T) {
	dir := t.TempDir()
	sock := shortSocketPath(t, "pale-flintd.sock")
	procRoot := filepath.Join(dir, "proc")
	sysRoot := filepath.Join(dir, "sys")
	writeFile(t, filepath.Join(procRoot, "stat"), "cpu  10 0 10 80 0 0 0 0 0 0\n")
	writeFile(t, filepath.Join(procRoot, "meminfo"), "MemTotal: 1000 kB\nMemAvailable: 500 kB\n")

	srv := server.New(sock)
	svc := New(srv, procRoot, sysRoot)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = srv.Serve(ctx) }()
	go svc.Run(ctx)

	// Zero subscribers -> ticker MUST NOT be running
	time.Sleep(30 * time.Millisecond)
	if svc.TickerRunning() {
		t.Fatalf("ticker must not run with 0 subscribers")
	}

	var conn net.Conn
	var err error
	for i := 0; i < 50; i++ {
		conn, err = net.Dial("unix", sock)
		if err == nil {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	rd := bufio.NewReader(conn)

	// Subscribe -> ticker MUST start
	_, _ = conn.Write([]byte(`{"id":1,"method":"sysmon.subscribe","params":{"intervalMs":500}}` + "\n"))
	line, err := rd.ReadString('\n')
	if err != nil {
		t.Fatalf("read sub resp: %v", err)
	}
	var resp server.Response
	if json.Unmarshal([]byte(line), &resp) != nil || !resp.OK {
		t.Fatalf("unexpected sub resp: %s", line)
	}
	if !svc.TickerRunning() {
		t.Fatalf("expected ticker running after subscribe")
	}

	// power.dpms=true -> ticker MUST stop immediately
	_, _ = conn.Write([]byte(`{"id":2,"method":"power.dpms","params":{"dpmsOff":true}}` + "\n"))
	_, _ = rd.ReadString('\n')
	if svc.TickerRunning() {
		t.Fatalf("expected ticker stopped when dpmsOff=true")
	}

	// power.dpms=false -> ticker MUST resume
	_, _ = conn.Write([]byte(`{"id":3,"method":"power.dpms","params":{"dpmsOff":false}}` + "\n"))
	_, _ = rd.ReadString('\n')
	if !svc.TickerRunning() {
		t.Fatalf("expected ticker resumed when dpmsOff=false")
	}

	// Disconnect client -> ticker MUST stop immediately
	_ = conn.Close()
	for i := 0; i < 50 && svc.TickerRunning(); i++ {
		time.Sleep(10 * time.Millisecond)
	}
	if svc.TickerRunning() {
		t.Fatalf("expected ticker stopped after last subscriber disconnected")
	}
}
