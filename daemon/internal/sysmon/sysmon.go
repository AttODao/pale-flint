// SPDX-License-Identifier: GPL-3.0-or-later
package sysmon

import (
	"bufio"
	"context"
	"encoding/json"
	"math"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

var (
	rePartNVMe   = regexp.MustCompile(`^nvme\d+n\d+p\d+$`)
	rePartMMC    = regexp.MustCompile(`^mmcblk\d+p\d+$`)
	rePartDisk   = regexp.MustCompile(`^(?:sd|vd|hd|xvd)[a-z]+\d+$`)
	slowHwmonMap = map[string]bool{
		"nvme":      true,
		"drivetemp": true,
	}
)

// CPUTicks matches SysmonAppModel's cpu.total / cpu.cores[i] tick schema.
type CPUTicks struct {
	User    uint64 `json:"user"`
	Nice    uint64 `json:"nice"`
	System  uint64 `json:"system"`
	Idle    uint64 `json:"idle"`
	IOWait  uint64 `json:"iowait"`
	IRQ     uint64 `json:"irq"`
	SoftIRQ uint64 `json:"softirq"`
	Steal   uint64 `json:"steal"`
}

func (c CPUTicks) total() uint64 {
	return c.User + c.Nice + c.System + c.Idle + c.IOWait + c.IRQ + c.SoftIRQ + c.Steal
}

func (c CPUTicks) active() uint64 {
	return c.total() - c.Idle - c.IOWait
}

type CPUCore struct {
	ID int `json:"id"`
	CPUTicks
}

type CPUSnapshot struct {
	Total CPUTicks  `json:"total"`
	Cores []CPUCore `json:"cores"`
}

type MemorySnapshot struct {
	TotalBytes         uint64 `json:"totalBytes"`
	UsedBytes          uint64 `json:"usedBytes"`
	AppsBytes          uint64 `json:"appsBytes"`
	BuffersCachedBytes uint64 `json:"buffersCachedBytes"`
	SwapUsedBytes      uint64 `json:"swapUsedBytes"`
	SwapTotalBytes     uint64 `json:"swapTotalBytes"`
	ZramUsedBytes      uint64 `json:"zramUsedBytes"`
}

type NetInterface struct {
	Name    string `json:"name"`
	RxBytes uint64 `json:"rxBytes"`
	TxBytes uint64 `json:"txBytes"`
	IsUp    bool   `json:"isUp"`
}

type NetworkSnapshot struct {
	TotalRxBytes uint64         `json:"totalRxBytes"`
	TotalTxBytes uint64         `json:"totalTxBytes"`
	Interfaces   []NetInterface `json:"interfaces"`
}

type DiskIOSnapshot struct {
	ReadBytes  uint64 `json:"readBytes"`
	WriteBytes uint64 `json:"writeBytes"`
}

type ThermalZone struct {
	ID              string   `json:"id"`
	Label           string   `json:"label"`
	TempCelsius     float64  `json:"tempCelsius"`
	CriticalCelsius *float64 `json:"criticalCelsius,omitempty"`
	Throttling      bool     `json:"throttling"`
}

type ProcessEntry struct {
	PID       int    `json:"pid"`
	PPID      int    `json:"ppid"`
	UID       int    `json:"uid"`
	Name      string `json:"name"`
	Cmdline   string `json:"cmdline"`
	Unit      string `json:"unit"`
	Kind      string `json:"kind"`
	CPUTicks  uint64 `json:"cpuTicks"`
	RSSBytes  uint64 `json:"rssBytes"`
	State     string `json:"state"`
	CanSignal bool   `json:"canSignal"`
}

// Snapshot contains both lightweight bar summary fields and detailed app snapshot fields.
type Snapshot struct {
	// Lightweight bar summary fields
	CPUPercent  int     `json:"cpuPercent"`
	MemPercent  int     `json:"memPercent"`
	MemUsedGiB  float64 `json:"memUsedGiB"`
	MemTotalGiB float64 `json:"memTotalGiB"`
	TempCelsius int     `json:"tempCelsius"`

	// Detailed snapshot fields matching SysmonAppService._applySnapshot
	CPU      CPUSnapshot     `json:"cpu"`
	Memory   MemorySnapshot  `json:"memory"`
	Network  NetworkSnapshot `json:"network"`
	DiskIO   DiskIOSnapshot  `json:"diskIo"`
	Thermals []ThermalZone   `json:"thermals"`

	// Optional process list (only populated when requested)
	Processes    []ProcessEntry `json:"processes,omitempty"`
	TotalThreads int            `json:"totalThreads,omitempty"`
	SelfPID      int            `json:"selfPid,omitempty"`
}

type subscriber struct {
	intervalMs       int
	includeProcesses bool
}

// Service provides subscription- and DPMS-gated /proc + /sys telemetry streaming.
type Service struct {
	srv      *server.Server
	procRoot string
	sysRoot  string

	mu            sync.Mutex
	subs          map[uint64]subscriber
	dpmsOff       bool
	prevCPU       *CPUTicks
	tickerCancel  context.CancelFunc
	tickerRunning bool
	parentCtx     context.Context
}

// New creates a new sysmon service and registers its RPC methods and DPMS/disconnect hooks.
func New(srv *server.Server, procRoot, sysRoot string) *Service {
	if procRoot == "" {
		procRoot = "/proc"
	}
	if sysRoot == "" {
		sysRoot = "/sys"
	}
	s := &Service{
		srv:      srv,
		procRoot: procRoot,
		sysRoot:  sysRoot,
		subs:     make(map[uint64]subscriber),
		dpmsOff:  srv.DpmsOff(),
	}
	srv.RegisterMethod("sysmon.subscribe", s.handleSubscribe)
	srv.RegisterMethod("sysmon.unsubscribe", s.handleUnsubscribe)
	srv.RegisterMethod("sysmon.snapshot", s.handleSnapshot)
	srv.RegisterMethod("sysmon.processes", s.handleProcesses)
	srv.OnDpmsChange(s.onDpmsChange)
	srv.OnDisconnect(s.onDisconnect)
	return s
}

// Run binds the service lifecycle context. Does NOT start any ticker until a client subscribes.
func (s *Service) Run(ctx context.Context) {
	s.mu.Lock()
	s.parentCtx = ctx
	s.reconcileLocked()
	s.mu.Unlock()

	<-ctx.Done()
	s.mu.Lock()
	s.stopTickerLocked()
	s.mu.Unlock()
}

// TickerRunning reports whether the background sampling ticker is currently active.
func (s *Service) TickerRunning() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.tickerRunning
}

