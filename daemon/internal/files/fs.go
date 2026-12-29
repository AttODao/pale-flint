// SPDX-License-Identifier: GPL-3.0-or-later
package files

import (
	"bufio"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/godbus/dbus/v5"
	"golang.org/x/sys/unix"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

var pseudoFSTypes = map[string]struct{}{
	"proc": {}, "sysfs": {}, "tmpfs": {}, "devtmpfs": {}, "devpts": {},
	"cgroup": {}, "cgroup2": {}, "overlay": {}, "squashfs": {}, "tracefs": {},
	"securityfs": {}, "pstore": {}, "efivarfs": {}, "fuse.portal": {}, "fusectl": {},
	"configfs": {}, "debugfs": {}, "hugetlbfs": {}, "mqueue": {}, "autofs": {},
	"binfmt_misc": {}, "bpf": {}, "ramfs": {}, "rpc_pipefs": {}, "nfsd": {},
	"fuse.gvfsd-fuse": {}, "nsfs": {},
}

var ignoredMountPrefixes = []string{
	"/proc", "/sys", "/dev", "/run/credentials", "/run/user", "/nix/store", "/snap",
}

var (
	nvmeMmcRe   = regexp.MustCompile(`^(nvme\d+n\d+|mmcblk\d+)p\d+$`)
	trailingNum = regexp.MustCompile(`\d+$`)
)

// Config allows overriding paths/commands for isolated tests.
type Config struct {
	HomeDir       string
	TrashDir      string
	SSHConfigPath string
	MountsFile    string
	UdisksCmd     string
	Bin7zz        string
	BinBsdtar     string
}

// Service implements local filesystem and archive RPC methods on pale-flintd.
type Service struct {
	srv *server.Server
	cfg Config

	jobMu   sync.Mutex
	jobs    map[string]context.CancelFunc
	nextJob atomic.Uint64
}

// New creates a new files Service and registers all files.* and files.archive.* RPCs.
func New(srv *server.Server, cfg Config) *Service {
	s := &Service{
		srv:  srv,
		cfg:  cfg,
		jobs: make(map[string]context.CancelFunc),
	}
	s.registerRPCs()
	return s
}

func (s *Service) registerRPCs() {
	if s.srv == nil {
		return
	}
	s.srv.RegisterMethod("files.places", s.rpcPlaces)
	s.srv.RegisterMethod("files.list", s.rpcList)
	s.srv.RegisterMethod("files.stat", s.rpcStat)
	s.srv.RegisterMethod("files.preview", s.rpcPreview)
	s.srv.RegisterMethod("files.sha256", s.rpcSHA256)
	s.srv.RegisterMethod("files.mkdir", s.rpcMkdir)
	s.srv.RegisterMethod("files.touch", s.rpcTouch)
	s.srv.RegisterMethod("files.rename", s.rpcRename)
	s.srv.RegisterMethod("files.trash", s.rpcTrash)
	s.srv.RegisterMethod("files.restore", s.rpcRestore)
	s.srv.RegisterMethod("files.empty_trash", s.rpcEmptyTrash)
	s.srv.RegisterMethod("files.delete_permanent", s.rpcDeletePermanent)
	s.srv.RegisterMethod("files.eject", s.rpcEject)
	s.srv.RegisterMethod("files.ssh_hosts", s.rpcSSHHosts)
	s.srv.RegisterMethod("files.open_xdg", s.rpcOpenXDG)
	s.srv.RegisterMethod("files.open_terminal", s.rpcOpenTerminal)
	s.srv.RegisterMethod("files.copy", s.rpcCopy)
	s.srv.RegisterMethod("files.move", s.rpcMove)
	s.srv.RegisterMethod("files.search", s.rpcSearch)
	s.srv.RegisterMethod("files.job.cancel", s.rpcJobCancel)

	s.srv.RegisterMethod("files.archive.inspect", s.rpcArchiveInspect)
	s.srv.RegisterMethod("files.archive.list", s.rpcArchiveList)
	s.srv.RegisterMethod("files.archive.preview_entry", s.rpcArchivePreviewEntry)
	s.srv.RegisterMethod("files.archive.extract", s.rpcArchiveExtract)
	s.srv.RegisterMethod("files.archive.create", s.rpcArchiveCreate)
}

func (s *Service) resolveHome() string {
	if s.cfg.HomeDir != "" {
		return s.cfg.HomeDir
	}
	if env := os.Getenv("PALE_FLINT_FILES_HOME"); env != "" {
		return expandHome(env, "")
	}
	if h, err := os.UserHomeDir(); err == nil && h != "" {
		return h
	}
	return "/"
}

func (s *Service) resolveTrashDir(home string) string {
	if s.cfg.TrashDir != "" {
		return s.cfg.TrashDir
	}
	if env := os.Getenv("PALE_FLINT_FILES_TRASH_DIR"); env != "" {
		return expandHome(env, home)
	}
	if xdg := os.Getenv("XDG_DATA_HOME"); xdg != "" && s.cfg.HomeDir == "" && os.Getenv("PALE_FLINT_FILES_HOME") == "" {
		return filepath.Join(expandHome(xdg, home), "Trash")
	}
	return filepath.Join(home, ".local", "share", "Trash")
}

func (s *Service) resolveSSHConfig(home string) string {
	if s.cfg.SSHConfigPath != "" {
		return s.cfg.SSHConfigPath
	}
	if env := os.Getenv("PALE_FLINT_FILES_SSH_CONFIG"); env != "" {
		return expandHome(env, home)
	}
	return filepath.Join(home, ".ssh", "config")
}

func (s *Service) resolveMountsFile() string {
	if s.cfg.MountsFile != "" {
		return s.cfg.MountsFile
	}
	return "/proc/mounts"
}

func (s *Service) resolveUdisksCmd() string {
	if s.cfg.UdisksCmd != "" {
		return s.cfg.UdisksCmd
	}
	if env := os.Getenv("PALE_FLINT_FILES_UDISKS_CMD"); env != "" {
		return env
	}
	return "udisksctl"
}

func expandHome(p, home string) string {
	p = strings.TrimSpace(p)
	if p == "" {
		return ""
	}
	if strings.HasPrefix(strings.ToLower(p), "file://") {
		rest := p[7:]
		restLower := strings.ToLower(rest)
		if restLower == "localhost" {
			rest = "/"
		} else if strings.HasPrefix(restLower, "localhost/") {
			rest = rest[len("localhost"):]
		}
		if dec, err := url.PathUnescape(rest); err == nil {
			rest = dec
		}
		if rest == "" {
			rest = "/"
		}
		p = rest
	}
	if p == "~" {
		if home != "" {
			return home
		}
		if h, err := os.UserHomeDir(); err == nil {
			return h
		}
		return p
	}
	if strings.HasPrefix(p, "~/") {
		if home == "" {
			home, _ = os.UserHomeDir()
		}
		if home != "" {
			return filepath.Join(home, p[2:])
		}
	}
	return filepath.Clean(p)
}

func (s *Service) startJob(parent context.Context, requestedID string) (string, context.Context, func()) {
	jobID := strings.TrimSpace(requestedID)
	if jobID == "" {
		jobID = fmt.Sprintf("job_%d", s.nextJob.Add(1))
	}
	ctx, cancel := context.WithCancel(parent)
	s.jobMu.Lock()
	if prev, ok := s.jobs[jobID]; ok {
		prev()
	}
	s.jobs[jobID] = cancel
	s.jobMu.Unlock()

	cleanup := func() {
		cancel()
		s.jobMu.Lock()
		delete(s.jobs, jobID)
		s.jobMu.Unlock()
	}
	return jobID, ctx, cleanup
}

func (s *Service) emitJobEvent(clientID uint64, jobID, op, event string, fields map[string]any) {
	if s.srv == nil {
		return
	}
	payload := map[string]any{
		"jobId": jobID,
		"op":    op,
		"event": event,
	}
	for k, v := range fields {
		payload[k] = v
	}
	if clientID > 0 {
		s.srv.PublishToClient(clientID, "files.job", payload)
		s.srv.PublishExcluding("files.job", payload, false, clientID)
	} else {
		s.srv.Publish("files.job", payload, false)
	}
}

func (s *Service) rpcJobCancel(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		JobID string `json:"jobId"`
	}
	if len(params) > 0 {
		if err := json.Unmarshal(params, &p); err != nil {
			return nil, fmt.Errorf("invalid cancel params: %w", err)
		}
	}
	s.jobMu.Lock()
	cancel, ok := s.jobs[p.JobID]
	s.jobMu.Unlock()
	if ok && cancel != nil {
		cancel()
	}
	return map[string]any{"ok": true, "jobId": p.JobID, "cancelled": ok}, nil
}

