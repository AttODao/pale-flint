// SPDX-License-Identifier: GPL-3.0-or-later
package files

import (
	"archive/tar"
	"archive/zip"
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

func shortSocketPath(t *testing.T, name string) string {
	t.Helper()
	dir, err := os.MkdirTemp("", "pf-")
	if err != nil {
		t.Fatalf("mkdir temp socket dir: %v", err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	return filepath.Join(dir, name)
}

func startTestServer(t *testing.T, cfg Config) (*server.Server, *Service, string, func()) {
	t.Helper()
	sock := shortSocketPath(t, "pale-flintd.sock")
	srv := server.New(sock)
	svc := New(srv, cfg)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() {
		defer close(done)
		_ = srv.Serve(ctx)
	}()
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		if c, err := net.Dial("unix", sock); err == nil {
			_ = c.Close()
			break
		}
		time.Sleep(5 * time.Millisecond)
	}
	return srv, svc, sock, func() {
		cancel()
		<-done
	}
}

func rpcCall(t *testing.T, conn net.Conn, sc *bufio.Scanner, id int, method string, params any) map[string]any {
	t.Helper()
	req := map[string]any{"id": id, "method": method, "params": params}
	b, _ := json.Marshal(req)
	b = append(b, '\n')
	if _, err := conn.Write(b); err != nil {
		t.Fatalf("write %s: %v", method, err)
	}
	for sc.Scan() {
		var msg map[string]any
		if err := json.Unmarshal(sc.Bytes(), &msg); err != nil {
			t.Fatalf("unmarshal: %v", err)
		}
		if _, isEvent := msg["event"]; isEvent {
			continue
		}
		if int(msg["id"].(float64)) == id {
			if ok, _ := msg["ok"].(bool); !ok {
				t.Fatalf("rpc %s failed: %v", method, msg["error"])
			}
			data, _ := msg["data"].(map[string]any)
			return data
		}
	}
	t.Fatalf("no response for %s", method)
	return nil
}

func TestLocalFSCRUDTrashAndSSHHosts(t *testing.T) {
	home := t.TempDir()
	trashDir := filepath.Join(home, ".local", "share", "Trash")
	sshDir := filepath.Join(home, ".ssh")
	_ = os.MkdirAll(filepath.Join(sshDir, "conf.d"), 0o700)
	_ = os.WriteFile(filepath.Join(sshDir, "config"), []byte(`
Include conf.d/*.conf
Host attodesk
  HostName attodesk.attodao.cc
  User attodao
  Port 2222
Host *
  User ignored
`), 0o600)
	_ = os.WriteFile(filepath.Join(sshDir, "conf.d", "pad.conf"), []byte(`
Host attopad
  HostName 100.64.0.2
  User tablet
`), 0o600)

	_, _, sock, stop := startTestServer(t, Config{
		HomeDir:       home,
		TrashDir:      trashDir,
		SSHConfigPath: filepath.Join(sshDir, "config"),
	})
	defer stop()

	conn, err := net.Dial("unix", sock)
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	defer conn.Close()
	sc := bufio.NewScanner(conn)
	sc.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)

	// 1. files.places
	places := rpcCall(t, conn, sc, 1, "files.places", map[string]any{})
	if places["home"] != home {
		t.Fatalf("unexpected home: %v", places["home"])
	}

	// 2. mkdir, touch, rename, stat, preview, sha256
	sub := filepath.Join(home, "docs", "nested")
	if res := rpcCall(t, conn, sc, 2, "files.mkdir", map[string]any{"path": sub, "parents": true}); res["ok"] != true {
		t.Fatalf("mkdir failed: %v", res)
	}
	note := filepath.Join(sub, "hello.txt")
	_ = os.WriteFile(note, []byte("hello pale-flint\nline 2\n"), 0o644)

	st := rpcCall(t, conn, sc, 3, "files.stat", map[string]any{"path": note})
	if st["kind"] != "doc" || st["isDir"] != false {
		t.Fatalf("unexpected stat: %v", st)
	}
	prev := rpcCall(t, conn, sc, 4, "files.preview", map[string]any{"path": note})
	if prev["previewKind"] != "text" || !strings.Contains(prev["text"].(string), "hello pale-flint") {
		t.Fatalf("unexpected preview: %v", prev)
	}
	sha := rpcCall(t, conn, sc, 5, "files.sha256", map[string]any{"path": note})
	if len(sha["sha256"].(string)) != 64 {
		t.Fatalf("unexpected sha256: %v", sha)
	}

	ren := rpcCall(t, conn, sc, 6, "files.rename", map[string]any{"src": note, "name": "renamed.txt"})
	if ren["ok"] != true {
		t.Fatalf("rename failed: %v", ren)
	}
	renamed := filepath.Join(sub, "renamed.txt")

	// 3. Trash, list trash:///, restore, empty_trash, delete_permanent protected check
	tr := rpcCall(t, conn, sc, 7, "files.trash", map[string]any{"paths": []string{renamed}})
	if tr["ok"] != true {
		t.Fatalf("trash failed: %v", tr)
	}
	if _, err := os.Stat(renamed); !os.IsNotExist(err) {
		t.Fatalf("file still exists after trash")
	}
	tlist := rpcCall(t, conn, sc, 8, "files.list", map[string]any{"path": "trash:///"})
	tEntries := tlist["entries"].([]any)
	if len(tEntries) != 1 {
		t.Fatalf("expected 1 trash entry, got %d", len(tEntries))
	}
	tName := tEntries[0].(map[string]any)["trashName"].(string)
	rest := rpcCall(t, conn, sc, 9, "files.restore", map[string]any{"names": []string{tName}})
	if rest["ok"] != true {
		t.Fatalf("restore failed: %v", rest)
	}
	if _, err := os.Stat(renamed); err != nil {
		t.Fatalf("restored file missing: %v", err)
	}
	delProt := rpcCall(t, conn, sc, 10, "files.delete_permanent", map[string]any{"paths": []string{home}, "confirmToken": "yes"})
	if delProt["ok"] != false {
		t.Fatalf("expected protected home deletion to be refused: %v", delProt)
	}

	// 4. SSH hosts
	sshRes := rpcCall(t, conn, sc, 11, "files.ssh_hosts", map[string]any{})
	hosts := sshRes["hosts"].([]any)
	if len(hosts) != 2 {
		t.Fatalf("expected 2 ssh hosts, got %v", hosts)
	}

	// 5. Unix socket latency check for files.list (< 5 ms)
	listDir := filepath.Join(home, "bench")
	_ = os.MkdirAll(listDir, 0o755)
	for i := 0; i < 40; i++ {
		_ = os.WriteFile(filepath.Join(listDir, "file_"+string(rune('a'+i%26))+".txt"), []byte("x"), 0o644)
	}
	// Warmup
	_ = rpcCall(t, conn, sc, 20, "files.list", map[string]any{"path": listDir})
	t0 := time.Now()
	const iters = 20
	for i := 0; i < iters; i++ {
		res := rpcCall(t, conn, sc, 100+i, "files.list", map[string]any{"path": listDir})
		if res["ok"] != true {
			t.Fatalf("list failed: %v", res)
		}
	}
	avg := time.Since(t0) / iters
	t.Logf("files.list Unix socket avg latency: %v", avg)
	if avg >= 5*time.Millisecond {
		t.Fatalf("files.list latency %v exceeded 5ms budget", avg)
	}
}

func TestStreamingCopyMoveSearch(t *testing.T) {
	home := t.TempDir()
	srcDir := filepath.Join(home, "src")
	dstDir := filepath.Join(home, "dst")
	_ = os.MkdirAll(srcDir, 0o755)
	_ = os.MkdirAll(dstDir, 0o755)
	srcFile := filepath.Join(srcDir, "sample.md")
	_ = os.WriteFile(srcFile, []byte("# Title\nBody\n"), 0o644)

	_, _, sock, stop := startTestServer(t, Config{HomeDir: home})
	defer stop()

	conn, err := net.Dial("unix", sock)
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	defer conn.Close()
	sc := bufio.NewScanner(conn)
	sc.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)

	_ = rpcCall(t, conn, sc, 1, "subscribe", map[string]any{"topics": []string{"files.job"}})
	res := rpcCall(t, conn, sc, 2, "files.copy", map[string]any{
		"jobId":   "cp1",
		"sources": []string{srcFile},
		"dst":     dstDir,
	})
	if res["jobId"] != "cp1" {
		t.Fatalf("unexpected jobId: %v", res)
	}

	// Wait for done event
	gotDone := false
	_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
	for sc.Scan() {
		var msg map[string]any
		_ = json.Unmarshal(sc.Bytes(), &msg)
		if msg["event"] == "files.job" {
			data, _ := msg["data"].(map[string]any)
			if data["jobId"] == "cp1" && data["event"] == "done" {
				gotDone = true
				break
			}
		}
	}
	if !gotDone {
		t.Fatalf("did not receive done event for files.copy")
	}
	if _, err := os.Stat(filepath.Join(dstDir, "sample.md")); err != nil {
		t.Fatalf("copied file missing: %v", err)
	}

	// Search
	_ = conn.SetReadDeadline(time.Time{})
	_ = rpcCall(t, conn, sc, 3, "files.search", map[string]any{
		"jobId": "s1",
		"root":  home,
		"query": "sample",
	})
	matches := 0
	_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
	for sc.Scan() {
		var msg map[string]any
		_ = json.Unmarshal(sc.Bytes(), &msg)
		if msg["event"] == "files.job" {
			data, _ := msg["data"].(map[string]any)
			if data["jobId"] == "s1" {
				if data["event"] == "match" {
					matches++
				} else if data["event"] == "done" {
					break
				}
			}
		}
	}
	if matches < 2 {
		t.Fatalf("expected >=2 search matches, got %d", matches)
	}
}

