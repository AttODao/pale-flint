// SPDX-License-Identifier: GPL-3.0-or-later
package sensor

import (
	"context"
	"strings"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"github.com/godbus/dbus/v5"
)

// NormalizeOrientation validates and normalizes an iio-sensor-proxy orientation string.
func NormalizeOrientation(raw string) (string, bool) {
	switch strings.TrimSpace(strings.ToLower(raw)) {
	case "normal", "right-up", "bottom-up", "left-up":
		return strings.TrimSpace(strings.ToLower(raw)), true
	default:
		return "", false
	}
}

// Watcher listens to net.hadess.SensorProxy AccelerometerOrientation changes over system D-Bus.
type Watcher struct {
	srv *server.Server
}

// New creates a new orientation sensor watcher.
func New(srv *server.Server) *Watcher {
	return &Watcher{srv: srv}
}

// Run claims the accelerometer and streams PropertiesChanged events until ctx is cancelled.
func (w *Watcher) Run(ctx context.Context) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return
	}
	defer conn.Close()

	obj := conn.Object("net.hadess.SensorProxy", dbus.ObjectPath("/net/hadess/SensorProxy"))
	if err := obj.Call("net.hadess.SensorProxy.ClaimAccelerometer", 0).Err; err != nil {
		return
	}
	defer func() {
		_ = obj.Call("net.hadess.SensorProxy.ReleaseAccelerometer", 0).Err
	}()

	_ = conn.AddMatchSignal(
		dbus.WithMatchObjectPath("/net/hadess/SensorProxy"),
		dbus.WithMatchInterface("org.freedesktop.DBus.Properties"),
		dbus.WithMatchMember("PropertiesChanged"),
	)

	last := ""
	if v, err := obj.GetProperty("net.hadess.SensorProxy.AccelerometerOrientation"); err == nil {
		if s, ok := v.Value().(string); ok {
			if norm, valid := NormalizeOrientation(s); valid {
				last = norm
				w.srv.Publish("sensor", map[string]any{"orientation": norm}, true)
			}
		}
	}

	sigCh := make(chan *dbus.Signal, 16)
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
			if !ok || iface != "net.hadess.SensorProxy" {
				continue
			}
			changed, ok := sig.Body[1].(map[string]dbus.Variant)
			if !ok {
				continue
			}
			if v, exists := changed["AccelerometerOrientation"]; exists {
				if s, ok := v.Value().(string); ok {
					if norm, valid := NormalizeOrientation(s); valid && norm != last {
						last = norm
						w.srv.Publish("sensor", map[string]any{"orientation": norm}, true)
					}
				}
			}
		}
	}
}