func (s *Service) onDpmsChange(off bool) {
	s.mu.Lock()
	s.dpmsOff = off
	s.reconcileLocked()
	s.mu.Unlock()
}

func (s *Service) onDisconnect(clientID uint64) {
	s.mu.Lock()
	if _, ok := s.subs[clientID]; ok {
		delete(s.subs, clientID)
		s.reconcileLocked()
	}
	s.mu.Unlock()
}

func (s *Service) handleSubscribe(_ context.Context, clientID uint64, params json.RawMessage) (any, error) {
	var p struct {
		IntervalMs       int  `json:"intervalMs"`
		IncludeProcesses bool `json:"includeProcesses"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	if p.IntervalMs < 500 {
		p.IntervalMs = 2000
	}
	if p.IntervalMs > 60000 {
		p.IntervalMs = 60000
	}

	s.mu.Lock()
	s.subs[clientID] = subscriber{
		intervalMs:       p.IntervalMs,
		includeProcesses: p.IncludeProcesses,
	}
	s.reconcileLocked()
	s.mu.Unlock()

	snap := s.Collect(p.IncludeProcesses)
	return snap, nil
}

func (s *Service) handleUnsubscribe(_ context.Context, clientID uint64, _ json.RawMessage) (any, error) {
	s.mu.Lock()
	delete(s.subs, clientID)
	s.reconcileLocked()
	s.mu.Unlock()
	return map[string]any{"unsubscribed": true}, nil
}

func (s *Service) handleSnapshot(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		IncludeProcesses bool `json:"includeProcesses"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	return s.Collect(p.IncludeProcesses), nil
}

func (s *Service) handleProcesses(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	procs, threads := ReadProcesses(s.procRoot)
	return map[string]any{
		"processes":    procs,
		"totalThreads": threads,
		"selfPid":      os.Getpid(),
	}, nil
}

func (s *Service) stopTickerLocked() {
	if s.tickerCancel != nil {
		s.tickerCancel()
		s.tickerCancel = nil
	}
	s.tickerRunning = false
}

func (s *Service) reconcileLocked() {
	if s.parentCtx == nil || s.parentCtx.Err() != nil {
		s.stopTickerLocked()
		return
	}
	if len(s.subs) == 0 || s.dpmsOff {
		s.stopTickerLocked()
		return
	}

	// Determine shortest requested interval and whether any subscriber wants processes.
	minInterval := 60000
	wantProcs := false
	for _, sub := range s.subs {
		if sub.intervalMs < minInterval {
			minInterval = sub.intervalMs
		}
		if sub.includeProcesses {
			wantProcs = true
		}
	}

	// Restart ticker with updated interval/params.
	s.stopTickerLocked()
	tCtx, cancel := context.WithCancel(s.parentCtx)
	s.tickerCancel = cancel
	s.tickerRunning = true

	interval := time.Duration(minInterval) * time.Millisecond
	go s.runTicker(tCtx, interval, wantProcs)
}

func (s *Service) runTicker(ctx context.Context, interval time.Duration, includeProcs bool) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			snap := s.Collect(includeProcs)
			s.mu.Lock()
			clientIDs := make([]uint64, 0, len(s.subs))
			for id := range s.subs {
				clientIDs = append(clientIDs, id)
			}
			s.mu.Unlock()
			for _, id := range clientIDs {
				s.srv.PublishToClient(id, "sysmon", snap)
			}
		}
	}
}