func TestEmitJobEventSingleDelivery(t *testing.T) {
	home := t.TempDir()
	srcDir := filepath.Join(home, "src")
	dstA := filepath.Join(home, "dstA")
	dstC := filepath.Join(home, "dstC")
	_ = os.MkdirAll(srcDir, 0o755)
	_ = os.MkdirAll(dstA, 0o755)
	_ = os.MkdirAll(dstC, 0o755)
	srcFile := filepath.Join(srcDir, "one.txt")
	_ = os.WriteFile(srcFile, []byte("hello"), 0o644)

	_, _, sock, stop := startTestServer(t, Config{HomeDir: home})
	defer stop()

	dial := func() (net.Conn, *bufio.Scanner) {
		conn, err := net.Dial("unix", sock)
		if err != nil {
			t.Fatalf("dial: %v", err)
		}
		sc := bufio.NewScanner(conn)
		sc.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)
		return conn, sc
	}

	connA, scA := dial()
	defer connA.Close()
	connB, scB := dial()
	defer connB.Close()
	connC, scC := dial()
	defer connC.Close()

	// Client A (requester) and Client B (observer) subscribe to files.job; Client C does not.
	_ = rpcCall(t, connA, scA, 1, "subscribe", map[string]any{"topics": []string{"files.job"}})
	_ = rpcCall(t, connB, scB, 1, "subscribe", map[string]any{"topics": []string{"files.job"}})

	countDoneAfterFlush := func(conn net.Conn, sc *bufio.Scanner, pingID int, jobID string) int {
		_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		doneCount := 0
		for sc.Scan() {
			var msg map[string]any
			if err := json.Unmarshal(sc.Bytes(), &msg); err != nil {
				t.Fatalf("unmarshal: %v", err)
			}
			if msg["event"] == "files.job" {
				data, _ := msg["data"].(map[string]any)
				if data["jobId"] == jobID && data["event"] == "done" {
					doneCount++
					break
				}
			}
		}
		// Flush channel order by issuing a synchronous ping and counting any trailing duplicate events.
		pingReq, _ := json.Marshal(map[string]any{"id": pingID, "method": "ping"})
		if _, err := conn.Write(append(pingReq, '\n')); err != nil {
			t.Fatalf("write ping: %v", err)
		}
		for sc.Scan() {
			var msg map[string]any
			if err := json.Unmarshal(sc.Bytes(), &msg); err != nil {
				t.Fatalf("unmarshal: %v", err)
			}
			if msg["event"] == "files.job" {
				data, _ := msg["data"].(map[string]any)
				if data["jobId"] == jobID && data["event"] == "done" {
					doneCount++
				}
				continue
			}
			if id, ok := msg["id"].(float64); ok && int(id) == pingID {
				break
			}
		}
		return doneCount
	}

	// 1. Subscribed requester A triggers copy -> A and B each get exactly 1 done event.
	_ = rpcCall(t, connA, scA, 2, "files.copy", map[string]any{
		"jobId":   "cp_sub",
		"sources": []string{srcFile},
		"dst":     dstA,
	})
	if got := countDoneAfterFlush(connA, scA, 10, "cp_sub"); got != 1 {
		t.Fatalf("subscribed requester received %d done events for cp_sub, want 1", got)
	}
	if got := countDoneAfterFlush(connB, scB, 11, "cp_sub"); got != 1 {
		t.Fatalf("subscribed observer received %d done events for cp_sub, want 1", got)
	}

	// 2. Unsubscribed requester C triggers copy -> C and B each get exactly 1 done event.
	_ = rpcCall(t, connC, scC, 2, "files.copy", map[string]any{
		"jobId":   "cp_unsub",
		"sources": []string{srcFile},
		"dst":     dstC,
	})
	if got := countDoneAfterFlush(connC, scC, 12, "cp_unsub"); got != 1 {
		t.Fatalf("unsubscribed requester received %d done events for cp_unsub, want 1", got)
	}
	if got := countDoneAfterFlush(connB, scB, 13, "cp_unsub"); got != 1 {
		t.Fatalf("subscribed observer received %d done events for cp_unsub, want 1", got)
	}
}

