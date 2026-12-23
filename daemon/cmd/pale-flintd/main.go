// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"context"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"sync"
	"syscall"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/calendar"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/clipboard"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/clock"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/convergence"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/files"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/logind"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/opencloud"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/osk"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/sensor"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/sysmon"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/systemd"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/tailscale"
)

func resolveSocketPath() string {
	if p := os.Getenv("PALE_FLINTD_SOCK"); p != "" {
		return p
	}
	if xdg := os.Getenv("XDG_RUNTIME_DIR"); xdg != "" {
		return filepath.Join(xdg, "pale-flintd.sock")
	}
	return filepath.Join(os.TempDir(), "pale-flintd.sock")
}

func resolveStateDir() string {
	if d := os.Getenv("PALE_FLINT_STATE_DIR"); d != "" {
		return d
	}
	if xdg := os.Getenv("XDG_STATE_HOME"); xdg != "" {
		return filepath.Join(xdg, "pale-flint")
	}
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		return filepath.Join(home, ".local", "state", "pale-flint")
	}
	return filepath.Join(os.TempDir(), "pale-flint")
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	// Backward-compatible CLI subcommand: `pale-flintd files-sync [--once] ...`
	if len(os.Args) > 1 && os.Args[1] == "files-sync" {
		os.Exit(opencloud.RunSyncCLI(ctx, os.Args[2:]))
	}

	log.SetFlags(log.LstdFlags | log.Lmsgprefix)
	log.SetPrefix("pale-flintd: ")

	sockPath := resolveSocketPath()
	stateDir := resolveStateDir()

	srv := server.New(sockPath)

	logindW := logind.New(srv, os.Getenv("PALE_FLINT_WAKE_REASON_FILE"))
	oskW := osk.New(srv)
	sensorW := sensor.New(srv)
	convW := convergence.New(srv, "/sys")
	tsW := tailscale.New(srv, os.Getenv("PALE_FLINT_TAILSCALE_SOCK"))
	sdW := systemd.New(srv)
	sysmonSvc := sysmon.New(srv, "/proc", "/sys")
	clipSvc := clipboard.New(srv, stateDir)

	// Wave P3: Pure-Go Files, Archive, Remote Shares (SFTP/SMB2/WebDAV), and OpenCloud Sync
	_ = files.New(srv, files.Config{})
	secretStore := remote.NewSecretStore("", "")
	filesStateMu := &remote.FilesStateMu
	_ = remote.New(srv, remote.Config{
		StateDir:    stateDir,
		SecretStore: secretStore,
		StateMu:     filesStateMu,
	})
	ocSvc := opencloud.New(srv, opencloud.Config{
		StateDir:    stateDir,
		SecretStore: secretStore,
		StateMu:     filesStateMu,
	})

	// Wave C1: Offline-first Calendar (RFC 5545 / CalDAV / JP Holidays) & Clock daemon
	calSvc := calendar.New(srv, calendar.Config{
		StateDir:    stateDir,
		SecretStore: secretStore,
	})
	clockSvc := clock.New(srv, clock.Config{
		StateDir: stateDir,
		Calendar: calSvc,
	})

	var wg sync.WaitGroup
	start := func(fn func(context.Context)) {
		wg.Add(1)
		go func() {
			defer wg.Done()
			fn(ctx)
		}()
	}

	start(logindW.Run)
	start(oskW.Run)
	start(sensorW.Run)
	start(convW.Run)
	start(tsW.Run)
	start(sdW.Run)
	start(sysmonSvc.Run)
	start(clipSvc.Run)
	start(ocSvc.Run)
	start(calSvc.Run)
	start(clockSvc.Run)

	if err := srv.Serve(ctx); err != nil {
		log.Fatalf("server error: %v", err)
	}
	wg.Wait()
}
