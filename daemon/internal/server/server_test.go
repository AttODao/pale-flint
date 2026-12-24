// SPDX-License-Identifier: GPL-3.0-or-later
package server

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestServerProtocolAndPubSub(t *testing.T) {
	dir := t.TempDir()
	sock := filepath.Join(dir, "pale-flintd.sock")

	srv := New(sock)
	var dpmsChanges atomic.Int32
	srv.OnDpmsChange(func(off bool) {
		if off {
			dpmsChanges.Add(1)
		}
	})
	var disconnected atomic.Uint64
	srv.OnDisconnect(func(id uint64) {
		disconnected.Store(id)
	})

	srv.Publish("sensor", map[string]any{"orientation": "normal"}, true)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	errCh := make(chan error, 1)
	go func() {
		errCh <- srv.Serve(ctx)
	}()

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
		t.Fatalf("failed to dial server: %v", err)
	}

	st, err := os.Stat(sock)
	if err != nil {
		t.Fatalf("stat socket: %v", err)
	}
	if st.Mode().Perm() != 0o600 {
		t.Fatalf("expected 0600 socket perms, got %o", st.Mode().Perm())
	}

	rd := bufio.NewReader(conn)

	// 1. Ping RPC
	if _, err := conn.Write([]byte(`{"id":1,"method":"ping"}` + "\n")); err != nil {
		t.Fatalf("write ping: %v", err)
	}
	line, err := rd.ReadString('\n')
	if err != nil {
		t.Fatalf("read ping resp: %v", err)
	}
	var resp Response
	if err := json.Unmarshal([]byte(line), &resp); err != nil || !resp.OK || resp.ID != 1 {
		t.Fatalf("unexpected ping resp: %s", line)
	}

	// 2. Subscribe receives cached initial event + response
	if _, err := conn.Write([]byte(`{"id":2,"method":"subscribe","params":{"topics":["sensor","sleep"]}}` + "\n")); err != nil {
		t.Fatalf("write subscribe: %v", err)
	}
	var sawCached, sawSubResp bool
	for i := 0; i < 2; i++ {
		line, err = rd.ReadString('\n')
		if err != nil {
			t.Fatalf("read sub msg %d: %v", i, err)
		}
		var raw map[string]any
		if err := json.Unmarshal([]byte(line), &raw); err != nil {
			t.Fatalf("unmarshal: %v", err)
		}
		if raw["event"] == "sensor" {
			sawCached = true
		} else if raw["id"] == float64(2) && raw["ok"] == true {
			sawSubResp = true
		}
	}
	if !sawCached || !sawSubResp {
		t.Fatalf("expected cached sensor event and sub resp; cached=%v resp=%v", sawCached, sawSubResp)
	}

	// 3. Live publish
	srv.Publish("sleep", map[string]any{"sleeping": true}, false)
	line, err = rd.ReadString('\n')
	if err != nil {
		t.Fatalf("read sleep event: %v", err)
	}
	var ev Event
	if err := json.Unmarshal([]byte(line), &ev); err != nil || ev.Event != "sleep" {
		t.Fatalf("unexpected event: %s", line)
	}

	// 4. power.dpms
	if _, err := conn.Write([]byte(`{"id":3,"method":"power.dpms","params":{"dpmsOff":true}}` + "\n")); err != nil {
		t.Fatalf("write dpms: %v", err)
	}
	line, err = rd.ReadString('\n')
	if err != nil {
		t.Fatalf("read dpms resp: %v", err)
	}
	if err := json.Unmarshal([]byte(line), &resp); err != nil || !resp.OK || resp.ID != 3 {
		t.Fatalf("unexpected dpms resp: %s", line)
	}
	if !srv.DpmsOff() || dpmsChanges.Load() != 1 {
		t.Fatalf("expected dpmsOff=true and 1 callback, got off=%v count=%d", srv.DpmsOff(), dpmsChanges.Load())
	}

	_ = conn.Close()
	for i := 0; i < 50 && disconnected.Load() == 0; i++ {
		time.Sleep(10 * time.Millisecond)
	}
	if disconnected.Load() == 0 {
		t.Fatalf("expected disconnect callback")
	}

	cancel()
	if err := <-errCh; err != nil {
		t.Fatalf("serve returned error: %v", err)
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

func TestConcurrentPublishAndDisconnectNoPanic(t *testing.T) {
	sock := shortSocketPath(t, "pale-flintd.sock")

	srv := New(sock)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	errCh := make(chan error, 1)
	go func() {
		errCh <- srv.Serve(ctx)
	}()

	// Wait until socket is ready.
	var probe net.Conn
	var err error
	for i := 0; i < 50; i++ {
		probe, err = net.Dial("unix", sock)
		if err == nil {
			_ = probe.Close()
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if err != nil {
		t.Fatalf("failed to dial server: %v", err)
	}

	pubCtx, pubCancel := context.WithCancel(ctx)
	var pubWG sync.WaitGroup
	for p := 0; p < 4; p++ {
		pubWG.Add(1)
		go func(worker int) {
			defer pubWG.Done()
			for i := 0; pubCtx.Err() == nil; i++ {
				payload := map[string]any{"worker": worker, "seq": i}
				srv.Publish("files.job", payload, false)
				srv.PublishExcluding("files.job", payload, false, uint64(i%32+1))
				srv.PublishToClient(uint64(i%64+1), "files.job", payload)
			}
		}(p)
	}

	var clientWG sync.WaitGroup
	for c := 0; c < 40; c++ {
		clientWG.Add(1)
		go func() {
			defer clientWG.Done()
			conn, dialErr := net.Dial("unix", sock)
			if dialErr != nil {
				return
			}
			_, _ = conn.Write([]byte(`{"id":1,"method":"subscribe","params":{"topics":["files.job"]}}` + "\n"))
			time.Sleep(2 * time.Millisecond)
			_ = conn.Close()
		}()
	}

	clientWG.Wait()
	pubCancel()
	pubWG.Wait()

	cancel()
	if err := <-errCh; err != nil {
		t.Fatalf("serve returned error: %v", err)
	}
}
