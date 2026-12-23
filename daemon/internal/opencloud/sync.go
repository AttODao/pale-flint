// SPDX-License-Identifier: GPL-3.0-or-later
package opencloud

import (
	"context"
	"encoding/json"
	"encoding/xml"
	"flag"
	"fmt"
	"io"
	"net/url"
	"os"
	"os/signal"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/unix"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
)

var conflictNameRe = regexp.MustCompile(` \(conflict \d{8}-\d{6}\)`)

const syncPropfindBody = `<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:getcontentlength/>
    <d:getetag/>
    <d:resourcetype/>
  </d:prop>
</d:propfind>
`

type remoteMeta struct {
	RelPath   string
	ETag      string
	SizeBytes int64
	IsDir     bool
}

type syncConfigFile struct {
	Files struct {
		OpenCloud struct {
			SyncMode      string `json:"syncMode"`
			CacheLimitMiB int    `json:"cacheLimitMiB"`
		} `json:"opencloud"`
		Sync struct {
			Enable      *bool `json:"enable"`
			IntervalSec int   `json:"intervalSec"`
		} `json:"sync"`
	} `json:"files"`
}

func (s *Service) readConfigJSON() syncConfigFile {
	var cfg syncConfigFile
	p := filepath.Join(s.resolveConfigDir(), "config.json")
	if data, err := os.ReadFile(p); err == nil {
		_ = json.Unmarshal(data, &cfg)
	}
	return cfg
}

func (s *Service) syncEnabledByConfig() (bool, int, int) {
	cfg := s.readConfigJSON()
	enabled := true
	if cfg.Files.Sync.Enable != nil {
		enabled = *cfg.Files.Sync.Enable
	}
	interval := s.cfg.IntervalSec
	if interval <= 0 {
		interval = cfg.Files.Sync.IntervalSec
	}
	if interval <= 0 {
		interval = 30
	}
	cacheLimit := s.cfg.CacheLimitMiB
	if cacheLimit <= 0 {
		cacheLimit = cfg.Files.OpenCloud.CacheLimitMiB
	}
	if cacheLimit <= 0 {
		cacheLimit = 8192
	}
	return enabled, interval, cacheLimit
}

func (s *Service) propfindMeta(ctx context.Context, auth, webdavBase, relPath, depth string) (int, []remoteMeta, error) {
	itemURL := buildWebDAVItemURL(webdavBase, relPath)
	st, _, body, err := s.doHTTP(ctx, "PROPFIND", itemURL, map[string]string{
		"Authorization": auth,
		"Depth":         depth,
		"Content-Type":  "application/xml; charset=utf-8",
	}, []byte(syncPropfindBody))
	if err != nil {
		return 0, nil, err
	}
	if st != 200 && st != 207 {
		return st, nil, nil
	}
	var ms ocMultistatus
	if err := xml.Unmarshal(body, &ms); err != nil {
		return st, nil, err
	}
	baseU, _ := url.Parse(webdavBase)
	basePrefix := strings.TrimRight(baseU.Path, "/")
	items := make([]remoteMeta, 0, len(ms.Responses))
	for _, r := range ms.Responses {
		hrefPath := r.Href
		if u, err := url.Parse(r.Href); err == nil && u.Path != "" {
			hrefPath = u.Path
		}
		if unesc, err := url.PathUnescape(hrefPath); err == nil {
			hrefPath = unesc
		}
		cleanHref := path.Clean("/" + strings.TrimPrefix(hrefPath, "/"))
		childRel := strings.TrimLeft(strings.TrimPrefix(cleanHref, basePrefix), "/")
		var prop ocProp
		for _, ps := range r.Propstats {
			if strings.Contains(ps.Status, "200") || prop.ETag == "" {
				prop = ps.Prop
				if strings.Contains(ps.Status, "200") {
					break
				}
			}
		}
		items = append(items, remoteMeta{
			RelPath:   childRel,
			ETag:      strings.Trim(prop.ETag, `"`),
			SizeBytes: prop.ContentLength,
			IsDir:     prop.ResourceType.Collection != nil || strings.HasSuffix(r.Href, "/"),
		})
	}
	return st, items, nil
}