func TestArchiveNativeFormatsAndSecurity(t *testing.T) {
	home := t.TempDir()
	svc := New(nil, Config{HomeDir: home})

	srcDir := filepath.Join(home, "payload")
	_ = os.MkdirAll(filepath.Join(srcDir, "sub"), 0o755)
	_ = os.WriteFile(filepath.Join(srcDir, "a.txt"), []byte("alpha content"), 0o644)
	_ = os.WriteFile(filepath.Join(srcDir, "sub", "b.txt"), []byte("beta content"), 0o644)
	_ = os.WriteFile(filepath.Join(srcDir, ".DS_Store"), []byte("junk"), 0o644)

	ctx := context.Background()
	for _, tc := range []struct {
		name   string
		format string
	}{
		{"test.zip", "zip"},
		{"test.tar.gz", "tar.gz"},
		{"test.tar.zst", "tar.zst"},
	} {
		arcPath := filepath.Join(home, tc.name)
		if err := svc.CreateArchive(ctx, arcPath, tc.format, "normal", true, "", []string{srcDir}, nil); err != nil {
			t.Fatalf("CreateArchive %s: %v", tc.format, err)
		}
		members, _, err := svc.readArchiveMembers(ctx, arcPath, tc.format, "")
		if err != nil {
			t.Fatalf("readArchiveMembers %s: %v", tc.format, err)
		}
		for _, m := range members {
			if strings.Contains(m.InnerPath, ".DS_Store") {
				t.Fatalf("junk file was not excluded in %s", tc.format)
			}
		}
		dest := filepath.Join(home, "out_"+tc.format)
		if _, err := svc.ExtractArchive(ctx, arcPath, dest, nil, false, "overwrite", "", nil); err != nil {
			t.Fatalf("ExtractArchive %s: %v", tc.format, err)
		}
		got, err := os.ReadFile(filepath.Join(dest, "payload", "sub", "b.txt"))
		if err != nil || string(got) != "beta content" {
			t.Fatalf("extracted content mismatch for %s: %q %v", tc.format, string(got), err)
		}
	}

	// Adversarial Zip-Slip archive: MUST reject with ZERO files written outside dest!
	slipZip := filepath.Join(home, "evil-slip.zip")
	f, _ := os.Create(slipZip)
	zw := zip.NewWriter(f)
	w, _ := zw.Create("../escaped.txt")
	_, _ = w.Write([]byte("pwned"))
	_ = zw.Close()
	_ = f.Close()

	slipDest := filepath.Join(home, "slip-dest")
	if _, err := svc.ExtractArchive(ctx, slipZip, slipDest, nil, false, "overwrite", "", nil); err == nil {
		t.Fatalf("expected Zip-Slip archive to be rejected")
	}
	if _, err := os.Stat(filepath.Join(home, "escaped.txt")); !os.IsNotExist(err) {
		t.Fatalf("Zip-Slip wrote file outside dest!")
	}

	// Adversarial symlink escape tar archive: MUST reject with ZERO files written!
	symTar := filepath.Join(home, "evil-sym.tar")
	tf, _ := os.Create(symTar)
	tw := tar.NewWriter(tf)
	_ = tw.WriteHeader(&tar.Header{
		Name:     "escape_link",
		Typeflag: tar.TypeSymlink,
		Linkname: "../../etc/passwd",
		Mode:     0o777,
	})
	_ = tw.Close()
	_ = tf.Close()

	symDest := filepath.Join(home, "sym-dest")
	if _, err := svc.ExtractArchive(ctx, symTar, symDest, nil, false, "overwrite", "", nil); err == nil {
		t.Fatalf("expected symlink escape tar archive to be rejected")
	}

	// Optional 7zz AES-256 test when 7zz is available on PATH (e.g. attodesk Nix shell)
	if _, err := exec.LookPath("7zz"); err == nil {
		enc7z := filepath.Join(home, "secret.7z")
		if err := svc.CreateArchive(ctx, enc7z, "7z", "fast", false, "MyS3cret!", []string{filepath.Join(srcDir, "a.txt")}, nil); err != nil {
			t.Fatalf("7zz encrypted create failed: %v", err)
		}
		out7z := filepath.Join(home, "out_7z")
		if _, err := svc.ExtractArchive(ctx, enc7z, out7z, nil, false, "overwrite", "MyS3cret!", nil); err != nil {
			t.Fatalf("7zz encrypted extract failed: %v", err)
		}
		got, err := os.ReadFile(filepath.Join(out7z, "a.txt"))
		if err != nil || string(got) != "alpha content" {
			t.Fatalf("7zz extracted content mismatch: %q %v", string(got), err)
		}
	}
}

