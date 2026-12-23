// SPDX-License-Identifier: GPL-3.0-or-later
package systemd

import (
	"context"
	"encoding/json"
	"strings"
	"sync"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"github.com/godbus/dbus/v5"
)

// UnitStatus represents the state of a watched systemd unit.
type UnitStatus struct {
	Unit        string `json:"unit"`
	Scope       string `json:"scope"`
	Available   bool   `json:"available"`
	ActiveState string `json:"activeState"`
	Running     bool   `json:"running"`
}

// EscapeUnitPath converts a systemd unit name to its D-Bus object path suffix.
func EscapeUnitPath(unit string) string {
	var b strings.Builder
	for i := 0; i < len(unit); i++ {
		c := unit[i]
		isAlphaNum := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
		if isAlphaNum {
			b.WriteByte(c)
		} else {
			b.WriteString("_")
			const hex = "0123456789abcdef"
			b.WriteByte(hex[c>>4])
			b.WriteByte(hex[c&0xf])
		}
	}
	return "/org/freedesktop/systemd1/unit/" + b.String()
}

// IsActiveState returns true if a systemd ActiveState means the unit is running/starting.
func IsActiveState(state string) bool {
	return state == "active" || state == "activating"
}

type watchedUnit struct {
	unit  string
	scope string
}

// Watcher monitors systemd unit PropertiesChanged on user and system D-Bus (zero polling).
type Watcher struct {
	srv *server.Server

	mu      sync.RWMutex
	watched map[string]watchedUnit // key: scope + ":" + unit
	paths   map[string]watchedUnit // key: scope + ":" + objectPath
}

// New creates a systemd D-Bus unit watcher pre-configured for Android container units.
func New(srv *server.Server) *Watcher {
	w := &Watcher{
		srv:     srv,
		watched: make(map[string]watchedUnit),
		paths:   make(map[string]watchedUnit),
	}
	w.addWatched("user", "droidloom.service")
	w.addWatched("system", "waydroid-container.service")
	srv.RegisterMethod("systemd.watch", w.handleWatch)
	srv.RegisterMethod("systemd.status", w.handleStatus)
	return w
}

func (w *Watcher) addWatched(scope, unit string) {
	if scope != "system" {
		scope = "user"
	}
	unit = strings.TrimSpace(unit)
	if unit == "" {
		return
	}
	wu := watchedUnit{unit: unit, scope: scope}
	w.mu.Lock()
	w.watched[scope+":"+unit] = wu
	w.paths[scope+":"+EscapeUnitPath(unit)] = wu
	w.mu.Unlock()
}

func (w *Watcher) handleWatch(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Unit  string `json:"unit"`
		Scope string `json:"scope"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	w.addWatched(p.Scope, p.Unit)
	st := w.queryUnit(p.Scope, p.Unit)
	w.srv.Publish("systemd", st, false)
	return st, nil
}

func (w *Watcher) handleStatus(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Unit  string `json:"unit"`
		Scope string `json:"scope"`
	}
	if len(params) > 0 {
		_ = json.Unmarshal(params, &p)
	}
	st := w.queryUnit(p.Scope, p.Unit)
	return st, nil
}

func connectBus(scope string) (*dbus.Conn, error) {
	if scope == "system" {
		return dbus.ConnectSystemBus()
	}
	return dbus.ConnectSessionBus()
}

func (w *Watcher) queryUnit(scope, unit string) UnitStatus {
	if scope != "system" {
		scope = "user"
	}
	st := UnitStatus{Unit: unit, Scope: scope}
	conn, err := connectBus(scope)
	if err != nil {
		return st
	}
	defer conn.Close()
	return queryUnitOnConn(conn, scope, unit)
}

func queryUnitOnConn(conn *dbus.Conn, scope, unit string) UnitStatus {
	st := UnitStatus{Unit: unit, Scope: scope}
	mgr := conn.Object("org.freedesktop.systemd1", dbus.ObjectPath("/org/freedesktop/systemd1"))
	var unitPath dbus.ObjectPath
	if err := mgr.Call("org.freedesktop.systemd1.Manager.LoadUnit", 0, unit).Store(&unitPath); err != nil {
		return st
	}
	uObj := conn.Object("org.freedesktop.systemd1", unitPath)
	loadStateVar, err := uObj.GetProperty("org.freedesktop.systemd1.Unit.LoadState")
	if err == nil {
		if ls, ok := loadStateVar.Value().(string); ok {
			st.Available = (ls != "not-found" && ls != "")
		}
	}
	activeVar, err := uObj.GetProperty("org.freedesktop.systemd1.Unit.ActiveState")
	if err == nil {
		if as, ok := activeVar.Value().(string); ok {
			st.ActiveState = as
			st.Running = IsActiveState(as)
		}
	}
	return st
}

// Run starts user and system D-Bus PropertiesChanged listeners until ctx is cancelled.
func (w *Watcher) Run(ctx context.Context) {
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		w.watchBus(ctx, "user")
	}()
	go func() {
		defer wg.Done()
		w.watchBus(ctx, "system")
	}()
	wg.Wait()
}

func (w *Watcher) watchBus(ctx context.Context, scope string) {
	conn, err := connectBus(scope)
	if err != nil {
		return
	}
	defer conn.Close()

	mgr := conn.Object("org.freedesktop.systemd1", dbus.ObjectPath("/org/freedesktop/systemd1"))
	_ = mgr.Call("org.freedesktop.systemd1.Manager.Subscribe", 0).Err

	_ = conn.AddMatchSignal(
		dbus.WithMatchSender("org.freedesktop.systemd1"),
		dbus.WithMatchInterface("org.freedesktop.DBus.Properties"),
		dbus.WithMatchMember("PropertiesChanged"),
	)

	// Emit initial status for watched units in this scope.
	w.mu.RLock()
	units := make([]watchedUnit, 0)
	for _, wu := range w.watched {
		if wu.scope == scope {
			units = append(units, wu)
		}
	}
	w.mu.RUnlock()
	for _, wu := range units {
		w.srv.Publish("systemd", queryUnitOnConn(conn, scope, wu.unit), false)
	}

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
			if len(sig.Body) < 2 {
				continue
			}
			iface, ok := sig.Body[0].(string)
			if !ok || iface != "org.freedesktop.systemd1.Unit" {
				continue
			}
			w.mu.RLock()
			wu, tracked := w.paths[scope+":"+string(sig.Path)]
			w.mu.RUnlock()
			if !tracked {
				continue
			}
			changed, ok := sig.Body[1].(map[string]dbus.Variant)
			if !ok {
				continue
			}
			_, hasActive := changed["ActiveState"]
			_, hasLoad := changed["LoadState"]
			if hasActive || hasLoad {
				w.srv.Publish("systemd", queryUnitOnConn(conn, scope, wu.unit), false)
			}
		}
	}
}