// Collect reads a fresh /proc + /sys snapshot.
func (s *Service) Collect(includeProcesses bool) Snapshot {
	cpuSnap := ReadCPU(s.procRoot)
	memSnap := ReadMemory(s.procRoot)
	netSnap := ReadNetwork(s.procRoot)
	diskSnap := ReadDiskIO(s.procRoot)
	thermals := ReadThermals(s.sysRoot)

	s.mu.Lock()
	cpuPct := 0
	if s.prevCPU != nil {
		dTotal := cpuSnap.Total.total() - s.prevCPU.total()
		dActive := cpuSnap.Total.active() - s.prevCPU.active()
		if dTotal > 0 {
			cpuPct = int(math.Round(float64(dActive) * 100.0 / float64(dTotal)))
			if cpuPct < 0 {
				cpuPct = 0
			} else if cpuPct > 100 {
				cpuPct = 100
			}
		}
	}
	curCopy := cpuSnap.Total
	s.prevCPU = &curCopy
	s.mu.Unlock()

	memPct := 0
	if memSnap.TotalBytes > 0 {
		memPct = int(math.Round(float64(memSnap.UsedBytes) * 100.0 / float64(memSnap.TotalBytes)))
		if memPct < 0 {
			memPct = 0
		} else if memPct > 100 {
			memPct = 100
		}
	}

	const giB = 1024.0 * 1024.0 * 1024.0
	maxTemp := -1
	for _, z := range thermals {
		tc := int(math.Round(z.TempCelsius))
		if tc > maxTemp {
			maxTemp = tc
		}
	}

	snap := Snapshot{
		CPUPercent:  cpuPct,
		MemPercent:  memPct,
		MemUsedGiB:  math.Round((float64(memSnap.UsedBytes)/giB)*10) / 10,
		MemTotalGiB: math.Round((float64(memSnap.TotalBytes)/giB)*10) / 10,
		TempCelsius: maxTemp,
		CPU:         cpuSnap,
		Memory:      memSnap,
		Network:     netSnap,
		DiskIO:      diskSnap,
		Thermals:    thermals,
	}

	if includeProcesses {
		procs, threads := ReadProcesses(s.procRoot)
		snap.Processes = procs
		snap.TotalThreads = threads
		snap.SelfPID = os.Getpid()
	}
	return snap
}