// Entry represents a local filesystem entry matching helpers/files-fs JSON schema.
type Entry struct {
	ID            string  `json:"id"`
	Name          string  `json:"name"`
	Path          string  `json:"path"`
	Kind          string  `json:"kind"`
	IsDir         bool    `json:"isDir"`
	Ext           string  `json:"ext"`
	Mime          string  `json:"mime"`
	SizeBytes     int64   `json:"sizeBytes"`
	ItemCount     *int    `json:"itemCount"`
	MtimeEpoch    float64 `json:"mtimeEpoch"`
	MtimeText     string  `json:"mtimeText"`
	Perms         string  `json:"perms"`
	IsHidden      bool    `json:"isHidden"`
	IsSymlink     bool    `json:"isSymlink"`
	SymlinkTarget string  `json:"symlinkTarget"`
	IsArchive     bool    `json:"isArchive"`
	ArchiveFormat string  `json:"archiveFormat"`
	IsEncrypted   bool    `json:"isEncrypted"`
	Readable      bool    `json:"readable"`
	Writable      bool    `json:"writable"`
	// Optional trash fields
	TrashName    string `json:"trashName,omitempty"`
	OrigPath     string `json:"origPath,omitempty"`
	DeletionDate string `json:"deletionDate,omitempty"`
}

func countDirItems(path string, limit int) *int {
	f, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer f.Close()
	names, err := f.Readdirnames(limit)
	if err != nil && !errors.Is(err, io.EOF) && len(names) == 0 {
		return nil
	}
	n := len(names)
	return &n
}

func buildEntry(path, name string, countChildren bool) (*Entry, os.FileInfo) {
	if name == "" {
		name = filepath.Base(path)
	}
	lst, err := os.Lstat(path)
	if err != nil {
		return nil, nil
	}
	isSymlink := lst.Mode()&os.ModeSymlink != 0
	symlinkTarget := ""
	st := lst
	if isSymlink {
		if target, err := os.Readlink(path); err == nil {
			symlinkTarget = target
		}
		if resolved, err := os.Stat(path); err == nil {
			st = resolved
		}
	}
	isDir := st.IsDir()
	kind, ext, arcFmt := ClassifyEntry(name, isDir)
	var sizeBytes int64
	if !isDir {
		sizeBytes = st.Size()
	}
	var itemCount *int
	if isDir && countChildren {
		itemCount = countDirItems(path, 5000)
	}
	mtime := st.ModTime()
	mtimeEpoch := float64(mtime.UnixNano()) / 1e9
	return &Entry{
		ID:            path,
		Name:          name,
		Path:          path,
		Kind:          kind,
		IsDir:         isDir,
		Ext:           ext,
		Mime:          GuessMime(name, isDir),
		SizeBytes:     sizeBytes,
		ItemCount:     itemCount,
		MtimeEpoch:    mtimeEpoch,
		MtimeText:     FormatMtime(mtime),
		Perms:         FormatPerms(lst.Mode()),
		IsHidden:      strings.HasPrefix(name, "."),
		IsSymlink:     isSymlink,
		SymlinkTarget: symlinkTarget,
		IsArchive:     arcFmt != "",
		ArchiveFormat: arcFmt,
		IsEncrypted:   false,
		Readable:      unix.Access(path, unix.R_OK) == nil,
		Writable:      unix.Access(path, unix.W_OK) == nil,
	}, lst
}

func statfsUsage(path string) (freeBytes, totalBytes uint64) {
	var sv unix.Statfs_t
	if err := unix.Statfs(path, &sv); err != nil {
		return 0, 0
	}
	bsize := uint64(sv.Bsize)
	return sv.Bavail * bsize, sv.Blocks * bsize
}

func parseXDGUserDirs(home string) map[string]string {
	defaults := map[string]string{
		"home":      home,
		"desktop":   filepath.Join(home, "Desktop"),
		"downloads": filepath.Join(home, "Downloads"),
		"documents": filepath.Join(home, "Documents"),
		"pictures":  filepath.Join(home, "Pictures"),
		"videos":    filepath.Join(home, "Videos"),
	}
	data, err := os.ReadFile(filepath.Join(home, ".config", "user-dirs.dirs"))
	if err != nil {
		return defaults
	}
	keyMap := map[string]string{
		"XDG_DESKTOP_DIR":   "desktop",
		"XDG_DOWNLOAD_DIR":  "downloads",
		"XDG_DOCUMENTS_DIR": "documents",
		"XDG_PICTURES_DIR":  "pictures",
		"XDG_VIDEOS_DIR":    "videos",
	}
	for _, raw := range strings.Split(string(data), "\n") {
		line := strings.TrimSpace(raw)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		destKey, ok := keyMap[strings.TrimSpace(k)]
		if !ok {
			continue
		}
		v = strings.TrimSpace(v)
		v = strings.Trim(v, `"'`)
		v = strings.ReplaceAll(v, "$HOME", home)
		if v != "" {
			defaults[destKey] = filepath.Clean(v)
		}
	}
	return defaults
}

func dirSizeAndCount(root string) (int, int64) {
	entries, err := os.ReadDir(root)
	if err != nil {
		return 0, 0
	}
	topCount := 0
	var totalBytes int64
	for _, e := range entries {
		topCount++
		full := filepath.Join(root, e.Name())
		lst, err := os.Lstat(full)
		if err != nil {
			continue
		}
		if lst.IsDir() {
			_ = filepath.WalkDir(full, func(p string, d os.DirEntry, werr error) error {
				if werr != nil || d.IsDir() {
					return nil
				}
				if fi, err := os.Lstat(p); err == nil {
					totalBytes += fi.Size()
				}
				return nil
			})
		} else {
			totalBytes += lst.Size()
		}
	}
	return topCount, totalBytes
}

