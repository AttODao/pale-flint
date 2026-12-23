// SPDX-License-Identifier: GPL-3.0-or-later
package tailscale

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"os"
	"sort"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

const DefaultSocketPath = "/var/run/tailscale/tailscaled.sock"

// NodeInfo mirrors TailscaleService's selfNode/peer object shape.
type NodeInfo struct {
	ID             string `json:"id"`
	Name           string `json:"name"`
	IP             string `json:"ip"`
	Online         bool   `json:"online"`
	ExitNodeOption bool   `json:"exitNodeOption,omitempty"`
	ExitNodeActive bool   `json:"exitNodeActive,omitempty"`
}

// StatusEvent is pushed on the "tailscale" topic and returned by tailscale.status.
type StatusEvent struct {
	Available          bool       `json:"available"`
	Connected          bool       `json:"connected"`
	BackendState       string     `json:"backendState"`
	SelfNode           *NodeInfo  `json:"selfNode"`
	Peers              []NodeInfo `json:"peers"`
	ActiveExitNodeID   string     `json:"activeExitNodeId"`
	ActiveExitNodeName string     `json:"activeExitNodeName"`
}

type rawStatus struct {
	BackendState string `json:"BackendState"`
	Self         *struct {
		ID           string   `json:"ID"`
		HostName     string   `json:"HostName"`
		TailscaleIPs []string `json:"TailscaleIPs"`
	} `json:"Self"`
	Peer map[string]struct {
		ID             string   `json:"ID"`
		HostName       string   `json:"HostName"`
		DNSName        string   `json:"DNSName"`
		TailscaleIPs   []string `json:"TailscaleIPs"`
		Online         bool     `json:"Online"`
		ExitNode       bool     `json:"ExitNode"`
		ExitNodeOption bool     `json:"ExitNodeOption"`
	} `json:"Peer"`
}

type rawPrefs struct {
	ExitNodeID string `json:"ExitNodeID"`
	ExitNodeIP string `json:"ExitNodeIP"`
}

type ipnBusNotify struct {
	State  *int            `json:"State,omitempty"`
	Prefs  json.RawMessage `json:"Prefs,omitempty"`
	NetMap json.RawMessage `json:"NetMap,omitempty"`
}

// Watcher streams Tailscale LocalAPI events over the tailscaled Unix socket (zero CLI polling).
type Watcher struct {
	srv        *server.Server
	socketPath string
	httpClient *http.Client
}

// New creates a new Tailscale LocalAPI watcher.
func New(srv *server.Server, socketPath string) *Watcher {
	if socketPath == "" {
		socketPath = DefaultSocketPath
	}
	transport := &http.Transport{
		DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
			var d net.Dialer
			return d.DialContext(ctx, "unix", socketPath)
		},
	}
	w := &Watcher{
		srv:        srv,
		socketPath: socketPath,
		httpClient: &http.Client{Transport: transport},
	}
	srv.RegisterMethod("tailscale.status", w.handleStatus)
	return w
}

func (w *Watcher) handleStatus(ctx context.Context, _ uint64, _ json.RawMessage) (any, error) {
	ev, err := w.FetchStatus(ctx)
	if err != nil {
		unavailable := StatusEvent{Available: false, Connected: false, Peers: []NodeInfo{}}
		w.srv.Publish("tailscale", unavailable, true)
		return unavailable, nil
	}
	w.srv.Publish("tailscale", ev, true)
	return ev, nil
}

