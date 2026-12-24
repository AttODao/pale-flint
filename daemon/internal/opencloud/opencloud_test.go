// SPDX-License-Identifier: GPL-3.0-or-later
package opencloud

import (
	"bufio"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

type mockOCFile struct {
	content []byte
	etag    string
}

func newMockOpenCloudServer(t *testing.T) (*httptest.Server, *sync.Mutex, map[string]*mockOCFile, *atomic.Int64) {
	t.Helper()
	var mu sync.Mutex
	files := map[string]*mockOCFile{
		"notes.md": {content: []byte("initial remote\n"), etag: "etag-v1"},
	}
	var drivesHits atomic.Int64
	var lastChallenge string

	var ts *httptest.Server
	ts = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		switch {
		case r.URL.Path == "/.well-known/openid-configuration":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"authorization_endpoint": ts.URL + "/signin/v1/identifier/_/authorize",
				"token_endpoint":         ts.URL + "/konnect/v1/token",
			})
			return

		case r.URL.Path == "/signin/v1/identifier/_/authorize":
			q := r.URL.Query()
			if q.Get("client_id") != "OpenCloudDesktop" {
				http.Error(w, "wrong client_id", 400)
				return
			}
			if q.Get("code_challenge_method") != "S256" {
				http.Error(w, "wrong pkce", 400)
				return
			}
			lastChallenge = q.Get("code_challenge")
			redir := q.Get("redirect_uri")
			if strings.HasSuffix(redir, "/") {
				http.Error(w, "redirect_uri must not have trailing slash", 400)
				return
			}
			cbURL := fmt.Sprintf("%s/?code=mock-code-123&state=%s", redir, url.QueryEscape(q.Get("state")))
			http.Redirect(w, r, cbURL, http.StatusFound)
			return

		case r.URL.Path == "/konnect/v1/token":
			_ = r.ParseForm()
			if r.Form.Get("grant_type") == "authorization_code" {
				ver := r.Form.Get("code_verifier")
				sum := sha256.Sum256([]byte(ver))
				if base64.RawURLEncoding.EncodeToString(sum[:]) != lastChallenge {
					http.Error(w, "pkce mismatch", 400)
					return
				}
			}
			_ = json.NewEncoder(w).Encode(map[string]any{
				"access_token":  "tok-access-1",
				"refresh_token": "tok-refresh-1",
				"expires_in":    3600,
			})
			return

		case r.URL.Path == "/graph/v1.0/me/drives":
			drivesHits.Add(1)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"value": []map[string]any{
					{
						"id":        "drive-personal-1",
						"name":      "Personal",
						"driveType": "personal",
						"quota":     map[string]any{"used": 1024, "total": 1048576},
						"root":      map[string]any{"webDavUrl": ts.URL + "/dav/spaces/drive-personal-1"},
					},
				},
			})
			return

		case strings.HasPrefix(r.URL.Path, "/graph/v1beta1/") && strings.HasSuffix(r.URL.Path, "/createLink"):
			// Return 404 to test fallback to /graph/v1.0/
			w.WriteHeader(404)
			return

		case strings.HasPrefix(r.URL.Path, "/graph/v1.0/") && strings.HasSuffix(r.URL.Path, "/createLink"):
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			pwd, _ := body["password"].(string)
			if strings.TrimSpace(pwd) == "" {
				http.Error(w, "password required by server policy", 400)
				return
			}
			w.WriteHeader(200)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"id":          "perm-1",
				"hasPassword": true,
				"link": map[string]any{
					"webUrl": ts.URL + "/s/mock-share-link",
					"type":   body["type"],
				},
			})
			return

		case strings.HasPrefix(r.URL.Path, "/dav/spaces/drive-personal-1"):
			rel := strings.TrimPrefix(r.URL.Path, "/dav/spaces/drive-personal-1")
			rel = strings.Trim(rel, "/")
			switch r.Method {
			case "PROPFIND":
				w.Header().Set("Content-Type", "application/xml; charset=utf-8")
				w.WriteHeader(207)
				if r.Header.Get("Depth") == "0" && rel != "" {
					if f, ok := files[rel]; ok {
						_, _ = io.WriteString(w, fmt.Sprintf(`<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" xmlns:oc="http://owncloud.org/ns"><d:response><d:href>/dav/spaces/drive-personal-1/%s</d:href><d:propstat><d:prop><d:getcontentlength>%d</d:getcontentlength><d:getetag>"%s"</d:getetag><d:resourcetype/><oc:id>item-%s</oc:id></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>`, rel, len(f.content), f.etag, rel))
						return
					}
					w.WriteHeader(404)
					return
				}
				var sb strings.Builder
				sb.WriteString(`<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" xmlns:oc="http://owncloud.org/ns">`)
				sb.WriteString(`<d:response><d:href>/dav/spaces/drive-personal-1/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>`)
				for k, f := range files {
					sb.WriteString(fmt.Sprintf(`<d:response><d:href>/dav/spaces/drive-personal-1/%s</d:href><d:propstat><d:prop><d:getcontentlength>%d</d:getcontentlength><d:getetag>"%s"</d:getetag><d:resourcetype/><oc:id>item-%s</oc:id></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>`, k, len(f.content), f.etag, k))
				}
				sb.WriteString(`</d:multistatus>`)
				_, _ = io.WriteString(w, sb.String())
				return
			case "GET":
				if f, ok := files[rel]; ok {
					w.Header().Set("ETag", `"`+f.etag+`"`)
					w.WriteHeader(200)
					_, _ = w.Write(f.content)
					return
				}
				w.WriteHeader(404)
				return
			case "PUT":
				b, _ := io.ReadAll(r.Body)
				newETag := fmt.Sprintf("etag-%d", time.Now().UnixNano())
				files[rel] = &mockOCFile{content: b, etag: newETag}
				w.Header().Set("ETag", `"`+newETag+`"`)
				w.WriteHeader(201)
				return
			}
		}
		w.WriteHeader(404)
	}))
	return ts, &mu, files, &drivesHits
}

