// SPDX-License-Identifier: GPL-3.0-or-later
package server

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
)

// Request represents an incoming NDJSON RPC request from a client.
type Request struct {
	ID     int64           `json:"id"`
	Method string          `json:"method"`
	Params json.RawMessage `json:"params,omitempty"`
}

// Response represents an outgoing NDJSON RPC response to a client.
type Response struct {
	ID    int64  `json:"id"`
	OK    bool   `json:"ok"`
	Data  any    `json:"data,omitempty"`
	Error string `json:"error,omitempty"`
}

// Event represents an outgoing NDJSON pub/sub event pushed to subscribed clients.
type Event struct {
	Event string `json:"event"`
	Data  any    `json:"data"`
}

// HandlerFunc handles an RPC method for a specific clientID.
type HandlerFunc func(ctx context.Context, clientID uint64, params json.RawMessage) (any, error)

type clientConn struct {
	id     uint64
	conn   net.Conn
	sendCh chan []byte
	sendMu sync.Mutex
	closed bool
	mu     sync.RWMutex
	topics map[string]struct{}
}

func (c *clientConn) subscribed(topic string) bool {
	c.mu.RLock()
	_, ok := c.topics[topic]
	c.mu.RUnlock()
	return ok
}

func (c *clientConn) trySend(line []byte) {
	c.sendMu.Lock()
	defer c.sendMu.Unlock()
	if c.closed {
		return
	}
	select {
	case c.sendCh <- line:
	default:
		// Slow client; drop oldest push event rather than blocking the daemon.
	}
}

func (c *clientConn) closeSend() {
	c.sendMu.Lock()
	if !c.closed {
		c.closed = true
		close(c.sendCh)
	}
	c.sendMu.Unlock()
}

// Server is a multiplexed NDJSON Unix domain socket server with topic pub/sub.
type Server struct {
	socketPath string

	mu            sync.RWMutex
	clients       map[uint64]*clientConn
	handlers      map[string]HandlerFunc
	lastEvents    map[string]any
	dpmsOff       bool
	dpmsCallbacks []func(bool)
	discCallbacks []func(uint64)

	nextID atomic.Uint64
	ln     net.Listener
	lnMu   sync.Mutex
}

// New creates a new NDJSON Unix socket server at socketPath.
func New(socketPath string) *Server {
	s := &Server{
		socketPath: socketPath,
		clients:    make(map[uint64]*clientConn),
		handlers:   make(map[string]HandlerFunc),
		lastEvents: make(map[string]any),
	}
	s.registerBuiltins()
	return s
}

func (s *Server) registerBuiltins() {
	s.RegisterMethod("ping", func(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
		return map[string]any{"pong": true}, nil
	})
	s.RegisterMethod("subscribe", func(_ context.Context, clientID uint64, params json.RawMessage) (any, error) {
		var p struct {
			Topics []string `json:"topics"`
		}
		if len(params) > 0 {
			if err := json.Unmarshal(params, &p); err != nil {
				return nil, fmt.Errorf("invalid subscribe params: %w", err)
			}
		}
		s.mu.RLock()
		c := s.clients[clientID]
		cached := make(map[string]any)
		for _, t := range p.Topics {
			if v, ok := s.lastEvents[t]; ok {
				cached[t] = v
			}
		}
		s.mu.RUnlock()

		if c != nil {
			c.mu.Lock()
			for _, t := range p.Topics {
				if t != "" {
					c.topics[t] = struct{}{}
				}
			}
			c.mu.Unlock()

			for t, v := range cached {
				if b, err := marshalEvent(t, v); err == nil {
					c.trySend(b)
				}
			}
		}
		return map[string]any{"subscribed": p.Topics}, nil
	})
	s.RegisterMethod("unsubscribe", func(_ context.Context, clientID uint64, params json.RawMessage) (any, error) {
		var p struct {
			Topics []string `json:"topics"`
		}
		if len(params) > 0 {
			if err := json.Unmarshal(params, &p); err != nil {
				return nil, fmt.Errorf("invalid unsubscribe params: %w", err)
			}
		}
		s.mu.RLock()
		c := s.clients[clientID]
		s.mu.RUnlock()
		if c != nil {
			c.mu.Lock()
			for _, t := range p.Topics {
				delete(c.topics, t)
			}
			c.mu.Unlock()
		}
		return map[string]any{"unsubscribed": p.Topics}, nil
	})
	s.RegisterMethod("power.dpms", func(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
		var p struct {
			DpmsOff bool `json:"dpmsOff"`
		}
		if len(params) > 0 {
			if err := json.Unmarshal(params, &p); err != nil {
				return nil, fmt.Errorf("invalid power.dpms params: %w", err)
			}
		}
		s.SetDpmsOff(p.DpmsOff)
		return map[string]any{"dpmsOff": p.DpmsOff}, nil
	})
}

// RegisterMethod registers an RPC handler for a method name.
func (s *Server) RegisterMethod(method string, fn HandlerFunc) {
	s.mu.Lock()
	s.handlers[method] = fn
	s.mu.Unlock()
}

// OnDpmsChange registers a callback invoked whenever dpmsOff changes.
func (s *Server) OnDpmsChange(fn func(bool)) {
	s.mu.Lock()
	s.dpmsCallbacks = append(s.dpmsCallbacks, fn)
	s.mu.Unlock()
}

// OnDisconnect registers a callback invoked when a client disconnects.
func (s *Server) OnDisconnect(fn func(uint64)) {
	s.mu.Lock()
	s.discCallbacks = append(s.discCallbacks, fn)
	s.mu.Unlock()
}

// DpmsOff returns the current display power-off state.
func (s *Server) DpmsOff() bool {
	s.mu.RLock()
	v := s.dpmsOff
	s.mu.RUnlock()
	return v
}

