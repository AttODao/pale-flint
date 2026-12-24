// SPDX-License-Identifier: GPL-3.0-or-later
package tailscale

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

func TestTailscaleLocalAPIStream(t *testing.T) {
	dir := t.TempDir()
	tsSock := filepath.Join(dir, "tailscaled.sock")
	daemonSock := filepath.Join(dir, "pale-flintd.sock")

	var stateToggle atomic.Bool
	notifyCh := make(chan struct{}, 2)

	mux := http.NewServeMux()
	mux.HandleFunc("/localapi/v0/status", func(w http.ResponseWriter, _ *http.Request) {
		backend := "Running"
		if stateToggle.Load() {
			backend = "Stopped"
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"BackendState": backend,
			"Self": map[string]any{
				"ID":           "self1",
				"HostName":     "attopad",
				"TailscaleIPs": []string{"100.64.0.1"},
			},
			"Peer": map[string]any{
				"p1": map[string]any{
					"ID":             "peer1",
					"HostName":       "attodesk",
					"TailscaleIPs":   []string{"100.64.0.2"},
					"Online":         true,
					"ExitNode":       true,
					"ExitNodeOption": true,
				},
			},
		})
	})
	mux.HandleFunc("/localapi/v0/prefs", func(w http.ResponseWriter, _ *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{"ExitNodeID": "peer1"})
	})
	mux.HandleFunc("/localapi/v0/watch-ipn-bus", func(w http.ResponseWriter, r *http.Request) {
		flusher, _ := w.(http.Flusher)
		w.WriteHeader(http.StatusOK)
		if flusher != nil {
			flusher.Flush()
		}
		for {
			select {
			case <-r.Context().Done():
				return
			case <-notifyCh:
				_, _ = w.Write([]byte(`{"State":5}` + "\n"))
				if flusher != nil {
					flusher.Flush()
				}
			}
		}
	})

	ln, err := net.Listen("unix", tsSock)
	if err != nil {
		t.Fatalf("listen mock tailscale: %v", err)
	}
	httpSrv := &http.Server{Handler: mux}
	go func() { _ = httpSrv.Serve(ln) }()
	defer httpSrv.Close()

	srv := server.New(daemonSock)
	w := New(srv, tsSock)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	go func() { _ = srv.Serve(ctx) }()
	go w.Run(ctx)

	var conn net.Conn
	for i := 0; i < 50; i++ {
		conn, err = net.Dial("unix", daemonSock)
		if err == nil {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if err != nil {
		t.Fatalf("dial daemon: %v", err)
	}
	defer conn.Close()

	_, _ = conn.Write([]byte(`{"id":1,"method":"subscribe","params":{"topics":["tailscale"]}}` + "\n"))
	rd := bufio.NewReader(conn)

	// Wait for initial Running event
	readTsEvent := func() StatusEvent {
		_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		for {
			line, err := rd.ReadString('\n')
			if err != nil {
				t.Fatalf("read daemon event: %v", err)
			}
			var raw struct {
				Event string          `json:"event"`
				Data  json.RawMessage `json:"data"`
			}
			if json.Unmarshal([]byte(line), &raw) == nil && raw.Event == "tailscale" {
				var ev StatusEvent
				if err := json.Unmarshal(raw.Data, &ev); err != nil {
					t.Fatalf("unmarshal ts event: %v", err)
				}
				return ev
			}
		}
	}

	ev1 := readTsEvent()
	if !ev1.Available || !ev1.Connected || ev1.ActiveExitNodeID != "peer1" || ev1.ActiveExitNodeName != "attodesk" {
		t.Fatalf("unexpected initial tailscale event: %+v", ev1)
	}

	// Trigger IPN bus state change
	stateToggle.Store(true)
	notifyCh <- struct{}{}

	ev2 := readTsEvent()
	if ev2.Connected || ev2.BackendState != "Stopped" {
		t.Fatalf("expected Stopped after watch-ipn-bus event, got %+v", ev2)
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

func TestTailscaleImmediateEOFBackoff(t *testing.T) {
	tsSock := shortSocketPath(t, "tailscaled.sock")
	daemonSock := shortSocketPath(t, "pale-flintd.sock")

	var watchCalls atomic.Int32
	mux := http.NewServeMux()
	mux.HandleFunc("/localapi/v0/status", func(w http.ResponseWriter, _ *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{"BackendState": "Running"})
	})
	mux.HandleFunc("/localapi/v0/prefs", func(w http.ResponseWriter, _ *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{})
	})
	mux.HandleFunc("/localapi/v0/watch-ipn-bus", func(w http.ResponseWriter, _ *http.Request) {
		watchCalls.Add(1)
		w.WriteHeader(http.StatusOK)
		// Immediately return clean EOF -> streamOnce returns nil in < 2s.
	})

	ln, err := net.Listen("unix", tsSock)
	if err != nil {
		t.Fatalf("listen mock tailscale: %v", err)
	}
	httpSrv := &http.Server{Handler: mux}
	go func() { _ = httpSrv.Serve(ln) }()
	defer httpSrv.Close()

	srv := server.New(daemonSock)
	w := New(srv, tsSock)

	ctx, cancel := context.WithTimeout(context.Background(), 250*time.Millisecond)
	defer cancel()

	done := make(chan struct{})
	go func() {
		defer close(done)
		w.Run(ctx)
	}()

	select {
	case <-done:
	case <-time.After(2 * time.Second):
		t.Fatalf("tailscale Watcher.Run did not exit promptly on context cancel")
	}

	if got := watchCalls.Load(); got != 1 {
		t.Fatalf("expected 1 watch-ipn-bus call before backoff on immediate EOF, got %d", got)
	}
}