func (s *Service) listRemoteTree(ctx context.Context, auth, webdavBase, relRoot string) map[string]remoteMeta {
	result := make(map[string]remoteMeta)
	queue := []string{relRoot}
	visited := make(map[string]struct{})
	for len(queue) > 0 {
		cur := queue[0]
		queue = queue[1:]
		if _, seen := visited[cur]; seen {
			continue
		}
		visited[cur] = struct{}{}
		st, items, err := s.propfindMeta(ctx, auth, webdavBase, cur, "1")
		if err != nil || (st != 200 && st != 207) {
			continue
		}
		for _, it := range items {
			if it.RelPath == cur || it.RelPath == "" {
				continue
			}
			if it.IsDir {
				queue = append(queue, it.RelPath)
			} else {
				result[it.RelPath] = it
			}
		}
	}
	return result
}

func conflictCopyPath(localPath string) string {
	ext := filepath.Ext(localPath)
	stem := strings.TrimSuffix(localPath, ext)
	if stem == "" {
		stem = localPath
		ext = ""
	}
	stamp := time.Now().Format("20060102-150405")
	return fmt.Sprintf("%s (conflict %s)%s", stem, stamp, ext)
}

func (s *Service) reconcileFile(
	ctx context.Context,
	auth, driveID, webdavBase, relPath string,
	remoteInfo *remoteMeta,
	cacheDir string,
	syncIndex map[string]map[string]any,
	recentJobs *[]map[string]any,
) map[string]any {
	now := time.Now().Unix()
	key := driveID + ":" + relPath
	localPath := filepath.Join(cacheDir, driveID, filepath.FromSlash(relPath))
	baseEntry := syncIndex[key]

	fi, localErr := os.Stat(localPath)
	localExists := localErr == nil && !fi.IsDir()
	remoteExists := remoteInfo != nil && !remoteInfo.IsDir

	localChanged := false
	if localExists {
		if baseEntry == nil {
			localChanged = true
		} else {
			baseMtime, _ := baseEntry["localMtimeNs"].(float64)
			baseSize, _ := baseEntry["localSize"].(float64)
			if fi.ModTime().UnixNano() != int64(baseMtime) || fi.Size() != int64(baseSize) {
				localChanged = true
			}
		}
	}

	remoteChanged := false
	remoteETag := ""
	if remoteExists {
		remoteETag = remoteInfo.ETag
		if baseEntry == nil {
			remoteChanged = true
		} else if strField(baseEntry, "etag") != remoteETag {
			remoteChanged = true
		}
	}

	download := func() (string, int64, error) {
		itemURL := buildWebDAVItemURL(webdavBase, relPath)
		st, hdrs, data, err := s.doHTTP(ctx, "GET", itemURL, map[string]string{"Authorization": auth}, nil)
		if err != nil {
			return "", 0, err
		}
		if st != 200 && st != 206 {
			return "", 0, fmt.Errorf("download HTTP %d", st)
		}
		if err := os.MkdirAll(filepath.Dir(localPath), 0o755); err != nil {
			return "", 0, err
		}
		tmp, err := os.CreateTemp(filepath.Dir(localPath), ".sync-*")
		if err != nil {
			return "", 0, err
		}
		tmpName := tmp.Name()
		if _, err := tmp.Write(data); err != nil {
			_ = tmp.Close()
			_ = os.Remove(tmpName)
			return "", 0, err
		}
		_ = tmp.Close()
		if err := os.Rename(tmpName, localPath); err != nil {
			_ = os.Remove(tmpName)
			return "", 0, err
		}
		etag := strings.Trim(hdrs.Get("ETag"), `"`)
		if etag == "" {
			etag = remoteETag
		}
		return etag, int64(len(data)), nil
	}

	upload := func(ifMatch string) (string, int64, int, error) {
		data, err := os.ReadFile(localPath)
		if err != nil {
			return "", 0, 0, err
		}
		hdrs := map[string]string{
			"Authorization": auth,
			"Content-Type":  "application/octet-stream",
		}
		if ifMatch != "" {
			hdrs["If-Match"] = `"` + strings.Trim(ifMatch, `"`) + `"`
		}
		itemURL := buildWebDAVItemURL(webdavBase, relPath)
		st, respHdrs, _, err := s.doHTTP(ctx, "PUT", itemURL, hdrs, data)
		if err != nil {
			return "", 0, st, err
		}
		if st != 200 && st != 201 && st != 204 {
			return "", 0, st, fmt.Errorf("upload HTTP %d", st)
		}
		etag := strings.Trim(respHdrs.Get("ETag"), `"`)
		return etag, int64(len(data)), st, nil
	}

	recordSynced := func(etag string, sizeB int64, jobType string) map[string]any {
		if st, err := os.Stat(localPath); err == nil {
			syncIndex[key] = map[string]any{
				"etag":         etag,
				"localMtimeNs": float64(st.ModTime().UnixNano()),
				"localSize":    float64(st.Size()),
				"updatedAt":    now,
			}
			sizeB = st.Size()
		}
		if jobType != "" {
			*recentJobs = append(*recentJobs, map[string]any{
				"id":        fmt.Sprintf("sync_%d_%s", now, path.Base(relPath)),
				"type":      jobType,
				"label":     path.Base(relPath),
				"status":    "done",
				"percent":   100,
				"bytes":     sizeB,
				"updatedAt": now,
			})
		}
		return map[string]any{
			"sync":      "synced",
			"etag":      etag,
			"localPath": localPath,
			"sizeBytes": sizeB,
			"updatedAt": now,
		}
	}

	// Case 1: Both exist and both changed -> CONFLICT COPY PRESERVATION!
	if localExists && remoteExists && localChanged && remoteChanged {
		conflictPath := conflictCopyPath(localPath)
		_ = os.Rename(localPath, conflictPath)
		etag, sizeB, err := download()
		if err != nil {
			return map[string]any{"sync": "error", "error": err.Error(), "localPath": localPath, "updatedAt": now}
		}
		res := recordSynced(etag, sizeB, "conflict")
		res["sync"] = "conflict"
		res["conflictPath"] = conflictPath
		return res
	}

	// Case 2: Remote exists, local missing or remote changed (and local clean) -> download
	if remoteExists && (!localExists || remoteChanged) {
		etag, sizeB, err := download()
		if err != nil {
			return map[string]any{"sync": "error", "error": err.Error(), "localPath": localPath, "updatedAt": now}
		}
		return recordSynced(etag, sizeB, "download")
	}

	// Case 3: Local exists and changed (or remote missing) -> upload
	if localExists && (!remoteExists || localChanged) {
		ifMatch := ""
		if baseEntry != nil {
			ifMatch = strField(baseEntry, "etag")
		}
		etag, sizeB, st, err := upload(ifMatch)
		if err != nil {
			// If server returned 412 Precondition Failed, preserve local conflict copy & download remote!
			if st == 412 {
				conflictPath := conflictCopyPath(localPath)
				_ = os.Rename(localPath, conflictPath)
				dlEtag, dlSize, dlErr := download()
				if dlErr == nil {
					res := recordSynced(dlEtag, dlSize, "conflict")
					res["sync"] = "conflict"
					res["conflictPath"] = conflictPath
					return res
				}
			}
			return map[string]any{"sync": "error", "error": err.Error(), "localPath": localPath, "updatedAt": now}
		}
		return recordSynced(etag, sizeB, "upload")
	}

	// Case 4: Both clean and in sync
	var sz int64
	if fi != nil {
		sz = fi.Size()
	}
	return map[string]any{
		"sync":      "synced",
		"etag":      remoteETag,
		"localPath": localPath,
		"sizeBytes": sz,
		"updatedAt": now,
	}
}