func parseCPUTicks(fields []string) CPUTicks {
	get := func(i int) uint64 {
		if i >= len(fields) {
			return 0
		}
		v, _ := strconv.ParseUint(fields[i], 10, 64)
		return v
	}
	return CPUTicks{
		User:    get(0),
		Nice:    get(1),
		System:  get(2),
		Idle:    get(3),
		IOWait:  get(4),
		IRQ:     get(5),
		SoftIRQ: get(6),
		Steal:   get(7),
	}
}

// ReadCPU parses <procRoot>/stat.
func ReadCPU(procRoot string) CPUSnapshot {
	out := CPUSnapshot{Cores: []CPUCore{}}
	f, err := os.Open(filepath.Join(procRoot, "stat"))
	if err != nil {
		return out
	}
	defer f.Close()

	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := sc.Text()
		if !strings.HasPrefix(line, "cpu") {
			continue
		}
		fields := strings.Fields(line)
		if len(fields) < 5 {
			continue
		}
		if fields[0] == "cpu" {
			out.Total = parseCPUTicks(fields[1:])
		} else if len(fields[0]) > 3 {
			if id, err := strconv.Atoi(fields[0][3:]); err == nil {
				out.Cores = append(out.Cores, CPUCore{
					ID:       id,
					CPUTicks: parseCPUTicks(fields[1:]),
				})
			}
		}
	}
	return out
}

// ReadMemory parses <procRoot>/meminfo.
func ReadMemory(procRoot string) MemorySnapshot {
	var out MemorySnapshot
	f, err := os.Open(filepath.Join(procRoot, "meminfo"))
	if err != nil {
		return out
	}
	defer f.Close()

	vals := make(map[string]uint64)
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		fields := strings.Fields(sc.Text())
		if len(fields) < 2 {
			continue
		}
		key := strings.TrimSuffix(fields[0], ":")
		v, err := strconv.ParseUint(fields[1], 10, 64)
		if err == nil {
			vals[key] = v * 1024 // kB -> bytes
		}
	}

	total := vals["MemTotal"]
	avail, hasAvail := vals["MemAvailable"]
	if !hasAvail {
		avail = vals["MemFree"] + vals["Buffers"] + vals["Cached"]
	}
	used := uint64(0)
	if total > avail {
		used = total - avail
	}
	cache := vals["Buffers"] + vals["Cached"] + vals["SReclaimable"]
	apps := uint64(0)
	if total > vals["MemFree"]+cache {
		apps = total - vals["MemFree"] - cache
	}
	swapTotal := vals["SwapTotal"]
	swapUsed := uint64(0)
	if swapTotal > vals["SwapFree"] {
		swapUsed = swapTotal - vals["SwapFree"]
	}

	out.TotalBytes = total
	out.UsedBytes = used
	out.AppsBytes = apps
	out.BuffersCachedBytes = cache
	out.SwapTotalBytes = swapTotal
	out.SwapUsedBytes = swapUsed
	return out
}

// ReadNetwork parses <procRoot>/net/dev.
func ReadNetwork(procRoot string) NetworkSnapshot {
	out := NetworkSnapshot{Interfaces: []NetInterface{}}
	f, err := os.Open(filepath.Join(procRoot, "net", "dev"))
	if err != nil {
		return out
	}
	defer f.Close()

	sc := bufio.NewScanner(f)
	lineNo := 0
	for sc.Scan() {
		lineNo++
		if lineNo <= 2 {
			continue
		}
		parts := strings.SplitN(sc.Text(), ":", 2)
		if len(parts) != 2 {
			continue
		}
		name := strings.TrimSpace(parts[0])
		if name == "" || name == "lo" {
			continue
		}
		fields := strings.Fields(parts[1])
		if len(fields) < 10 {
			continue
		}
		rx, _ := strconv.ParseUint(fields[0], 10, 64)
		tx, _ := strconv.ParseUint(fields[8], 10, 64)
		out.TotalRxBytes += rx
		out.TotalTxBytes += tx
		out.Interfaces = append(out.Interfaces, NetInterface{
			Name:    name,
			RxBytes: rx,
			TxBytes: tx,
			IsUp:    rx > 0 || tx > 0,
		})
	}
	return out
}