// SetDpmsOff updates dpmsOff and notifies registered listeners if it changed.
func (s *Server) SetDpmsOff(off bool) {
	s.mu.Lock()
	if s.dpmsOff == off {
		s.mu.Unlock()
		return
	}
	s.dpmsOff = off
	cbs := make([]func(bool), len(s.dpmsCallbacks))
	copy(cbs, s.dpmsCallbacks)
	s.mu.Unlock()

	for _, cb := range cbs {
		cb(off)
	}
}

func marshalEvent(topic string, data any) ([]byte, error) {
	b, err := json.Marshal(Event{Event: topic, Data: data})
	if err != nil {
		return nil, err
	}
	return append(b, '\n'), nil
}

// Publish caches the latest state for topic (when cache is true) and pushes it to subscribed clients.
func (s *Server) Publish(topic string, data any, cache bool) {
	s.PublishExcluding(topic, data, cache, 0)
}

// PublishExcluding caches the latest state for topic (when cache is true) and pushes it to
// subscribed clients other than excludeClientID.
func (s *Server) PublishExcluding(topic string, data any, cache bool, excludeClientID uint64) {
	line, err := marshalEvent(topic, data)
	if err != nil {
		return
	}
	s.mu.Lock()
	if cache {
		s.lastEvents[topic] = data
	}
	clients := make([]*clientConn, 0, len(s.clients))
	for _, c := range s.clients {
		if excludeClientID > 0 && c.id == excludeClientID {
			continue
		}
		clients = append(clients, c)
	}
	s.mu.Unlock()

	for _, c := range clients {
		if c.subscribed(topic) {
			c.trySend(line)
		}
	}
}

// HasSubscribers reports whether at least one connected client is subscribed to topic.
func (s *Server) HasSubscribers(topic string) bool {
	s.mu.RLock()
	defer s.mu.RUnlock()
	for _, c := range s.clients {
		if c.subscribed(topic) {
			return true
		}
	}
	return false
}

// PublishToClient sends a direct event to a single client ID.
func (s *Server) PublishToClient(clientID uint64, topic string, data any) {
	line, err := marshalEvent(topic, data)
	if err != nil {
		return
	}
	s.mu.RLock()
	c := s.clients[clientID]
	s.mu.RUnlock()
	if c != nil {
		c.trySend(line)
	}
}

// Serve binds the Unix socket (mode 0600) and serves until ctx is cancelled.
func (s *Server) Serve(ctx context.Context) error {
	if s.socketPath == "" {
		return errors.New("empty socket path")
	}
	if err := os.MkdirAll(filepath.Dir(s.socketPath), 0o700); err != nil {
		return fmt.Errorf("mkdir socket dir: %w", err)
	}
	// Remove stale socket file if present.
	if st, err := os.Lstat(s.socketPath); err == nil {
		if st.Mode()&os.ModeSocket != 0 {
			_ = os.Remove(s.socketPath)
		}
	}

	ln, err := net.Listen("unix", s.socketPath)
	if err != nil {
		return fmt.Errorf("listen %s: %w", s.socketPath, err)
	}
	if err := os.Chmod(s.socketPath, 0o600); err != nil {
		_ = ln.Close()
		return fmt.Errorf("chmod %s: %w", s.socketPath, err)
	}

	s.lnMu.Lock()
	s.ln = ln
	s.lnMu.Unlock()

	go func() {
		<-ctx.Done()
		_ = ln.Close()
	}()

	defer func() {
		_ = ln.Close()
		_ = os.Remove(s.socketPath)
	}()

	for {
		conn, err := ln.Accept()
		if err != nil {
			if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
				return nil
			}
			continue
		}
		go s.handleConn(ctx, conn)
	}
}

func (s *Server) handleConn(ctx context.Context, conn net.Conn) {
	id := s.nextID.Add(1)
	c := &clientConn{
		id:     id,
		conn:   conn,
		sendCh: make(chan []byte, 64),
		topics: make(map[string]struct{}),
	}

	s.mu.Lock()
	s.clients[id] = c
	s.mu.Unlock()

	writeDone := make(chan struct{})
	go func() {
		defer close(writeDone)
		for line := range c.sendCh {
			if _, err := conn.Write(line); err != nil {
				return
			}
		}
	}()

	defer func() {
		s.mu.Lock()
		delete(s.clients, id)
		cbs := make([]func(uint64), len(s.discCallbacks))
		copy(cbs, s.discCallbacks)
		s.mu.Unlock()

		for _, cb := range cbs {
			cb(id)
		}
		c.closeSend()
		_ = conn.Close()
		<-writeDone
	}()

	scanner := bufio.NewScanner(conn)
	scanner.Buffer(make([]byte, 0, 64*1024), 4*1024*1024)
	for scanner.Scan() {
		raw := scanner.Bytes()
		if len(raw) == 0 {
			continue
		}
		var req Request
		if err := json.Unmarshal(raw, &req); err != nil {
			s.sendResp(c, Response{ID: 0, OK: false, Error: "invalid json"})
			continue
		}
		s.mu.RLock()
		h := s.handlers[req.Method]
		s.mu.RUnlock()
		if h == nil {
			s.sendResp(c, Response{ID: req.ID, OK: false, Error: "unknown method: " + req.Method})
			continue
		}
		data, err := h(ctx, id, req.Params)
		if err != nil {
			s.sendResp(c, Response{ID: req.ID, OK: false, Error: err.Error()})
			continue
		}
		s.sendResp(c, Response{ID: req.ID, OK: true, Data: data})
	}
}

func (s *Server) sendResp(c *clientConn, resp Response) {
	b, err := json.Marshal(resp)
	if err != nil {
		return
	}
	b = append(b, '\n')
	c.trySend(b)
}