func decodeMountEscapes(s string) string {
	r := strings.NewReplacer(`\040`, " ", `\011`, "\t", `\012`, "\n", `\134`, `\`)
	return r.Replace(s)
}

func detectRemovableBlock(device string) bool {
	if !strings.HasPrefix(device, "/dev/") {
		return false
	}
	base := filepath.Base(device)
	parent := base
	if m := nvmeMmcRe.FindStringSubmatch(base); len(m) == 2 {
		parent = m[1]
	} else {
		parent = trailingNum.ReplaceAllString(base, "")
	}
	data, err := os.ReadFile(filepath.Join("/sys/block", parent, "removable"))
	if err != nil {
		return false
	}
	return strings.TrimSpace(string(data)) == "1"
}

func listMounts(mountsFile string) []map[string]any {
	mounts := make([]map[string]any, 0)
	data, err := os.ReadFile(mountsFile)
	if err != nil {
		return mounts
	}
	seen := make(map[string]struct{})
	for _, line := range strings.Split(string(data), "\n") {
		parts := strings.Fields(line)
		if len(parts) < 3 {
			continue
		}
		device := decodeMountEscapes(parts[0])
		mp := decodeMountEscapes(parts[1])
		fstype := parts[2]
		if _, skip := pseudoFSTypes[fstype]; skip {
			continue
		}
		ignored := false
		for _, pref := range ignoredMountPrefixes {
			if mp == pref || strings.HasPrefix(mp, pref+"/") {
				ignored = true
				break
			}
		}
		if ignored {
			continue
		}
		if _, dup := seen[mp]; dup {
			continue
		}
		seen[mp] = struct{}{}

		var total, avail, used uint64
		var pct int
		var sv unix.Statfs_t
		if err := unix.Statfs(mp, &sv); err == nil {
			bsize := uint64(sv.Bsize)
			total = sv.Blocks * bsize
			avail = sv.Bavail * bsize
			bfree := sv.Bfree * bsize
			if total > bfree {
				used = total - bfree
			}
			if total > 0 {
				pct = int((float64(used)/float64(total))*100 + 0.5)
			}
		}
		if total == 0 && mp != "/" {
			continue
		}
		removable := detectRemovableBlock(device) ||
			strings.HasPrefix(mp, "/media/") ||
			strings.HasPrefix(mp, "/run/media/") ||
			strings.HasPrefix(mp, "/mnt/")
		label := "/"
		if mp != "/" {
			label = filepath.Base(mp)
			if label == "" || label == "." {
				label = mp
			}
		}
		mounts = append(mounts, map[string]any{
			"id":             mp,
			"label":          label,
			"mountpoint":     mp,
			"device":         device,
			"fstype":         fstype,
			"totalBytes":     total,
			"usedBytes":      used,
			"availableBytes": avail,
			"percent":        pct,
			"removable":      removable,
			"ejectable":      removable && strings.HasPrefix(device, "/dev/"),
		})
	}
	return mounts
}

func isDir(path string) bool {
	fi, err := os.Stat(path)
	return err == nil && fi.IsDir()
}

func (s *Service) rpcPlaces(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	xdg := parseXDGUserDirs(home)

	places := []map[string]any{
		{"id": "home", "name": "Home", "path": xdg["home"], "exists": isDir(xdg["home"])},
		{"id": "downloads", "name": "Downloads", "path": xdg["downloads"], "exists": isDir(xdg["downloads"])},
		{"id": "documents", "name": "Documents", "path": xdg["documents"], "exists": isDir(xdg["documents"])},
		{"id": "pictures", "name": "Pictures", "path": xdg["pictures"], "exists": isDir(xdg["pictures"])},
		{"id": "videos", "name": "Videos", "path": xdg["videos"], "exists": isDir(xdg["videos"])},
		{"id": "desktop", "name": "Desktop", "path": xdg["desktop"], "exists": isDir(xdg["desktop"])},
	}

	var workspacePtr any
	wsPath := filepath.Join(home, "workspace")
	if isDir(wsPath) {
		workspacePtr = wsPath
		places = append(places, map[string]any{"id": "workspace", "name": "Workspace", "path": wsPath, "exists": true})
	}

	// Android share: Waydroid exposes /sdcard at
	// ~/.local/share/waydroid/data/media/0 (PALE_FLINT_FILES_ANDROID_DIR), while
	// legacy DroidLoom installs used ~/DroidLoom (PALE_FLINT_FILES_DROIDLOOM_DIR).
	type androidCandidate struct {
		id   string
		path string
	}
	var androidCandidates []androidCandidate
	if envAndroid := os.Getenv("PALE_FLINT_FILES_ANDROID_DIR"); envAndroid != "" {
		androidCandidates = append(androidCandidates, androidCandidate{"android", envAndroid})
	}
	if envDL := os.Getenv("PALE_FLINT_FILES_DROIDLOOM_DIR"); envDL != "" {
		androidCandidates = append(androidCandidates, androidCandidate{"droidloom", envDL})
	}
	androidCandidates = append(androidCandidates,
		androidCandidate{"android", filepath.Join(home, ".local", "share", "waydroid", "data", "media", "0")},
		androidCandidate{"droidloom", filepath.Join(home, "DroidLoom")},
		androidCandidate{"droidloom", "/var/lib/droidloom/shared"},
	)
	var droidloomPtr any
	seenAndroidIDs := map[string]bool{}
	for _, cand := range androidCandidates {
		if seenAndroidIDs[cand.id] {
			continue
		}
		if isDir(cand.path) && unix.Access(cand.path, unix.R_OK) == nil {
			seenAndroidIDs[cand.id] = true
			if droidloomPtr == nil {
				droidloomPtr = cand.path
			}
			places = append(places, map[string]any{"id": cand.id, "name": "Android", "path": cand.path, "exists": true})
		}
	}

	trashCount, trashBytes := dirSizeAndCount(filepath.Join(trashDir, "files"))
	return map[string]any{
		"ok":        true,
		"home":      home,
		"xdgDirs":   xdg,
		"workspace": workspacePtr,
		"droidloom": droidloomPtr,
		"places":    places,
		"trash": map[string]any{
			"uri":   "trash:///",
			"path":  trashDir,
			"count": trashCount,
			"bytes": trashBytes,
		},
		"mounts": listMounts(s.resolveMountsFile()),
	}, nil
}

func parseTrashInfo(infoPath string) (origPath, deletionDate string) {
	data, err := os.ReadFile(infoPath)
	if err != nil {
		return "", ""
	}
	for _, line := range strings.Split(string(data), "\n") {
		if strings.HasPrefix(line, "Path=") {
			raw := strings.TrimSpace(line[5:])
			if dec, err := url.PathUnescape(raw); err == nil {
				origPath = dec
			} else {
				origPath = raw
			}
		} else if strings.HasPrefix(line, "DeletionDate=") {
			deletionDate = strings.TrimSpace(line[13:])
		}
	}
	return origPath, deletionDate
}

func (s *Service) rpcList(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path       string `json:"path"`
		ShowHidden bool   `json:"showHidden"`
	}
	if len(params) > 0 {
		if err := json.Unmarshal(params, &p); err != nil {
			return nil, fmt.Errorf("invalid list params: %w", err)
		}
	}
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	rawPath := strings.TrimSpace(p.Path)
	if rawPath == "" {
		rawPath = home
	}

	if rawPath == "trash:///" || rawPath == "trash://" {
		filesDir := filepath.Join(trashDir, "files")
		infoDir := filepath.Join(trashDir, "info")
		entries := make([]*Entry, 0)
		if dirEntries, err := os.ReadDir(filesDir); err == nil {
			for _, de := range dirEntries {
				full := filepath.Join(filesDir, de.Name())
				entry, _ := buildEntry(full, de.Name(), false)
				if entry == nil {
					continue
				}
				orig, delDate := parseTrashInfo(filepath.Join(infoDir, de.Name()+".trashinfo"))
				entry.TrashName = de.Name()
				entry.OrigPath = orig
				entry.DeletionDate = delDate
				entries = append(entries, entry)
			}
		}
		statTarget := filesDir
		if !isDir(statTarget) {
			statTarget = home
		}
		freeB, totalB := statfsUsage(statTarget)
		return map[string]any{
			"ok":         true,
			"path":       "trash:///",
			"parent":     "",
			"freeBytes":  freeB,
			"totalBytes": totalB,
			"entries":    entries,
		}, nil
	}

	target := expandHome(rawPath, home)
	if !isDir(target) {
		parent := ""
		if target != "/" {
			parent = filepath.Dir(target)
		}
		return map[string]any{
			"ok":         false,
			"error":      fmt.Sprintf("Directory not found or not accessible: %s", target),
			"path":       target,
			"parent":     parent,
			"freeBytes":  0,
			"totalBytes": 0,
			"entries":    []*Entry{},
		}, nil
	}

	dirEntries, err := os.ReadDir(target)
	if err != nil {
		parent := ""
		if target != "/" {
			parent = filepath.Dir(target)
		}
		return map[string]any{
			"ok":         false,
			"error":      err.Error(),
			"path":       target,
			"parent":     parent,
			"freeBytes":  0,
			"totalBytes": 0,
			"entries":    []*Entry{},
		}, nil
	}

	entries := make([]*Entry, 0, len(dirEntries))
	for _, de := range dirEntries {
		name := de.Name()
		if !p.ShowHidden && strings.HasPrefix(name, ".") {
			continue
		}
		full := filepath.Join(target, name)
		if entry, _ := buildEntry(full, name, true); entry != nil {
			entries = append(entries, entry)
		}
	}

	freeB, totalB := statfsUsage(target)
	parent := ""
	if target != "/" {
		parent = filepath.Dir(target)
	}
	return map[string]any{
		"ok":         true,
		"path":       target,
		"parent":     parent,
		"freeBytes":  freeB,
		"totalBytes": totalB,
		"entries":    entries,
	}, nil
}

func (s *Service) buildStatMap(rawPath string) map[string]any {
	home := s.resolveHome()
	target := expandHome(rawPath, home)
	entry, lst := buildEntry(target, filepath.Base(target), true)
	if entry == nil || lst == nil {
		return nil
	}
	owner := ""
	group := ""
	if st, ok := lst.Sys().(*syscall.Stat_t); ok {
		uid := strconv.FormatUint(uint64(st.Uid), 10)
		gid := strconv.FormatUint(uint64(st.Gid), 10)
		if u, err := user.LookupId(uid); err == nil {
			owner = u.Username
		} else {
			owner = uid
		}
		if g, err := user.LookupGroupId(gid); err == nil {
			group = g.Name
		} else {
			group = gid
		}
	}
	modeOctal := fmt.Sprintf("%04o", lst.Mode().Perm())
	return map[string]any{
		"ok":            true,
		"id":            entry.ID,
		"name":          entry.Name,
		"path":          entry.Path,
		"kind":          entry.Kind,
		"ext":           entry.Ext,
		"mime":          entry.Mime,
		"sizeBytes":     entry.SizeBytes,
		"itemCount":     entry.ItemCount,
		"mtimeEpoch":    entry.MtimeEpoch,
		"mtimeText":     entry.MtimeText,
		"perms":         entry.Perms,
		"isHidden":      entry.IsHidden,
		"isSymlink":     entry.IsSymlink,
		"symlinkTarget": entry.SymlinkTarget,
		"isArchive":     entry.IsArchive,
		"archiveFormat": entry.ArchiveFormat,
		"isEncrypted":   entry.IsEncrypted,
		"readable":      entry.Readable,
		"writable":      entry.Writable,
		"owner":         owner,
		"group":         group,
		"modeOctal":     modeOctal,
		"isDir":         entry.Kind == "folder",
	}
}

func (s *Service) rpcStat(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid stat params: %w", err)
	}
	info := s.buildStatMap(p.Path)
	if info == nil {
		return map[string]any{"ok": false, "error": fmt.Sprintf("Path not found: %s", p.Path), "path": p.Path}, nil
	}
	return info, nil
}

func (s *Service) rpcPreview(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path     string `json:"path"`
		MaxBytes int    `json:"maxBytes"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid preview params: %w", err)
	}
	info := s.buildStatMap(p.Path)
	if info == nil {
		return map[string]any{"ok": false, "error": fmt.Sprintf("Path not found: %s", p.Path), "path": p.Path}, nil
	}
	maxBytes := p.MaxBytes
	if maxBytes <= 0 {
		maxBytes = 65536
	}
	if maxBytes < 256 {
		maxBytes = 256
	}
	if maxBytes > 262144 {
		maxBytes = 262144
	}
	info["previewKind"] = "binary"
	info["text"] = ""
	info["truncated"] = false
	info["lineCount"] = 0
	info["imageWidth"] = nil
	info["imageHeight"] = nil
	info["imageFormat"] = ""

	if isD, _ := info["isDir"].(bool); isD {
		info["previewKind"] = "directory"
		return info, nil
	}
	if readable, _ := info["readable"].(bool); !readable {
		info["previewKind"] = "unreadable"
		return info, nil
	}

	target, _ := info["path"].(string)
	f, err := os.Open(target)
	if err != nil {
		info["previewKind"] = "unreadable"
		info["error"] = err.Error()
		return info, nil
	}
	defer f.Close()

	readLimit := maxBytes + 1
	if readLimit < 65536 {
		readLimit = 65536
	}
	buf := make([]byte, readLimit)
	n, err := io.ReadFull(f, buf)
	if err != nil && !errors.Is(err, io.EOF) && !errors.Is(err, io.ErrUnexpectedEOF) {
		info["previewKind"] = "unreadable"
		info["error"] = err.Error()
		return info, nil
	}
	raw := buf[:n]
	kind, text, truncated, lineCount, imgW, imgH, imgFmt := PreviewBytes(raw, maxBytes)
	info["previewKind"] = kind
	info["text"] = text
	info["truncated"] = truncated
	info["lineCount"] = lineCount
	if imgW != nil {
		info["imageWidth"] = *imgW
	}
	if imgH != nil {
		info["imageHeight"] = *imgH
	}
	info["imageFormat"] = imgFmt
	return info, nil
}