// FetchStatus queries /localapi/v0/status and /localapi/v0/prefs over the Unix socket.
func (w *Watcher) FetchStatus(ctx context.Context) (StatusEvent, error) {
	reqCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, "http://local-tailscaled.sock/localapi/v0/status", nil)
	if err != nil {
		return StatusEvent{}, err
	}
	resp, err := w.httpClient.Do(req)
	if err != nil {
		return StatusEvent{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return StatusEvent{}, fmt.Errorf("localapi status: %s", resp.Status)
	}

	var st rawStatus
	if err := json.NewDecoder(resp.Body).Decode(&st); err != nil {
		return StatusEvent{}, err
	}

	ev := StatusEvent{
		Available:    true,
		BackendState: st.BackendState,
		Connected:    st.BackendState == "Running",
		Peers:        []NodeInfo{},
	}

	if st.Self != nil {
		ip := ""
		if len(st.Self.TailscaleIPs) > 0 {
			ip = st.Self.TailscaleIPs[0]
		}
		ev.SelfNode = &NodeInfo{
			ID:     st.Self.ID,
			Name:   st.Self.HostName,
			IP:     ip,
			Online: true,
		}
	}

	for key, p := range st.Peer {
		ip := ""
		if len(p.TailscaleIPs) > 0 {
			ip = p.TailscaleIPs[0]
		}
		name := p.HostName
		if name == "" {
			name = p.DNSName
		}
		if name == "" {
			name = key
		}
		id := p.ID
		if id == "" {
			id = key
		}
		if p.ExitNode {
			ev.ActiveExitNodeName = name
		}
		ev.Peers = append(ev.Peers, NodeInfo{
			ID:             id,
			Name:           name,
			IP:             ip,
			Online:         p.Online,
			ExitNodeOption: p.ExitNodeOption,
			ExitNodeActive: p.ExitNode,
		})
	}
	sort.Slice(ev.Peers, func(i, j int) bool {
		if ev.Peers[i].ExitNodeActive != ev.Peers[j].ExitNodeActive {
			return ev.Peers[i].ExitNodeActive
		}
		if ev.Peers[i].Online != ev.Peers[j].Online {
			return ev.Peers[i].Online
		}
		return ev.Peers[i].Name < ev.Peers[j].Name
	})

	// Optional prefs query for activeExitNodeId
	preq, err := http.NewRequestWithContext(reqCtx, http.MethodGet, "http://local-tailscaled.sock/localapi/v0/prefs", nil)
	if err == nil {
		if presp, err := w.httpClient.Do(preq); err == nil {
			defer presp.Body.Close()
			if presp.StatusCode == http.StatusOK {
				var pr rawPrefs
				if json.NewDecoder(presp.Body).Decode(&pr) == nil {
					if pr.ExitNodeID != "" {
						ev.ActiveExitNodeID = pr.ExitNodeID
					} else {
						ev.ActiveExitNodeID = pr.ExitNodeIP
					}
				}
			}
		}
	}

	return ev, nil
}

// Run streams /localapi/v0/watch-ipn-bus until ctx is cancelled.
// If tailscaled.sock does not exist, it does not spin or start idle tickers.
func (w *Watcher) Run(ctx context.Context) {
	if _, err := os.Stat(w.socketPath); err != nil {
		return
	}

	backoff := time.Second
	sleepBackoff := func() bool {
		timer := time.NewTimer(backoff)
		defer timer.Stop()
		select {
		case <-ctx.Done():
			return false
		case <-timer.C:
		}
		if backoff < 30*time.Second {
			backoff *= 2
			if backoff > 30*time.Second {
				backoff = 30 * time.Second
			}
		}
		return true
	}

	for {
		if ctx.Err() != nil {
			return
		}
		started := time.Now()
		err := w.streamOnce(ctx)
		if ctx.Err() != nil {
			return
		}
		if time.Since(started) >= 2*time.Second {
			backoff = time.Second
			if err == nil {
				continue
			}
		}
		if !sleepBackoff() {
			return
		}
	}
}

func (w *Watcher) streamOnce(ctx context.Context) error {
	if ev, err := w.FetchStatus(ctx); err == nil {
		w.srv.Publish("tailscale", ev, true)
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://local-tailscaled.sock/localapi/v0/watch-ipn-bus?mask=0", nil)
	if err != nil {
		return err
	}
	resp, err := w.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("watch-ipn-bus: %s", resp.Status)
	}

	scanner := bufio.NewScanner(resp.Body)
	scanner.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)
	for scanner.Scan() {
		line := scanner.Bytes()
		if len(line) == 0 {
			continue
		}
		var n ipnBusNotify
		if json.Unmarshal(line, &n) != nil {
			continue
		}
		if n.State != nil || len(n.Prefs) > 0 || len(n.NetMap) > 0 {
			if ev, err := w.FetchStatus(ctx); err == nil {
				w.srv.Publish("tailscale", ev, true)
			}
		}
	}
	return scanner.Err()
}
