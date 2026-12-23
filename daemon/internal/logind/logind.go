// SPDX-License-Identifier: GPL-3.0-or-later
package logind

import (
	"context"
	"encoding/json"
	"os"
	"strings"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
	"github.com/godbus/dbus/v5"
)

// SleepEvent matches the payload expected by IdleService / NotificationWakeModel.
type SleepEvent struct {
	Sleeping bool   `json:"sleeping"`
	Dark     bool   `json:"dark,omitempty"`
	Reason   string `json:"reason,omitempty"`
}

// InhibitorEntry matches the fields parsed by AttosJobsModel.parseInhibitorsJson.
type InhibitorEntry struct {
	What string `json:"what"`
	Who  string `json:"who"`
	Why  string `json:"why"`
	Mode string `json:"mode"`
	UID  uint32 `json:"uid"`
	PID  uint32 `json:"pid"`
}

// InhibitorsEvent is pushed on the "inhibitors" topic and returned by inhibitors.list.
type InhibitorsEvent struct {
	PreparingForShutdown bool             `json:"preparingForShutdown"`
	Inhibitors           []InhibitorEntry `json:"inhibitors"`
}

// BuildSleepEvent constructs a SleepEvent from PrepareForSleep(sleeping) and an optional wake-reason file.
func BuildSleepEvent(sleeping bool, wakeReasonFile string) SleepEvent {
	if sleeping {
		return SleepEvent{Sleeping: true}
	}
	reason := readWakeReason(wakeReasonFile)
	switch reason {
	case "wowlan", "rtc", "dark":
		return SleepEvent{Sleeping: false, Dark: true, Reason: reason}
	default:
		return SleepEvent{Sleeping: false, Dark: false, Reason: "user"}
	}
}

func readWakeReason(path string) string {
	if path == "" {
		return ""
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return strings.ToLower(strings.TrimSpace(string(b)))
}

// Watcher listens to systemd-logind PrepareForSleep and inhibitor property changes over system D-Bus.
type Watcher struct {
	srv            *server.Server
	wakeReasonFile string
}

// New creates a new logind watcher.
func New(srv *server.Server, wakeReasonFile string) *Watcher {
	w := &Watcher{
		srv:            srv,
		wakeReasonFile: wakeReasonFile,
	}
	srv.RegisterMethod("inhibitors.list", w.handleListInhibitors)
	return w
}

func (w *Watcher) handleListInhibitors(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return InhibitorsEvent{Inhibitors: []InhibitorEntry{}}, nil
	}
	defer conn.Close()
	ev := queryInhibitors(conn)
	w.srv.Publish("inhibitors", ev, true)
	return ev, nil
}

func queryInhibitors(conn *dbus.Conn) InhibitorsEvent {
	obj := conn.Object("org.freedesktop.login1", dbus.ObjectPath("/org/freedesktop/login1"))

	var prep bool
	if v, err := obj.GetProperty("org.freedesktop.login1.Manager.PreparingForShutdown"); err == nil {
		if b, ok := v.Value().(bool); ok {
			prep = b
		}
	}

	var raw [][]any
	entries := []InhibitorEntry{}
	if err := obj.Call("org.freedesktop.login1.Manager.ListInhibitors", 0).Store(&raw); err == nil {
		for _, row := range raw {
			if len(row) < 6 {
				continue
			}
			what, _ := row[0].(string)
			who, _ := row[1].(string)
			why, _ := row[2].(string)
			mode, _ := row[3].(string)
			uid, _ := row[4].(uint32)
			pid, _ := row[5].(uint32)
			entries = append(entries, InhibitorEntry{
				What: what,
				Who:  who,
				Why:  why,
				Mode: mode,
				UID:  uid,
				PID:  pid,
			})
		}
	}
	return InhibitorsEvent{
		PreparingForShutdown: prep,
		Inhibitors:           entries,
	}
}

// Run blocks on system D-Bus signals until ctx is cancelled (zero polling tickers).
func (w *Watcher) Run(ctx context.Context) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return
	}
	defer conn.Close()

	_ = conn.AddMatchSignal(
		dbus.WithMatchInterface("org.freedesktop.login1.Manager"),
		dbus.WithMatchMember("PrepareForSleep"),
	)
	_ = conn.AddMatchSignal(
		dbus.WithMatchObjectPath("/org/freedesktop/login1"),
		dbus.WithMatchInterface("org.freedesktop.DBus.Properties"),
		dbus.WithMatchMember("PropertiesChanged"),
	)

	// Emit initial inhibitor snapshot once on startup.
	w.srv.Publish("inhibitors", queryInhibitors(conn), true)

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
			switch sig.Name {
			case "org.freedesktop.login1.Manager.PrepareForSleep":
				if len(sig.Body) > 0 {
					if sleeping, ok := sig.Body[0].(bool); ok {
						ev := BuildSleepEvent(sleeping, w.wakeReasonFile)
						w.srv.Publish("sleep", ev, false)
					}
				}
			case "org.freedesktop.DBus.Properties.PropertiesChanged":
				if len(sig.Body) >= 2 {
					if iface, ok := sig.Body[0].(string); ok && iface == "org.freedesktop.login1.Manager" {
						if changed, ok := sig.Body[1].(map[string]dbus.Variant); ok {
							_, hasPrep := changed["PreparingForShutdown"]
							_, hasBlock := changed["BlockInhibited"]
							_, hasDelay := changed["DelayInhibited"]
							if hasPrep || hasBlock || hasDelay {
								w.srv.Publish("inhibitors", queryInhibitors(conn), true)
							}
						}
					}
				}
			}
		}
	}
}