func (s *Service) rpcSHA256(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid sha256 params: %w", err)
	}
	target := expandHome(p.Path, s.resolveHome())
	f, err := os.Open(target)
	if err != nil {
		return map[string]any{"ok": false, "error": fmt.Sprintf("File not found: %s", target), "path": target}, nil
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil || fi.IsDir() {
		return map[string]any{"ok": false, "error": fmt.Sprintf("File not found: %s", target), "path": target}, nil
	}
	h := sha256.New()
	total, err := io.Copy(h, f)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	return map[string]any{
		"ok":        true,
		"path":      target,
		"sha256":    hex.EncodeToString(h.Sum(nil)),
		"sizeBytes": total,
	}, nil
}

func (s *Service) rpcMkdir(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path    string `json:"path"`
		Parents bool   `json:"parents"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid mkdir params: %w", err)
	}
	target := expandHome(p.Path, s.resolveHome())
	var err error
	if p.Parents {
		err = os.MkdirAll(target, 0o755)
	} else {
		err = os.Mkdir(target, 0o755)
	}
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	return map[string]any{"ok": true, "path": target}, nil
}

func (s *Service) rpcTouch(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid touch params: %w", err)
	}
	target := expandHome(p.Path, s.resolveHome())
	if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	f, err := os.OpenFile(target, os.O_CREATE|os.O_RDWR, 0o644)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	_ = f.Close()
	now := time.Now()
	_ = os.Chtimes(target, now, now)
	return map[string]any{"ok": true, "path": target}, nil
}

func (s *Service) rpcRename(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Src  string `json:"src"`
		Name string `json:"name"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid rename params: %w", err)
	}
	src := expandHome(p.Src, s.resolveHome())
	name := strings.TrimSpace(p.Name)
	if name == "" || name == "." || name == ".." || strings.ContainsAny(name, `/\`) || strings.ContainsRune(name, 0) {
		return map[string]any{"ok": false, "error": fmt.Sprintf("Invalid target name: %q", name), "src": src}, nil
	}
	dst := filepath.Join(filepath.Dir(src), name)
	if _, err := os.Lstat(dst); err == nil {
		return map[string]any{"ok": false, "error": fmt.Sprintf("Destination already exists: %s", dst), "src": src, "dst": dst}, nil
	}
	if err := os.Rename(src, dst); err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "src": src, "dst": dst}, nil
	}
	return map[string]any{"ok": true, "src": src, "dst": dst}, nil
}

func uniqueRenamePath(parent, name string, isDirEntry bool) string {
	stem := name
	ext := ""
	if !isDirEntry {
		ext = filepath.Ext(name)
		stem = strings.TrimSuffix(name, ext)
		if stem == "" {
			stem = name
			ext = ""
		}
	}
	for n := 2; ; n++ {
		cand := filepath.Join(parent, fmt.Sprintf("%s (%d)%s", stem, n, ext))
		if _, err := os.Lstat(cand); os.IsNotExist(err) {
			return cand
		}
	}
}

func isProtectedPath(target, home, trashDir string) bool {
	clean := filepath.Clean(target)
	if clean == "/" || clean == "" {
		return true
	}
	if home != "" && clean == filepath.Clean(home) {
		return true
	}
	if trashDir != "" && clean == filepath.Clean(trashDir) {
		return true
	}
	return false
}

func movePath(src, dst string) error {
	if err := os.Rename(src, dst); err == nil {
		return nil
	} else {
		var linkErr *os.LinkError
		if errors.As(err, &linkErr) && !errors.Is(linkErr.Err, syscall.EXDEV) {
			return err
		}
	}
	if err := copyRecursive(context.Background(), src, dst, nil); err != nil {
		return err
	}
	return os.RemoveAll(src)
}

func (s *Service) rpcTrash(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Paths []string `json:"paths"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid trash params: %w", err)
	}
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	filesDir := filepath.Join(trashDir, "files")
	infoDir := filepath.Join(trashDir, "info")
	if err := os.MkdirAll(filesDir, 0o700); err != nil {
		return nil, err
	}
	if err := os.MkdirAll(infoDir, 0o700); err != nil {
		return nil, err
	}

	trashed := make([]map[string]any, 0, len(p.Paths))
	errs := make([]map[string]any, 0)

	for _, raw := range p.Paths {
		src := expandHome(raw, home)
		if isProtectedPath(src, home, trashDir) {
			errs = append(errs, map[string]any{"path": src, "error": "Refusing to trash protected path"})
			continue
		}
		if _, err := os.Lstat(src); err != nil {
			errs = append(errs, map[string]any{"path": src, "error": "Path not found"})
			continue
		}
		base := filepath.Base(src)
		trashName := base
		for n := 2; ; n++ {
			_, e1 := os.Lstat(filepath.Join(filesDir, trashName))
			_, e2 := os.Lstat(filepath.Join(infoDir, trashName+".trashinfo"))
			if os.IsNotExist(e1) && os.IsNotExist(e2) {
				break
			}
			ext := filepath.Ext(base)
			stem := strings.TrimSuffix(base, ext)
			if stem == "" {
				stem = base
				ext = ""
			}
			trashName = fmt.Sprintf("%s.%d%s", stem, n, ext)
		}

		delDate := time.Now().Format("2006-01-02T15:04:05")
		escapedPath := strings.ReplaceAll(url.PathEscape(src), "%2F", "/")
		infoContent := fmt.Sprintf("[Trash Info]\nPath=%s\nDeletionDate=%s\n", escapedPath, delDate)
		infoPath := filepath.Join(infoDir, trashName+".trashinfo")
		if err := atomicWriteFile(infoPath, []byte(infoContent), 0o600); err != nil {
			errs = append(errs, map[string]any{"path": src, "error": err.Error()})
			continue
		}
		dstPath := filepath.Join(filesDir, trashName)
		if err := movePath(src, dstPath); err != nil {
			_ = os.Remove(infoPath)
			errs = append(errs, map[string]any{"path": src, "error": err.Error()})
			continue
		}
		trashed = append(trashed, map[string]any{
			"src":          src,
			"trashName":    trashName,
			"deletionDate": delDate,
		})
	}
	return map[string]any{
		"ok":      len(errs) == 0,
		"trashed": trashed,
		"errors":  errs,
	}, nil
}