func (s *Service) enforcePreviewCacheLimit(cacheDir string, limitMiB int) {
	if limitMiB <= 0 {
		return
	}
	previewDir := filepath.Join(cacheDir, "_preview")
	entries, err := os.ReadDir(previewDir)
	if err != nil {
		return
	}
	type item struct {
		path  string
		size  int64
		mtime time.Time
	}
	var list []item
	var total int64
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		p := filepath.Join(previewDir, e.Name())
		if fi, err := os.Stat(p); err == nil {
			list = append(list, item{path: p, size: fi.Size(), mtime: fi.ModTime()})
			total += fi.Size()
		}
	}
	limitBytes := int64(limitMiB) * 1024 * 1024
	if total <= limitBytes {
		return
	}
	sort.Slice(list, func(i, j int) bool { return list[i].mtime.Before(list[j].mtime) })
	for _, it := range list {
		if total <= limitBytes {
			break
		}
		if os.Remove(it.path) == nil {
			total -= it.size
		}
	}
}

// RunSyncPass executes one complete two-way OpenCloud sync pass, writes atomic 0600
// files-sync-state.json, and publishes a files.sync_state event on pale-flintd.sock.
func (s *Service) RunSyncPass(ctx context.Context, daemonRunning bool) map[string]any {
	stateDir := s.resolveStateDir()
	cacheDir := s.resolveCacheDir()
	syncStatePath := filepath.Join(stateDir, "files-sync-state.json")
	indexPath := filepath.Join(stateDir, "sync-index.json")
	_, _, cacheLimitMiB := s.syncEnabledByConfig()

	s.stateMu.Lock()
	filesState := s.loadFilesState()
	s.stateMu.Unlock()

	acct, _ := filesState["opencloud"].(map[string]any)
	now := time.Now().Unix()

	if acct == nil || strField(acct, "serverUrl") == "" {
		out := map[string]any{
			"daemonRunning": daemonRunning,
			"pid":           os.Getpid(),
			"updatedAt":     now,
			"paused":        s.DpmsOff(),
			"account": map[string]any{
				"configured":      false,
				"online":          false,
				"serverUrl":       "",
				"user":            "",
				"quotaUsedBytes":  0,
				"quotaTotalBytes": 0,
				"syncMode":        "virtual",
				"lastSyncAt":      0,
				"lastError":       "",
			},
			"pinnedItems": map[string]any{},
			"activeJobs":  []any{},
			"recentJobs":  []any{},
		}
		_ = remote.AtomicWriteJSON(syncStatePath, out)
		if s.srv != nil {
			s.srv.Publish("files.sync_state", out, true)
		}
		return out
	}

	syncIndex := make(map[string]map[string]any)
	if raw, err := os.ReadFile(indexPath); err == nil {
		_ = json.Unmarshal(raw, &syncIndex)
	}

	pinnedItemsOut := make(map[string]any)
	recentJobs := make([]map[string]any, 0)
	var quotaUsed, quotaTotal int64
	online := false
	lastError := ""
	syncMode := strField(acct, "syncMode")
	if syncMode == "" {
		syncMode = "virtual"
	}

	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		lastError = err.Error()
	} else {
		drives, qUsed, qTotal, err := s.fetchDrives(ctx, acct, auth)
		if err != nil {
			lastError = err.Error()
		} else {
			online = true
			quotaUsed = qUsed
			quotaTotal = qTotal
			driveMap := make(map[string]string, len(drives))
			for _, d := range drives {
				driveMap[strField(d, "id")] = strField(d, "webDavUrl")
			}

			reconcileTree := func(driveID, relRoot string) string {
				wbase := driveMap[driveID]
				if wbase == "" {
					wbase = strField(acct, "serverUrl") + "/dav/spaces/" + escapeDriveItem(driveID)
				}
				remoteFiles := s.listRemoteTree(ctx, auth, wbase, relRoot)
				localRoot := filepath.Join(cacheDir, driveID)
				if relRoot != "" {
					localRoot = filepath.Join(localRoot, filepath.FromSlash(relRoot))
				}
				allSet := make(map[string]struct{}, len(remoteFiles))
				for k := range remoteFiles {
					allSet[k] = struct{}{}
				}
				if fi, err := os.Stat(localRoot); err == nil && fi.IsDir() {
					_ = filepath.WalkDir(localRoot, func(p string, d os.DirEntry, werr error) error {
						if werr != nil || d.IsDir() {
							return nil
						}
						fn := d.Name()
						if strings.HasPrefix(fn, ".sync-") || strings.HasPrefix(fn, ".tmp-") || conflictNameRe.MatchString(fn) {
							return nil
						}
						if rel, err := filepath.Rel(filepath.Join(cacheDir, driveID), p); err == nil {
							allSet[filepath.ToSlash(rel)] = struct{}{}
						}
						return nil
					})
				}
				allRels := make([]string, 0, len(allSet))
				for k := range allSet {
					allRels = append(allRels, k)
				}
				sort.Strings(allRels)
				folderStatus := "synced"
				for _, frel := range allRels {
					var rPtr *remoteMeta
					if rm, ok := remoteFiles[frel]; ok {
						rmCopy := rm
						rPtr = &rmCopy
					}
					res := s.reconcileFile(ctx, auth, driveID, wbase, frel, rPtr, cacheDir, syncIndex, &recentJobs)
					pinnedItemsOut[driveID+":"+frel] = res
					if res["sync"] == "conflict" {
						folderStatus = "conflict"
					}
				}
				return folderStatus
			}

			// 1. Reconcile pinned items
			if pinnedCfg, ok := filesState["pinned"].(map[string]any); ok {
				for key, raw := range pinnedCfg {
					item, ok := raw.(map[string]any)
					if !ok {
						continue
					}
					did := strField(item, "driveId")
					rel, err := normalizeRelPath(strField(item, "relPath"))
					if did == "" || err != nil {
						continue
					}
					isDir, _ := item["isDir"].(bool)
					if isDir {
						folderStatus := reconcileTree(did, rel)
						pinnedItemsOut[key] = map[string]any{
							"sync":      folderStatus,
							"etag":      "",
							"localPath": filepath.Join(cacheDir, did, filepath.FromSlash(rel)),
							"sizeBytes": 0,
							"updatedAt": now,
						}
					} else {
						wbase := driveMap[did]
						if wbase == "" {
							wbase = strField(acct, "serverUrl") + "/dav/spaces/" + escapeDriveItem(did)
						}
						stCode, metas, _ := s.propfindMeta(ctx, auth, wbase, rel, "0")
						var rPtr *remoteMeta
						if (stCode == 200 || stCode == 207) && len(metas) > 0 {
							rCopy := metas[0]
							rPtr = &rCopy
						}
						pinnedItemsOut[key] = s.reconcileFile(ctx, auth, did, wbase, rel, rPtr, cacheDir, syncIndex, &recentJobs)
					}
				}
			}

			// 2. Reconcile selected continuous-sync folders
			if syncedFolders, ok := filesState["syncedFolders"].([]any); ok {
				for _, raw := range syncedFolders {
					sf, ok := raw.(map[string]any)
					if !ok {
						continue
					}
					did := strField(sf, "driveId")
					rel, err := normalizeRelPath(strField(sf, "relPath"))
					if did == "" || err != nil {
						continue
					}
					reconcileTree(did, rel)
				}
			}

			_ = remote.AtomicWriteJSON(indexPath, syncIndex)
			s.enforcePreviewCacheLimit(cacheDir, cacheLimitMiB)
		}
	}

	if len(recentJobs) > 25 {
		recentJobs = recentJobs[len(recentJobs)-25:]
	}
	var lastSyncAt int64
	if online {
		lastSyncAt = time.Now().Unix()
	}

	out := map[string]any{
		"daemonRunning": daemonRunning,
		"pid":           os.Getpid(),
		"updatedAt":     time.Now().Unix(),
		"paused":        s.DpmsOff(),
		"account": map[string]any{
			"configured":      true,
			"online":          online,
			"serverUrl":       strField(acct, "serverUrl"),
			"user":            strField(acct, "user"),
			"quotaUsedBytes":  quotaUsed,
			"quotaTotalBytes": quotaTotal,
			"syncMode":        syncMode,
			"lastSyncAt":      lastSyncAt,
			"lastError":       lastError,
		},
		"pinnedItems": pinnedItemsOut,
		"activeJobs":  []any{},
		"recentJobs":  recentJobs,
	}
	_ = remote.AtomicWriteJSON(syncStatePath, out)
	if s.srv != nil {
		s.srv.Publish("files.sync_state", out, true)
	}
	return out
}

