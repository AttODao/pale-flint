// SPDX-License-Identifier: GPL-3.0-or-later
package osk

import (
	"context"
	"path/filepath"
	"regexp"
	"strings"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"github.com/godbus/dbus/v5"
)

var (
	reICLine   = regexp.MustCompile(`IC\s+\[[^\]]+\]`)
	reFocus1   = regexp.MustCompile(`(^|\s)focus:1(\s|$)`)
	reProgram  = regexp.MustCompile(`program:(\S*)`)
	reFrontend = regexp.MustCompile(`frontend:(\S*)`)
)

// ParseFcitxDebugInfo parses org.fcitx.Fcitx.Controller1.DebugInfo output and returns
// true if an external (non-pale-flint / non-quickshell) input context is focused.
func ParseFcitxDebugInfo(info string) bool {
	for _, line := range strings.Split(info, "\n") {
		if !reICLine.MatchString(line) || !reFocus1.MatchString(line) {
			continue
		}
		prog := ""
		if m := reProgram.FindStringSubmatch(line); len(m) > 1 {
			prog = m[1]
		}
		progBase := filepath.Base(prog)
		if prog == "" {
			progBase = ""
		}
		frontend := ""
		if m := reFrontend.FindStringSubmatch(line); len(m) > 1 {
			frontend = m[1]
		}
		switch progBase {
		case "quickshell", ".quickshell-wrapped", "pale-flint":
			continue
		case "":
			if strings.HasPrefix(frontend, "wayland") {
				return true
			}
			continue
		default:
			return true
		}
	}
	return false
}

// Watcher monitors fcitx5 or IBus focus signals on the session D-Bus (zero polling).
type Watcher struct {
	srv *server.Server
}

// New creates a new OSK focus watcher.
func New(srv *server.Server) *Watcher {
	return &Watcher{srv: srv}
}

// Run blocks on session D-Bus focus signals until ctx is cancelled.
func (w *Watcher) Run(ctx context.Context) {
	conn, err := dbus.ConnectSessionBus()
	if err != nil {
		return
	}
	defer conn.Close()

	var fcitxOwned bool
	_ = conn.BusObject().Call("org.freedesktop.DBus.NameHasOwner", 0, "org.fcitx.Fcitx5").Store(&fcitxOwned)
	if fcitxOwned {
		w.runFcitx5(ctx, conn)
		return
	}

	var ibusOwned bool
	_ = conn.BusObject().Call("org.freedesktop.DBus.NameHasOwner", 0, "org.freedesktop.IBus").Store(&ibusOwned)
	if ibusOwned {
		w.runIBus(ctx, conn)
	}
}

func (w *Watcher) runFcitx5(ctx context.Context, conn *dbus.Conn) {
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.fcitx.Fcitx.InputContext1"), dbus.WithMatchMember("FocusIn"))
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.fcitx.Fcitx.InputContext1"), dbus.WithMatchMember("FocusOut"))
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.fcitx.Fcitx.InputContext1"), dbus.WithMatchMember("DestroyIC"))
	_ = conn.AddMatchSignal(dbus.WithMatchSender("org.fcitx.Fcitx5"), dbus.WithMatchInterface("org.fcitx.Fcitx.Controller1"))
	_ = conn.AddMatchSignal(dbus.WithMatchSender("org.fcitx.Fcitx5"), dbus.WithMatchInterface("org.kde.StatusNotifierItem"))

	lastFocused := false
	w.srv.Publish("osk", map[string]any{"focused": false}, true)

	sigCh := make(chan *dbus.Signal, 32)
	conn.Signal(sigCh)
	defer conn.RemoveSignal(sigCh)

	ctrl := conn.Object("org.fcitx.Fcitx5", dbus.ObjectPath("/controller"))

	for {
		select {
		case <-ctx.Done():
			return
		case _, ok := <-sigCh:
			if !ok {
				return
			}
			var debugInfo string
			if err := ctrl.Call("org.fcitx.Fcitx.Controller1.DebugInfo", 0).Store(&debugInfo); err == nil {
				focused := ParseFcitxDebugInfo(debugInfo)
				if focused != lastFocused {
					lastFocused = focused
					w.srv.Publish("osk", map[string]any{"focused": focused}, true)
				}
			}
		}
	}
}

func (w *Watcher) runIBus(ctx context.Context, conn *dbus.Conn) {
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.freedesktop.IBus.InputContext"), dbus.WithMatchMember("FocusIn"))
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.freedesktop.IBus.InputContext"), dbus.WithMatchMember("FocusOut"))
	_ = conn.AddMatchSignal(dbus.WithMatchInterface("org.freedesktop.IBus.InputContext"), dbus.WithMatchMember("Destroy"))

	lastFocused := false
	w.srv.Publish("osk", map[string]any{"focused": false}, true)

	sigCh := make(chan *dbus.Signal, 32)
	conn.Signal(sigCh)
	defer conn.RemoveSignal(sigCh)

	for {
		select {
		case <-ctx.Done():
			return
		case sig, ok := <-sigCh:
			if !ok {
				return
			}
			focused := strings.HasSuffix(sig.Name, ".FocusIn")
			if focused != lastFocused {
				lastFocused = focused
				w.srv.Publish("osk", map[string]any{"focused": focused}, true)
			}
		}
	}
}