func TestOpenCloudOIDCShareLinksSyncConflictAndDpmsPause(t *testing.T) {
	ts, mu, remoteFiles, drivesHits := newMockOpenCloudServer(t)
	defer ts.Close()

	tmp := t.TempDir()
	stateDir := filepath.Join(tmp, "state")
	cfgDir := filepath.Join(tmp, "config")
	cacheDir := filepath.Join(tmp, "cache")
	secFile := filepath.Join(tmp, "secrets.json")

	svc := New(nil, Config{
		StateDir:          stateDir,
		ConfigDir:         cfgDir,
		CacheDir:          cacheDir,
		AllowInsecureHTTP: true,
		SecretStore:       remote.NewSecretStore(secFile, ""),
		IntervalSec:       5,
		OpenBrowser: func(authURL string) error {
			// Simulate browser visiting OIDC authorize URL -> follows redirect to loopback server!
			go func() {
				resp, err := http.Get(authURL)
				if err == nil {
					_, _ = io.Copy(io.Discard, resp.Body)
					_ = resp.Body.Close()
				}
			}()
			return nil
		},
	})

	ctx := context.Background()

	// 1. OIDC PKCE S256 loopback login
	loginRes, err := svc.LoginOIDC(ctx, ts.URL, "OpenCloudDesktop", "selective")
	if err != nil || loginRes["ok"] != true {
		t.Fatalf("OIDC login failed: %v %v", loginRes, err)
	}
	// Verify zero tokens in files-state.json
	stateBytes, _ := os.ReadFile(filepath.Join(stateDir, "files-state.json"))
	if strings.Contains(string(stateBytes), "tok-access-1") || strings.Contains(string(stateBytes), "tok-refresh-1") {
		t.Fatalf("OIDC token leaked into files-state.json!")
	}

	// 2. LibreGraph spaces & WebDAV list
	spRes, _ := svc.rpcSpaces(ctx, 0, nil)
	if spRes.(map[string]any)["ok"] != true {
		t.Fatalf("spaces failed: %v", spRes)
	}
	listParams, _ := json.Marshal(map[string]any{"driveId": "personal"})
	listRes, _ := svc.rpcList(ctx, 0, listParams)
	if listRes.(map[string]any)["ok"] != true {
		t.Fatalf("list failed: %v", listRes)
	}

	// 3. Share link with v1beta1 -> v1.0 fallback & mandatory auto-generated password
	shParams, _ := json.Marshal(map[string]any{
		"driveId":          "personal",
		"itemId":           "item-notes.md",
		"type":             "view",
		"generatePassword": true,
	})
	shRes, _ := svc.rpcShareCreate(ctx, 0, shParams)
	shMap := shRes.(map[string]any)
	if shMap["ok"] != true || shMap["hasPassword"] != true || shMap["generatedPassword"] == "" {
		t.Fatalf("share_create failed: %v", shMap)
	}

	// 4. Pin notes.md and run initial sync pass -> downloads to cacheDir
	pinParams, _ := json.Marshal(map[string]any{"driveId": "personal", "relPath": "notes.md"})
	if res, _ := svc.rpcPin(ctx, 0, pinParams); res.(map[string]any)["ok"] != true {
		t.Fatalf("pin failed: %v", res)
	}
	out1 := svc.RunSyncPass(ctx, true)
	localNote := filepath.Join(cacheDir, "drive-personal-1", "notes.md")
	got, err := os.ReadFile(localNote)
	if err != nil || string(got) != "initial remote\n" {
		t.Fatalf("initial sync download failed: %q %v (state=%v)", string(got), err, out1)
	}
	// Verify atomic 0600 permissions on files-sync-state.json
	stInfo, err := os.Stat(filepath.Join(stateDir, "files-sync-state.json"))
	if err != nil || stInfo.Mode().Perm() != 0o600 {
		t.Fatalf("files-sync-state.json must be 0600, got %v %v", stInfo, err)
	}

	// 5. Concurrent local & remote edit -> MUST preserve conflict copy!
	_ = os.WriteFile(localNote, []byte("local concurrent edit\n"), 0o644)
	mu.Lock()
	remoteFiles["notes.md"] = &mockOCFile{content: []byte("remote concurrent edit\n"), etag: "etag-v2"}
	mu.Unlock()

	out2 := svc.RunSyncPass(ctx, true)
	pinnedOut := out2["pinnedItems"].(map[string]any)
	itemOut := pinnedOut["drive-personal-1:notes.md"].(map[string]any)
	if itemOut["sync"] != "conflict" {
		t.Fatalf("expected conflict status, got %v", itemOut)
	}
	conflictPath, _ := itemOut["conflictPath"].(string)
	if conflictPath == "" || !strings.Contains(conflictPath, "(conflict ") {
		t.Fatalf("missing conflict copy path: %v", itemOut)
	}
	confBytes, err := os.ReadFile(conflictPath)
	if err != nil || string(confBytes) != "local concurrent edit\n" {
		t.Fatalf("conflict copy did not preserve local edit: %q %v", string(confBytes), err)
	}
	mainBytes, _ := os.ReadFile(localNote)
	if string(mainBytes) != "remote concurrent edit\n" {
		t.Fatalf("main file did not receive remote content: %q", string(mainBytes))
	}

	// 6. dpmsOff poll pause verification
	svc.SetDpmsOff(true)
	runCtx, cancel := context.WithCancel(ctx)
	done := make(chan struct{})
	go func() {
		defer close(done)
		svc.Run(runCtx)
	}()
	time.Sleep(150 * time.Millisecond)
	hitsWhileOff := drivesHits.Load()
	time.Sleep(200 * time.Millisecond)
	if drivesHits.Load() != hitsWhileOff {
		t.Fatalf("expected zero remote polls while dpmsOff=true")
	}
	// Turning dpmsOff -> false wakes the sync loop immediately
	svc.SetDpmsOff(false)
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		if drivesHits.Load() > hitsWhileOff {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}
	if drivesHits.Load() <= hitsWhileOff {
		t.Fatalf("expected sync loop to wake on dpmsOff=false")
	}
	cancel()
	<-done

	// 7. RunSyncCLI --once compatibility
	code := RunSyncCLI(ctx, []string{
		"--once",
		"--state-dir", stateDir,
		"--config-dir", cfgDir,
		"--cache-dir", cacheDir,
		"--secret-store-file", secFile,
		"--allow-insecure-http",
	})
	if code != 0 {
		t.Fatalf("RunSyncCLI --once exited %d", code)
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

func TestSharedFilesStateMutexNoClobber(t *testing.T) {
	stateDir := t.TempDir()
	secFile := filepath.Join(stateDir, "secrets.json")
	sec := remote.NewSecretStore(secFile, "")

	sock := shortSocketPath(t, "pale-flintd.sock")
	srv := server.New(sock)
	remSvc := remote.New(srv, remote.Config{
		StateDir:    stateDir,
		SecretStore: sec,
	})
	ocSvc := New(srv, Config{
		StateDir:    stateDir,
		ConfigDir:   t.TempDir(),
		CacheDir:    t.TempDir(),
		SecretStore: sec,
	})
	_ = remSvc

	// Run concurrent bookmark saves (via remote.Service RPC) and pin writes (via opencloud.Service)
	// against the same StateDir to verify remote & opencloud share one files-state.json mutex.
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	srvDone := make(chan struct{})
	go func() {
		defer close(srvDone)
		_ = srv.Serve(ctx)
	}()
	defer func() {
		cancel()
		<-srvDone
	}()

	var conn net.Conn
	var dialErr error
	for i := 0; i < 50; i++ {
		conn, dialErr = net.Dial("unix", sock)
		if dialErr == nil {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if dialErr != nil {
		t.Fatalf("dial server sock: %v", dialErr)
	}
	defer conn.Close()
	sc := bufio.NewScanner(conn)
	sc.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)

	const count = 20
	var wg sync.WaitGroup
	wg.Add(2)

	go func() {
		defer wg.Done()
		for i := 0; i < count; i++ {
			params, _ := json.Marshal(map[string]any{
				"driveId": "drive-1",
				"relPath": fmt.Sprintf("doc-%d.md", i),
			})
			if _, err := ocSvc.rpcPin(ctx, 0, params); err != nil {
				t.Errorf("rpcPin %d: %v", i, err)
			}
		}
	}()

	go func() {
		defer wg.Done()
		for i := 0; i < count; i++ {
			req, _ := json.Marshal(map[string]any{
				"id":     i + 1,
				"method": "files.remote.bookmarks_save",
				"params": map[string]any{
					"id":  fmt.Sprintf("bm_%d", i),
					"uri": fmt.Sprintf("sftp://host/path/%d", i),
				},
			})
			if _, err := conn.Write(append(req, '\n')); err != nil {
				t.Errorf("write bookmarks_save %d: %v", i, err)
				return
			}
			if !sc.Scan() {
				t.Errorf("read bookmarks_save resp %d: %v", i, sc.Err())
				return
			}
			var resp map[string]any
			if err := json.Unmarshal(sc.Bytes(), &resp); err != nil || resp["ok"] != true {
				t.Errorf("bookmarks_save %d failed: %s %v", i, sc.Text(), err)
				return
			}
		}
	}()

	wg.Wait()

	raw, err := os.ReadFile(filepath.Join(stateDir, "files-state.json"))
	if err != nil {
		t.Fatalf("read files-state.json: %v", err)
	}
	var finalState map[string]any
	if err := json.Unmarshal(raw, &finalState); err != nil {
		t.Fatalf("unmarshal files-state.json: %v", err)
	}
	pinned, _ := finalState["pinned"].(map[string]any)
	bookmarks, _ := finalState["bookmarks"].([]any)
	if len(pinned) != count {
		t.Fatalf("expected %d pinned entries preserved, got %d", count, len(pinned))
	}
	if len(bookmarks) != count {
		t.Fatalf("expected %d bookmarks preserved, got %d", count, len(bookmarks))
	}
}