// watchInotify watches cacheDir recursively via Linux inotify and calls s.Wake()
// on local file writes/moves/deletes (debounced). Zero polling!
func (s *Service) watchInotify(ctx context.Context) {
	fd, err := unix.InotifyInit1(unix.IN_CLOEXEC | unix.IN_NONBLOCK)
	if err != nil {
		return
	}
	defer unix.Close(fd)

	cacheDir := s.resolveCacheDir()
	_ = os.MkdirAll(cacheDir, 0o755)

	watched := make(map[string]struct{})
	addWatches := func() {
		_ = filepath.WalkDir(cacheDir, func(p string, d os.DirEntry, err error) error {
			if err != nil || !d.IsDir() {
				return nil
			}
			if _, ok := watched[p]; ok {
				return nil
			}
			mask := uint32(unix.IN_CLOSE_WRITE | unix.IN_MOVED_TO | unix.IN_CREATE | unix.IN_DELETE)
			if _, err := unix.InotifyAddWatch(fd, p, mask); err == nil {
				watched[p] = struct{}{}
			}
			return nil
		})
	}
	addWatches()

	// Use unix.Poll so we wake cleanly on ctx cancellation without busy-spinning.
	buf := make([]byte, 4096)
	for {
		if ctx.Err() != nil {
			return
		}
		pfd := []unix.PollFd{{Fd: int32(fd), Events: unix.POLLIN}}
		n, err := unix.Poll(pfd, 1000)
		if err != nil {
			if err == syscall.EINTR {
				continue
			}
			return
		}
		if n <= 0 {
			continue
		}
		rn, err := unix.Read(fd, buf)
		if err != nil || rn <= 0 {
			continue
		}
		triggered := false
		for off := 0; off+unix.SizeofInotifyEvent <= rn; {
			ev := (*unix.InotifyEvent)(unsafe.Pointer(&buf[off]))
			nameLen := int(ev.Len)
			name := ""
			if nameLen > 0 && off+unix.SizeofInotifyEvent+nameLen <= rn {
				rawName := buf[off+unix.SizeofInotifyEvent : off+unix.SizeofInotifyEvent+nameLen]
				name = strings.TrimRight(string(rawName), "\x00")
			}
			off += unix.SizeofInotifyEvent + nameLen
			if strings.HasPrefix(name, ".sync-") || strings.HasPrefix(name, ".tmp-") || conflictNameRe.MatchString(name) {
				continue
			}
			triggered = true
		}
		if triggered {
			addWatches()
			s.Wake()
		}
	}
}