func isPartitionName(name string) bool {
	return rePartNVMe.MatchString(name) || rePartMMC.MatchString(name) || rePartDisk.MatchString(name)
}

// ReadDiskIO parses <procRoot>/diskstats, skipping partitions and loop/ram devices.
func ReadDiskIO(procRoot string) DiskIOSnapshot {
	var out DiskIOSnapshot
	f, err := os.Open(filepath.Join(procRoot, "diskstats"))
	if err != nil {
		return out
	}
	defer f.Close()

	sc := bufio.NewScanner(f)
	for sc.Scan() {
		fields := strings.Fields(sc.Text())
		if len(fields) < 10 {
			continue
		}
		name := fields[2]
		if strings.HasPrefix(name, "loop") || strings.HasPrefix(name, "ram") || strings.HasPrefix(name, "zram") || isPartitionName(name) {
			continue
		}
		readSectors, _ := strconv.ParseUint(fields[5], 10, 64)
		writeSectors, _ := strconv.ParseUint(fields[9], 10, 64)
		out.ReadBytes += readSectors * 512
		out.WriteBytes += writeSectors * 512
	}
	return out
}

func parseTempMillicelsius(raw string) (float64, bool) {
	v, err := strconv.ParseFloat(strings.TrimSpace(raw), 64)
	if err != nil || v <= 0 {
		return 0, false
	}
	if v > 1000 {
		v /= 1000.0
	}
	if v <= 0 || v > 200 {
		return 0, false
	}
	return math.Round(v*10) / 10, true
}

func readTrimmed(path string) string {
	b, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}

// ReadThermals scans <sysRoot>/class/thermal and <sysRoot>/class/hwmon while skipping
// runtime-suspended devices and slow NVMe/drivetemp hwmon drivers (commit 041921b).
func ReadThermals(sysRoot string) []ThermalZone {
	zones := []ThermalZone{}
	seen := make(map[string]bool)

	// 1. /sys/class/thermal/thermal_zone*
	tzDirs, _ := filepath.Glob(filepath.Join(sysRoot, "class", "thermal", "thermal_zone*"))
	sort.Strings(tzDirs)
	for _, dir := range tzDirs {
		tempC, ok := parseTempMillicelsius(readTrimmed(filepath.Join(dir, "temp")))
		if !ok {
			continue
		}
		id := filepath.Base(dir)
		label := readTrimmed(filepath.Join(dir, "type"))
		if label == "" {
			label = id
		}
		key := strings.ToLower(label) + ":" + strconv.FormatFloat(tempC, 'f', 1, 64)
		if seen[key] {
			continue
		}
		seen[key] = true
		zones = append(zones, ThermalZone{
			ID:          id,
			Label:       label,
			TempCelsius: tempC,
		})
	}

	// 2. /sys/class/hwmon/hwmon*
	hwDirs, _ := filepath.Glob(filepath.Join(sysRoot, "class", "hwmon", "hwmon*"))
	sort.Strings(hwDirs)
	for _, hwDir := range hwDirs {
		// Never wake runtime-suspended PCIe/dGPU devices just to poll temps.
		pmStatus := strings.ToLower(readTrimmed(filepath.Join(hwDir, "device", "power", "runtime_status")))
		if pmStatus == "suspended" {
			continue
		}
		hwID := filepath.Base(hwDir)
		hwName := readTrimmed(filepath.Join(hwDir, "name"))
		if hwName == "" {
			hwName = hwID
		}
		// Skip hwmon drivers that issue synchronous disk/SMART I/O and block in D-state.
		if slowHwmonMap[strings.ToLower(hwName)] {
			continue
		}

		tpaths, _ := filepath.Glob(filepath.Join(hwDir, "temp*_input"))
		sort.Strings(tpaths)
		for _, tpath := range tpaths {
			tempC, ok := parseTempMillicelsius(readTrimmed(tpath))
			if !ok {
				continue
			}
			prefix := strings.TrimSuffix(tpath, "_input")
			tlabel := readTrimmed(prefix + "_label")
			label := hwName
			if tlabel != "" {
				label = hwName + ": " + tlabel
			}
			var critPtr *float64
			throttling := false
			if critC, hasCrit := parseTempMillicelsius(readTrimmed(prefix + "_crit")); hasCrit {
				critPtr = &critC
				throttling = tempC >= critC-5.0
			}
			key := strings.ToLower(label) + ":" + strconv.FormatFloat(tempC, 'f', 1, 64)
			if seen[key] {
				continue
			}
			seen[key] = true
			zones = append(zones, ThermalZone{
				ID:              hwID + "_" + filepath.Base(prefix),
				Label:           label,
				TempCelsius:     tempC,
				CriticalCelsius: critPtr,
				Throttling:      throttling,
			})
		}
	}
	return zones
}