func (s *Service) rpcRestore(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Names []string `json:"names"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid restore params: %w", err)
	}
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	filesDir := filepath.Join(trashDir, "files")
	infoDir := filepath.Join(trashDir, "info")

	restored := make([]map[string]any, 0, len(p.Names))
	errs := make([]map[string]any, 0)

	for _, name := range p.Names {
		if name == "" || name == "." || name == ".." || strings.ContainsAny(name, `/\`) {
			errs = append(errs, map[string]any{"name": name, "error": "Invalid trash entry name"})
			continue
		}
		src := filepath.Join(filesDir, name)
		infoPath := filepath.Join(infoDir, name+".trashinfo")
		lst, err := os.Lstat(src)
		if err != nil {
			errs = append(errs, map[string]any{"name": name, "error": "Trash entry not found"})
			continue
		}
		origPath, _ := parseTrashInfo(infoPath)
		if origPath == "" {
			origPath = filepath.Join(home, name)
		}
		dst := origPath
		parent := filepath.Dir(dst)
		_ = os.MkdirAll(parent, 0o755)
		if _, err := os.Lstat(dst); err == nil {
			dst = uniqueRenamePath(parent, filepath.Base(dst), lst.IsDir() && lst.Mode()&os.ModeSymlink == 0)
		}
		if err := movePath(src, dst); err != nil {
			errs = append(errs, map[string]any{"name": name, "error": err.Error()})
			continue
		}
		_ = os.Remove(infoPath)
		restored = append(restored, map[string]any{"trashName": name, "restoredPath": dst})
	}
	return map[string]any{
		"ok":       len(errs) == 0,
		"restored": restored,
		"errors":   errs,
	}, nil
}

func (s *Service) rpcEmptyTrash(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	removed := 0
	errs := make([]string, 0)
	for _, sub := range []string{"files", "info"} {
		d := filepath.Join(trashDir, sub)
		entries, err := os.ReadDir(d)
		if err != nil {
			if !os.IsNotExist(err) {
				errs = append(errs, err.Error())
			}
			continue
		}
		for _, e := range entries {
			full := filepath.Join(d, e.Name())
			if err := os.RemoveAll(full); err != nil {
				errs = append(errs, fmt.Sprintf("%s: %v", full, err))
			} else if sub == "files" {
				removed++
			}
		}
	}
	return map[string]any{"ok": len(errs) == 0, "removedCount": removed, "errors": errs}, nil
}

func (s *Service) rpcDeletePermanent(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Paths        []string `json:"paths"`
		ConfirmToken string   `json:"confirmToken"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid delete_permanent params: %w", err)
	}
	if strings.TrimSpace(p.ConfirmToken) == "" {
		return map[string]any{
			"ok":      false,
			"error":   "Missing non-empty confirmToken",
			"deleted": []string{},
			"errors":  []string{"missing confirm token"},
		}, nil
	}
	home := s.resolveHome()
	trashDir := s.resolveTrashDir(home)
	deleted := make([]string, 0, len(p.Paths))
	errs := make([]map[string]any, 0)

	for _, raw := range p.Paths {
		if strings.TrimSpace(raw) == "" {
			errs = append(errs, map[string]any{"path": raw, "error": "Refusing to delete empty path"})
			continue
		}
		target := expandHome(raw, home)
		if abs, err := filepath.Abs(target); err == nil {
			target = abs
		}
		if isProtectedPath(target, home, trashDir) {
			errs = append(errs, map[string]any{"path": target, "error": "Refusing to permanently delete protected path"})
			continue
		}
		if _, err := os.Lstat(target); err != nil {
			errs = append(errs, map[string]any{"path": target, "error": "Path not found"})
			continue
		}
		if err := os.RemoveAll(target); err != nil {
			errs = append(errs, map[string]any{"path": target, "error": err.Error()})
			continue
		}
		deleted = append(deleted, target)
	}
	return map[string]any{"ok": len(errs) == 0, "deleted": deleted, "errors": errs}, nil
}