// Run runs the integrated event-driven background OpenCloud sync loop inside pale-flintd.
// Pauses periodic remote poll ticks while dpmsOff == true, waking on resume or inotify edits.
func (s *Service) Run(ctx context.Context) {
	enabled, intervalSec, _ := s.syncEnabledByConfig()
	if !enabled {
		return
	}

	go s.watchInotify(ctx)

	// Listen for SIGUSR1 for backward-compatible external wakeups.
	usrCh := make(chan os.Signal, 1)
	signal.Notify(usrCh, syscall.SIGUSR1)
	defer signal.Stop(usrCh)

	// Run initial pass only if configured or immediately once.
	lastState := s.RunSyncPass(ctx, true)

	for {
		_, intervalSec, _ = s.syncEnabledByConfig()
		configured := false
		if acct, ok := lastState["account"].(map[string]any); ok {
			configured, _ = acct["configured"].(bool)
		}

		// Battery-safe & zero idle ticker: when dpmsOff == true OR no OpenCloud account is
		// configured, block purely on wakeCh/SIGUSR1/ctx.Done() without scheduling a timer.
		if s.DpmsOff() || !configured {
			select {
			case <-ctx.Done():
				s.markStopped(lastState)
				return
			case <-s.wakeCh:
			case <-usrCh:
			}
		} else {
			waitDur := time.Duration(max(5, intervalSec)) * time.Second
			timer := time.NewTimer(waitDur)
			select {
			case <-ctx.Done():
				timer.Stop()
				s.markStopped(lastState)
				return
			case <-s.wakeCh:
				timer.Stop()
			case <-usrCh:
				timer.Stop()
			case <-timer.C:
			}
		}

		// Re-check dpmsOff right before periodic remote poll unless explicitly woken.
		lastState = s.RunSyncPass(ctx, true)
	}
}