func TestListIsDirAndFileURIExpansion(t *testing.T) {
	home := t.TempDir()
	spacedDir := filepath.Join(home, "My Docs")
	subFolder := filepath.Join(spacedDir, "SubFolder")
	if err := os.MkdirAll(subFolder, 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}
	noteFile := filepath.Join(spacedDir, "notes.txt")
	if err := os.WriteFile(noteFile, []byte("hello"), 0o644); err != nil {
		t.Fatalf("write: %v", err)
	}

	_, _, sock, stop := startTestServer(t, Config{
		HomeDir: home,
	})
	defer stop()

	conn, err := net.Dial("unix", sock)
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	defer conn.Close()
	sc := bufio.NewScanner(conn)
	sc.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)

	// List via percent-encoded file:/// URI
	encodedPath := strings.ReplaceAll(spacedDir, " ", "%20")
	res := rpcCall(t, conn, sc, 1, "files.list", map[string]any{"path": "file://" + encodedPath})
	if res["ok"] != true {
		t.Fatalf("expected ok=true for file:/// URI, got: %v", res)
	}
	if res["path"] != spacedDir {
		t.Fatalf("expected decoded path %q, got %v", spacedDir, res["path"])
	}
	entries, ok := res["entries"].([]any)
	if !ok || len(entries) != 2 {
		t.Fatalf("expected 2 entries, got: %v", res["entries"])
	}
	seenDir := false
	seenFile := false
	for _, raw := range entries {
		e, _ := raw.(map[string]any)
		isDirVal, hasIsDir := e["isDir"].(bool)
		if !hasIsDir {
			t.Fatalf("entry missing boolean isDir field: %v", e)
		}
		if e["name"] == "SubFolder" {
			if !isDirVal {
				t.Fatalf("expected SubFolder isDir=true, got false")
			}
			seenDir = true
		} else if e["name"] == "notes.txt" {
			if isDirVal {
				t.Fatalf("expected notes.txt isDir=false, got true")
			}
			seenFile = true
		}
	}
	if !seenDir || !seenFile {
		t.Fatalf("did not see both SubFolder and notes.txt: %v", entries)
	}

	// Also verify file://localhost/... URI form
	resLocalhost := rpcCall(t, conn, sc, 2, "files.list", map[string]any{"path": "file://localhost" + encodedPath})
	if resLocalhost["ok"] != true || resLocalhost["path"] != spacedDir {
		t.Fatalf("expected ok=true and path %q for file://localhost URI, got: %v", spacedDir, resLocalhost)
	}
}