func resolveDeviceForEject(devOrMount, mountsFile string) string {
	if strings.HasPrefix(devOrMount, "/dev/") {
		return devOrMount
	}
	data, err := os.ReadFile(mountsFile)
	if err != nil {
		return devOrMount
	}
	cleanTarget := filepath.Clean(devOrMount)
	for _, line := range strings.Split(string(data), "\n") {
		parts := strings.Fields(line)
		if len(parts) >= 2 && decodeMountEscapes(parts[1]) == cleanTarget {
			return decodeMountEscapes(parts[0])
		}
	}
	return devOrMount
}

func ejectViaUDisksDBus(dev string) error {
	if !strings.HasPrefix(dev, "/dev/") {
		return errors.New("not a block device")
	}
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return err
	}
	defer conn.Close()

	base := filepath.Base(dev)
	blockObjPath := dbus.ObjectPath("/org/freedesktop/UDisks2/block_devices/" + base)
	blockObj := conn.Object("org.freedesktop.UDisks2", blockObjPath)
	opts := map[string]dbus.Variant{}
	if err := blockObj.Call("org.freedesktop.UDisks2.Filesystem.Unmount", 0, opts).Err; err != nil {
		return err
	}
	v, err := blockObj.GetProperty("org.freedesktop.UDisks2.Block.Drive")
	if err == nil {
		if drivePath, ok := v.Value().(dbus.ObjectPath); ok && drivePath != "" && drivePath != "/" {
			driveObj := conn.Object("org.freedesktop.UDisks2", drivePath)
			_ = driveObj.Call("org.freedesktop.UDisks2.Drive.PowerOff", 0, opts).Err
		}
	}
	return nil
}