// ReadProcesses scans <procRoot>/<pid>/* for running processes.
func ReadProcesses(procRoot string) ([]ProcessEntry, int) {
	entries, err := os.ReadDir(procRoot)
	if err != nil {
		return []ProcessEntry{}, 0
	}
	myUID := os.Getuid()
	pageSize := uint64(os.Getpagesize())
	procs := make([]ProcessEntry, 0, 128)
	totalThreads := 0

	for _, e := range entries {
		if !e.IsDir() {
			continue
		}
		pid, err := strconv.Atoi(e.Name())
		if err != nil || pid <= 0 {
			continue
		}
		pdir := filepath.Join(procRoot, e.Name())
		statRaw := readTrimmed(filepath.Join(pdir, "stat"))
		if statRaw == "" {
			continue
		}
		lpar := strings.IndexByte(statRaw, '(')
		rpar := strings.LastIndexByte(statRaw, ')')
		if lpar < 0 || rpar <= lpar || rpar+2 >= len(statRaw) {
			continue
		}
		name := statRaw[lpar+1 : rpar]
		rest := strings.Fields(statRaw[rpar+2:])
		if len(rest) < 22 {
			continue
		}
		state := rest[0]
		ppid, _ := strconv.Atoi(rest[1])
		utime, _ := strconv.ParseUint(rest[11], 10, 64)
		stime, _ := strconv.ParseUint(rest[12], 10, 64)
		threads, _ := strconv.Atoi(rest[17])
		rssPages, _ := strconv.ParseUint(rest[21], 10, 64)
		if threads > 0 {
			totalThreads += threads
		}

		uid := -1
		if statusBytes, err := os.ReadFile(filepath.Join(pdir, "status")); err == nil {
			for _, line := range strings.Split(string(statusBytes), "\n") {
				if strings.HasPrefix(line, "Uid:") {
					f := strings.Fields(line)
					if len(f) >= 2 {
						uid, _ = strconv.Atoi(f[1])
					}
					break
				}
			}
		}

		cmdline := ""
		if cmdBytes, err := os.ReadFile(filepath.Join(pdir, "cmdline")); err == nil && len(cmdBytes) > 0 {
			cmdline = strings.TrimSpace(strings.ReplaceAll(string(cmdBytes), "\x00", " "))
		}
		if cmdline == "" {
			cmdline = name
		}

		kind := "system"
		if uid == myUID && cmdline != name {
			kind = "app"
		}

		procs = append(procs, ProcessEntry{
			PID:       pid,
			PPID:      ppid,
			UID:       uid,
			Name:      name,
			Cmdline:   cmdline,
			Kind:      kind,
			CPUTicks:  utime + stime,
			RSSBytes:  rssPages * pageSize,
			State:     state,
			CanSignal: uid == myUID && pid > 1,
		})
	}
	return procs, totalThreads
}