func (s *Service) markStopped(lastState map[string]any) {
	if lastState == nil {
		return
	}
	lastState["daemonRunning"] = false
	lastState["updatedAt"] = time.Now().Unix()
	_ = remote.AtomicWriteJSON(filepath.Join(s.resolveStateDir(), "files-sync-state.json"), lastState)
}

// RunSyncCLI implements the `pale-flintd files-sync [--once] ...` backward-compatible CLI.
func RunSyncCLI(ctx context.Context, args []string) int {
	fs := flag.NewFlagSet("files-sync", flag.ContinueOnError)
	once := fs.Bool("once", false, "Run a single sync pass and exit 0")
	intervalSec := fs.Int("interval-sec", 30, "Sync interval in seconds")
	cacheDir := fs.String("cache-dir", "", "Cache directory")
	stateDir := fs.String("state-dir", "", "State directory")
	configDir := fs.String("config-dir", "", "Config directory")
	secretCmd := fs.String("secret-cmd", "", "Secret tool command")
	secretStoreFile := fs.String("secret-store-file", "", "Hermetic test secret store file")
	cacheLimitMiB := fs.Int("cache-limit-mib", 0, "Cache limit in MiB")
	allowHTTP := fs.Bool("allow-insecure-http", false, "Allow insecure http:// for local mock tests")

	if err := fs.Parse(args); err != nil {
		return 2
	}

	svc := New(nil, Config{
		StateDir:          *stateDir,
		ConfigDir:         *configDir,
		CacheDir:          *cacheDir,
		AllowInsecureHTTP: *allowHTTP,
		SecretStore:       remote.NewSecretStore(*secretStoreFile, *secretCmd),
		IntervalSec:       *intervalSec,
		CacheLimitMiB:     *cacheLimitMiB,
	})

	if *once {
		res := svc.RunSyncPass(ctx, false)
		b, _ := json.Marshal(res)
		_, _ = io.WriteString(os.Stdout, string(b)+"\n")
		return 0
	}

	svc.Run(ctx)
	return 0
}