func (s *Service) rpcEject(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Device string `json:"device"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid eject params: %w", err)
	}
	dev := resolveDeviceForEject(p.Device, s.resolveMountsFile())
	if s.cfg.UdisksCmd == "" && os.Getenv("PALE_FLINT_FILES_UDISKS_CMD") == "" {
		if err := ejectViaUDisksDBus(dev); err == nil {
			return map[string]any{"ok": true, "device": dev, "unmountOutput": "udisks2-dbus", "powerOffOutput": "", "error": ""}, nil
		}
	}
	udisks := s.resolveUdisksCmd()
	tctx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()
	unm := exec.CommandContext(tctx, udisks, "unmount", "-b", dev)
	unmOut, err := unm.CombinedOutput()
	if err != nil {
		return map[string]any{"ok": false, "device": dev, "error": strings.TrimSpace(string(unmOut))}, nil
	}
	pw := exec.CommandContext(tctx, udisks, "power-off", "-b", dev)
	pwOut, err := pw.CombinedOutput()
	errMsg := ""
	if err != nil {
		errMsg = strings.TrimSpace(string(pwOut))
	}
	return map[string]any{
		"ok":             err == nil,
		"device":         dev,
		"unmountOutput":  strings.TrimSpace(string(unmOut)),
		"powerOffOutput": strings.TrimSpace(string(pwOut)),
		"error":          errMsg,
	}, nil
}

// SSHHost represents a parsed Host entry from ~/.ssh/config.
type SSHHost struct {
	Alias    string `json:"alias"`
	HostName string `json:"hostName"`
	User     string `json:"user"`
	Port     int    `json:"port"`
}

func splitSSHLine(line string) []string {
	var tokens []string
	var cur strings.Builder
	inQuote := byte(0)
	for i := 0; i < len(line); i++ {
		ch := line[i]
		if inQuote != 0 {
			if ch == inQuote {
				inQuote = 0
			} else {
				cur.WriteByte(ch)
			}
			continue
		}
		if ch == '#' {
			break
		}
		if ch == '"' || ch == '\'' {
			inQuote = ch
			continue
		}
		if ch == ' ' || ch == '\t' || ch == '=' {
			if cur.Len() > 0 {
				tokens = append(tokens, cur.String())
				cur.Reset()
			}
			continue
		}
		cur.WriteByte(ch)
	}
	if cur.Len() > 0 {
		tokens = append(tokens, cur.String())
	}
	return tokens
}

func parseSSHConfigFile(cfgPath, sshDir, home string, visited map[string]struct{}, order *[]string, hosts map[string]*SSHHost) {
	resolved, err := filepath.EvalSymlinks(cfgPath)
	if err != nil {
		resolved = cfgPath
	}
	if _, seen := visited[resolved]; seen {
		return
	}
	fi, err := os.Stat(resolved)
	if err != nil || fi.IsDir() {
		return
	}
	visited[resolved] = struct{}{}

	f, err := os.Open(resolved)
	if err != nil {
		return
	}
	defer f.Close()

	var currentAliases []string
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		tokens := splitSSHLine(line)
		if len(tokens) < 2 {
			continue
		}
		key := strings.ToLower(tokens[0])
		vals := tokens[1:]

		switch key {
		case "include":
			for _, pat := range vals {
				expanded := expandHome(pat, home)
				if !filepath.IsAbs(expanded) {
					expanded = filepath.Join(sshDir, expanded)
				}
				matches, _ := filepath.Glob(expanded)
				sort.Strings(matches)
				for _, m := range matches {
					parseSSHConfigFile(m, sshDir, home, visited, order, hosts)
				}
			}
		case "match":
			currentAliases = nil
		case "host":
			currentAliases = nil
			for _, pat := range vals {
				if strings.ContainsAny(pat, "*?!") {
					continue
				}
				currentAliases = append(currentAliases, pat)
				if _, ok := hosts[pat]; !ok {
					*order = append(*order, pat)
					hosts[pat] = &SSHHost{Alias: pat, HostName: pat, Port: 22}
				}
			}
		default:
			if len(currentAliases) == 0 {
				continue
			}
			val := vals[0]
			for _, alias := range currentAliases {
				entry := hosts[alias]
				switch key {
				case "hostname":
					if entry.HostName == alias {
						entry.HostName = val
					}
				case "user":
					if entry.User == "" {
						entry.User = val
					}
				case "port":
					if entry.Port == 22 {
						if p, err := strconv.Atoi(val); err == nil && p > 0 {
							entry.Port = p
						}
					}
				}
			}
		}
	}
}

func (s *Service) rpcSSHHosts(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	home := s.resolveHome()
	cfg := s.resolveSSHConfig(home)
	var order []string
	hostsMap := make(map[string]*SSHHost)
	parseSSHConfigFile(cfg, filepath.Dir(cfg), home, make(map[string]struct{}), &order, hostsMap)
	hosts := make([]*SSHHost, 0, len(order))
	for _, a := range order {
		hosts = append(hosts, hostsMap[a])
	}
	return map[string]any{"ok": true, "configPath": cfg, "hosts": hosts}, nil
}

func spawnDetached(name string, args ...string) error {
	cmd := exec.Command(name, args...)
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		return err
	}
	go func() {
		_ = cmd.Wait()
	}()
	return nil
}

func (s *Service) rpcOpenXDG(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid open_xdg params: %w", err)
	}
	target := expandHome(p.Path, s.resolveHome())
	if err := spawnDetached("xdg-open", target); err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	return map[string]any{"ok": true, "path": target}, nil
}

func (s *Service) rpcOpenTerminal(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid open_terminal params: %w", err)
	}
	target := expandHome(p.Path, s.resolveHome())
	if !isDir(target) {
		target = filepath.Dir(target)
	}
	term := os.Getenv("TERMINAL")
	if term == "" {
		term = "foot"
	}
	var err error
	if filepath.Base(term) == "foot" || filepath.Base(term) == "footclient" {
		err = spawnDetached(term, "-D", target)
	} else {
		cmd := exec.Command(term)
		cmd.Dir = target
		cmd.Stdin = nil
		cmd.Stdout = nil
		cmd.Stderr = nil
		cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
		if err = cmd.Start(); err == nil {
			go func() {
				_ = cmd.Wait()
			}()
		}
	}
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error(), "path": target}, nil
	}
	return map[string]any{"ok": true, "path": target}, nil
}

func copyFile(ctx context.Context, src, dst string, onBytes func(int64)) error {
	lst, err := os.Lstat(src)
	if err != nil {
		return err
	}
	if lst.Mode()&os.ModeSymlink != 0 {
		target, err := os.Readlink(src)
		if err != nil {
			return err
		}
		_ = os.Remove(dst)
		return os.Symlink(target, dst)
	}
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()

	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, lst.Mode().Perm())
	if err != nil {
		return err
	}
	defer out.Close()

	buf := make([]byte, 64*1024)
	for {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		n, rerr := in.Read(buf)
		if n > 0 {
			if _, werr := out.Write(buf[:n]); werr != nil {
				return werr
			}
			if onBytes != nil {
				onBytes(int64(n))
			}
		}
		if errors.Is(rerr, io.EOF) {
			break
		}
		if rerr != nil {
			return rerr
		}
	}
	return out.Close()
}

func copyRecursive(ctx context.Context, src, dst string, onBytes func(int64)) error {
	lst, err := os.Lstat(src)
	if err != nil {
		return err
	}
	if !lst.IsDir() || lst.Mode()&os.ModeSymlink != 0 {
		return copyFile(ctx, src, dst, onBytes)
	}
	if err := os.MkdirAll(dst, lst.Mode().Perm()); err != nil {
		return err
	}
	entries, err := os.ReadDir(src)
	if err != nil {
		return err
	}
	for _, e := range entries {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if err := copyRecursive(ctx, filepath.Join(src, e.Name()), filepath.Join(dst, e.Name()), onBytes); err != nil {
			return err
		}
	}
	return nil
}

func totalBytesOf(paths []string) int64 {
	var total int64
	for _, p := range paths {
		lst, err := os.Lstat(p)
		if err != nil {
			continue
		}
		if !lst.IsDir() || lst.Mode()&os.ModeSymlink != 0 {
			total += lst.Size()
			continue
		}
		_ = filepath.WalkDir(p, func(fp string, d os.DirEntry, err error) error {
			if err != nil || d.IsDir() {
				return nil
			}
			if fi, err := os.Lstat(fp); err == nil {
				total += fi.Size()
			}
			return nil
		})
	}
	return total
}

func (s *Service) startCopyOrMove(ctx context.Context, clientID uint64, op string, params json.RawMessage) (any, error) {
	var p struct {
		JobID    string   `json:"jobId"`
		Sources  []string `json:"sources"`
		Dst      string   `json:"dst"`
		Conflict string   `json:"conflict"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid %s params: %w", op, err)
	}
	if len(p.Sources) == 0 || strings.TrimSpace(p.Dst) == "" {
		return nil, fmt.Errorf("sources and dst are required")
	}
	conflict := p.Conflict
	if conflict == "" {
		conflict = "rename"
	}
	home := s.resolveHome()
	dstDir := expandHome(p.Dst, home)
	sources := make([]string, len(p.Sources))
	for i, src := range p.Sources {
		sources[i] = expandHome(src, home)
	}

	jobID, jobCtx, cleanup := s.startJob(ctx, p.JobID)
	go func() {
		defer cleanup()
		totalB := totalBytesOf(sources)
		var doneB int64
		s.emitJobEvent(clientID, jobID, op, "start", map[string]any{
			"bytesTotal": totalB,
			"itemCount":  len(sources),
		})

		onBytes := func(n int64) {
			doneB += n
			pct := 100
			if totalB > 0 {
				pct = int((doneB * 100) / totalB)
				if pct > 100 {
					pct = 100
				}
			}
			s.emitJobEvent(clientID, jobID, op, "progress", map[string]any{
				"bytesDone":  doneB,
				"bytesTotal": totalB,
				"percent":    pct,
			})
		}

		for _, src := range sources {
			if jobCtx.Err() != nil {
				s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": "cancelled"})
				return
			}
			lst, err := os.Lstat(src)
			if err != nil {
				s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": err.Error(), "src": src})
				return
			}
			target := filepath.Join(dstDir, filepath.Base(src))
			if _, err := os.Lstat(target); err == nil {
				switch conflict {
				case "skip":
					continue
				case "ask":
					s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": "Destination exists: " + target})
					return
				case "overwrite":
					if err := os.RemoveAll(target); err != nil {
						s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": err.Error()})
						return
					}
				default:
					target = uniqueRenamePath(dstDir, filepath.Base(src), lst.IsDir() && lst.Mode()&os.ModeSymlink == 0)
				}
			}
			if op == "move" {
				if err := os.Rename(src, target); err == nil {
					if !lst.IsDir() {
						onBytes(lst.Size())
					}
					continue
				}
				if err := copyRecursive(jobCtx, src, target, onBytes); err != nil {
					s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": err.Error()})
					return
				}
				if err := os.RemoveAll(src); err != nil {
					s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": err.Error()})
					return
				}
			} else {
				if err := copyRecursive(jobCtx, src, target, onBytes); err != nil {
					s.emitJobEvent(clientID, jobID, op, "error", map[string]any{"error": err.Error()})
					return
				}
			}
		}
		s.emitJobEvent(clientID, jobID, op, "done", map[string]any{
			"ok":         true,
			"bytesDone":  doneB,
			"bytesTotal": totalB,
			"percent":    100,
		})
	}()

	return map[string]any{"ok": true, "jobId": jobID}, nil
}

func (s *Service) rpcCopy(ctx context.Context, clientID uint64, params json.RawMessage) (any, error) {
	return s.startCopyOrMove(ctx, clientID, "copy", params)
}

func (s *Service) rpcMove(ctx context.Context, clientID uint64, params json.RawMessage) (any, error) {
	return s.startCopyOrMove(ctx, clientID, "move", params)
}

func (s *Service) rpcSearch(ctx context.Context, clientID uint64, params json.RawMessage) (any, error) {
	var p struct {
		JobID      string `json:"jobId"`
		Root       string `json:"root"`
		Query      string `json:"query"`
		Kind       string `json:"kind"`
		Recursive  *bool  `json:"recursive"`
		ShowHidden bool   `json:"showHidden"`
		MaxResults int    `json:"maxResults"`
		MaxDepth   int    `json:"maxDepth"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid search params: %w", err)
	}
	rootDir := expandHome(p.Root, s.resolveHome())
	query := strings.ToLower(strings.TrimSpace(p.Query))
	kindFilter := strings.ToLower(strings.TrimSpace(p.Kind))
	if kindFilter == "" {
		kindFilter = "all"
	}
	recursive := true
	if p.Recursive != nil {
		recursive = *p.Recursive
	}
	maxResults := p.MaxResults
	if maxResults <= 0 {
		maxResults = 200
	}
	maxDepth := p.MaxDepth
	if maxDepth <= 0 {
		maxDepth = 8
	}

	jobID, jobCtx, cleanup := s.startJob(ctx, p.JobID)
	go func() {
		defer cleanup()
		fi, err := os.Stat(rootDir)
		if err != nil || !fi.IsDir() {
			s.emitJobEvent(clientID, jobID, "search", "error", map[string]any{"error": "Search root not found: " + rootDir})
			return
		}
		var rootDev uint64
		if st, ok := fi.Sys().(*syscall.Stat_t); ok {
			rootDev = uint64(st.Dev)
		}

		type stackItem struct {
			dir   string
			depth int
		}
		stack := []stackItem{{dir: rootDir, depth: 0}}
		count := 0
		truncated := false

		for len(stack) > 0 && !truncated {
			if jobCtx.Err() != nil {
				s.emitJobEvent(clientID, jobID, "search", "error", map[string]any{"error": "cancelled"})
				return
			}
			cur := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			entries, err := os.ReadDir(cur.dir)
			if err != nil {
				continue
			}
			for _, de := range entries {
				if jobCtx.Err() != nil {
					s.emitJobEvent(clientID, jobID, "search", "error", map[string]any{"error": "cancelled"})
					return
				}
				name := de.Name()
				if !p.ShowHidden && strings.HasPrefix(name, ".") {
					continue
				}
				full := filepath.Join(cur.dir, name)
				entry, lst := buildEntry(full, name, false)
				if entry == nil || lst == nil {
					continue
				}
				nameMatch := query == "" || strings.Contains(strings.ToLower(name), query)
				kindMatch := kindFilter == "all" || entry.Kind == kindFilter
				if nameMatch && kindMatch {
					s.emitJobEvent(clientID, jobID, "search", "match", map[string]any{"entry": entry})
					count++
					if count >= maxResults {
						truncated = true
						break
					}
				}
				if recursive && cur.depth < maxDepth && lst.IsDir() && lst.Mode()&os.ModeSymlink == 0 {
					if st, ok := lst.Sys().(*syscall.Stat_t); !ok || uint64(st.Dev) == rootDev {
						stack = append(stack, stackItem{dir: full, depth: cur.depth + 1})
					}
				}
			}
		}
		s.emitJobEvent(clientID, jobID, "search", "done", map[string]any{
			"ok":        true,
			"count":     count,
			"truncated": truncated,
		})
	}()
	return map[string]any{"ok": true, "jobId": jobID}, nil
}

func atomicWriteFile(path string, data []byte, mode os.FileMode) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, ".tmp-*")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := func() {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
	}
	if err := tmp.Chmod(mode); err != nil {
		cleanup()
		return err
	}
	if _, err := tmp.Write(data); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Sync(); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	return os.Chmod(path, mode)
}
